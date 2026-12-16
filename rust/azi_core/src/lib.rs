use std::collections::{HashMap, HashSet};
use std::sync::{Mutex, OnceLock};

use jni::objects::{JClass, JString};
use jni::sys::{jboolean, jint, jintArray, jlong, jstring, JNI_TRUE};
use jni::JNIEnv;
use serde::{Deserialize, Serialize};

#[derive(Clone, Debug, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "camelCase")]
pub struct TrackRecord {
    pub id: i64,
    pub content_uri: String,
    pub title: String,
    pub artist: String,
    pub album: String,
    pub duration_ms: i64,
    pub album_art_uri: Option<String>,
    pub track_key: String,
}

#[derive(Clone, Debug)]
struct IndexedTrack {
    record: TrackRecord,
    title_lower: String,
    artist_lower: String,
}

#[derive(Default)]
struct CoreEngine {
    tracks: Vec<IndexedTrack>,
    key_to_index: HashMap<String, usize>,
    favorites: HashSet<String>,
}

impl CoreEngine {
    fn set_tracks(&mut self, records: Vec<TrackRecord>) {
        self.key_to_index.clear();
        self.tracks.clear();
        self.tracks.reserve(records.len());
        self.key_to_index.reserve(records.len());

        for (idx, record) in records.into_iter().enumerate() {
            let title_lower = record.title.to_lowercase();
            let artist_lower = record.artist.to_lowercase();
            self.key_to_index.insert(record.track_key.clone(), idx);
            self.tracks.push(IndexedTrack {
                record,
                title_lower,
                artist_lower,
            });
        }
    }

    fn set_favorites(&mut self, keys: Vec<String>) {
        self.favorites.clear();
        for key in keys {
            if !key.is_empty() {
                self.favorites.insert(key);
            }
        }
    }

    fn filter_tracks(&self, query: &str, favorites_only: bool) -> Vec<&TrackRecord> {
        let trimmed = query.trim();
        let q_lower = trimmed.to_lowercase();
        let has_query = !q_lower.is_empty();

        if !has_query && !favorites_only {
            return self.tracks.iter().map(|t| &t.record).collect();
        }

        self.tracks
            .iter()
            .filter(|entry| {
                let fav_ok = !favorites_only || self.favorites.contains(&entry.record.track_key);
                if !fav_ok {
                    return false;
                }
                if !has_query {
                    return true;
                }
                entry.title_lower.contains(&q_lower) || entry.artist_lower.contains(&q_lower)
            })
            .map(|entry| &entry.record)
            .collect()
    }

    fn find_by_key(&self, key: &str) -> Option<&TrackRecord> {
        self.key_to_index
            .get(key)
            .and_then(|&idx| self.tracks.get(idx))
            .map(|entry| &entry.record)
    }
}

static ENGINE: OnceLock<Mutex<CoreEngine>> = OnceLock::new();

fn engine() -> &'static Mutex<CoreEngine> {
    ENGINE.get_or_init(|| Mutex::new(CoreEngine::default()))
}

pub fn format_duration(ms: i64) -> String {
    let total_seconds = (ms.max(0)) / 1000;
    let minutes = total_seconds / 60;
    let seconds = total_seconds % 60;
    format!("{minutes}:{seconds:02}")
}

pub fn build_shuffled_order(count: usize, anchor_index: usize, seed: u64) -> Vec<i32> {
    if count == 0 {
        return Vec::new();
    }
    let mut indices: Vec<i32> = (0..count as i32).collect();
    if count == 1 {
        return indices;
    }

    let safe_anchor = anchor_index.min(count - 1);
    indices.swap(0, safe_anchor);

    let mut state = seed ^ 0x9E37_79B9_7F4A_7C15;
    for i in (2..count).rev() {
        state = state.wrapping_add(0x9E37_79B9_7F4A_7C15);
        let mut z = state;
        z = (z ^ (z >> 30)).wrapping_mul(0xBF58_476D_1CE4_E5B9);
        z = (z ^ (z >> 27)).wrapping_mul(0x94D0_49BB_1331_11EB);
        z ^= z >> 31;
        let j = 1 + (z as usize % i);
        indices.swap(i, j);
    }
    indices
}

fn read_jstring(env: &mut JNIEnv, input: &JString) -> Option<String> {
    if input.is_null() {
        return None;
    }
    env.get_string(input).ok().map(String::from)
}

fn make_jstring(env: &mut JNIEnv, value: &str) -> jstring {
    match env.new_string(value) {
        Ok(s) => s.into_raw(),
        Err(_) => std::ptr::null_mut(),
    }
}

#[no_mangle]
pub extern "system" fn Java_com_example_rust_AziNativeCore_nativeInit(
    _env: JNIEnv,
    _class: JClass,
) {
    let _ = engine();
}

#[no_mangle]
pub extern "system" fn Java_com_example_rust_AziNativeCore_nativeSetTracks(
    mut env: JNIEnv,
    _class: JClass,
    tracks_json: JString,
) -> jint {
    let Some(json) = read_jstring(&mut env, &tracks_json) else {
        return 0;
    };
    let Ok(parsed) = serde_json::from_str::<Vec<TrackRecord>>(&json) else {
        return -1;
    };
    let count = parsed.len() as jint;
    if let Ok(mut guard) = engine().lock() {
        guard.set_tracks(parsed);
    }
    count
}

#[no_mangle]
pub extern "system" fn Java_com_example_rust_AziNativeCore_nativeSetFavorites(
    mut env: JNIEnv,
    _class: JClass,
    favorites_json: JString,
) {
    let Some(json) = read_jstring(&mut env, &favorites_json) else {
        return;
    };
    if let Ok(keys) = serde_json::from_str::<Vec<String>>(&json) {
        if let Ok(mut guard) = engine().lock() {
            guard.set_favorites(keys);
        }
    }
}

#[no_mangle]
pub extern "system" fn Java_com_example_rust_AziNativeCore_nativeFilterTracks(
    mut env: JNIEnv,
    _class: JClass,
    query: JString,
    favorites_only: jboolean,
) -> jstring {
    let q = read_jstring(&mut env, &query).unwrap_or_default();
    let fav_only = favorites_only == JNI_TRUE;
    let payload = if let Ok(guard) = engine().lock() {
        let filtered = guard.filter_tracks(&q, fav_only);
        serde_json::to_string(&filtered).unwrap_or_else(|_| "[]".to_string())
    } else {
        "[]".to_string()
    };
    make_jstring(&mut env, &payload)
}

#[no_mangle]
pub extern "system" fn Java_com_example_rust_AziNativeCore_nativeFindTrackByKey(
    mut env: JNIEnv,
    _class: JClass,
    track_key: JString,
) -> jstring {
    let Some(key) = read_jstring(&mut env, &track_key) else {
        return make_jstring(&mut env, "");
    };
    let payload = if let Ok(guard) = engine().lock() {
        guard
            .find_by_key(&key)
            .and_then(|t| serde_json::to_string(t).ok())
            .unwrap_or_default()
    } else {
        String::new()
    };
    make_jstring(&mut env, &payload)
}

#[no_mangle]
pub extern "system" fn Java_com_example_rust_AziNativeCore_nativeFormatDuration(
    mut env: JNIEnv,
    _class: JClass,
    ms: jlong,
) -> jstring {
    let formatted = format_duration(ms as i64);
    make_jstring(&mut env, &formatted)
}

#[no_mangle]
pub extern "system" fn Java_com_example_rust_AziNativeCore_nativeBuildShuffledOrder(
    mut env: JNIEnv,
    _class: JClass,
    count: jint,
    anchor_index: jint,
    seed: jlong,
) -> jintArray {
    let safe_count = count.max(0) as usize;
    let safe_anchor = anchor_index.max(0) as usize;
    let order = build_shuffled_order(safe_count, safe_anchor, seed as u64);
    match env.new_int_array(order.len() as jint) {
        Ok(arr) => {
            if !order.is_empty() {
                let _ = env.set_int_array_region(&arr, 0, &order);
            }
            arr.into_raw()
        }
        Err(_) => std::ptr::null_mut(),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn sample_tracks() -> Vec<TrackRecord> {
        vec![
            TrackRecord {
                id: 1,
                content_uri: "content://media/1".into(),
                title: "Ночной Город".into(),
                artist: "Azi".into(),
                album: "Obsidian".into(),
                duration_ms: 195_000,
                album_art_uri: None,
                track_key: "1".into(),
            },
            TrackRecord {
                id: 2,
                content_uri: "content://media/2".into(),
                title: "Midnight Gold".into(),
                artist: "Velvet".into(),
                album: "Silk".into(),
                duration_ms: 64_000,
                album_art_uri: None,
                track_key: "2".into(),
            },
        ]
    }

    #[test]
    fn filters_unicode_and_favorites() {
        let mut eng = CoreEngine::default();
        eng.set_tracks(sample_tracks());
        eng.set_favorites(vec!["2".into()]);

        let cyr = eng.filter_tracks("ночной", false);
        assert_eq!(cyr.len(), 1);
        assert_eq!(cyr[0].id, 1);

        let favs = eng.filter_tracks("", true);
        assert_eq!(favs.len(), 1);
        assert_eq!(favs[0].id, 2);
    }

    #[test]
    fn shuffle_keeps_anchor_first() {
        let order = build_shuffled_order(10, 4, 42);
        assert_eq!(order.len(), 10);
        assert_eq!(order[0], 4);
    }

    #[test]
    fn formats_duration_cleanly() {
        assert_eq!(format_duration(0), "0:00");
        assert_eq!(format_duration(65_000), "1:05");
        assert_eq!(format_duration(195_000), "3:15");
    }
}

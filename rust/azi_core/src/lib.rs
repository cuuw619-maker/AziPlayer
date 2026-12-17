use std::cmp::Ordering;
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

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum SortOrder {
    Title,
    Artist,
    Duration,
    Recent,
}

impl SortOrder {
    pub fn from_str(raw: &str) -> Self {
        match raw.trim().to_ascii_lowercase().as_str() {
            "artist" => Self::Artist,
            "duration" => Self::Duration,
            "recent" => Self::Recent,
            _ => Self::Title,
        }
    }
}

#[derive(Clone, Debug)]
struct IndexedTrack {
    record: TrackRecord,
    title_lower: String,
    artist_lower: String,
    album_lower: String,
}

#[derive(Default)]
struct CoreEngine {
    tracks: Vec<IndexedTrack>,
    key_to_index: HashMap<String, usize>,
    favorites: HashSet<String>,
}

fn compare_tracks(a: &IndexedTrack, b: &IndexedTrack, sort: SortOrder) -> Ordering {
    match sort {
        SortOrder::Title => a
            .title_lower
            .cmp(&b.title_lower)
            .then_with(|| a.artist_lower.cmp(&b.artist_lower))
            .then_with(|| a.record.id.cmp(&b.record.id)),
        SortOrder::Artist => a
            .artist_lower
            .cmp(&b.artist_lower)
            .then_with(|| a.title_lower.cmp(&b.title_lower))
            .then_with(|| a.record.id.cmp(&b.record.id)),
        SortOrder::Duration => b
            .record
            .duration_ms
            .cmp(&a.record.duration_ms)
            .then_with(|| a.title_lower.cmp(&b.title_lower))
            .then_with(|| a.record.id.cmp(&b.record.id)),
        SortOrder::Recent => b
            .record
            .id
            .cmp(&a.record.id)
            .then_with(|| a.title_lower.cmp(&b.title_lower)),
    }
}

fn score_match(entry: &IndexedTrack, q_lower: &str, tokens: &[&str]) -> Option<i32> {
    if q_lower.is_empty() {
        return Some(0);
    }

    for token in tokens {
        if !entry.title_lower.contains(token)
            && !entry.artist_lower.contains(token)
            && !entry.album_lower.contains(token)
        {
            return None;
        }
    }

    let mut score = 0i32;

    if entry.title_lower == q_lower {
        score += 1200;
    } else if entry.title_lower.starts_with(q_lower) {
        score += 750;
    } else if entry.title_lower.contains(q_lower) {
        score += 420;
    }

    if entry.artist_lower == q_lower {
        score += 520;
    } else if entry.artist_lower.starts_with(q_lower) {
        score += 320;
    } else if entry.artist_lower.contains(q_lower) {
        score += 200;
    }

    if entry.album_lower.starts_with(q_lower) {
        score += 140;
    } else if entry.album_lower.contains(q_lower) {
        score += 90;
    }

    for token in tokens {
        if entry
            .title_lower
            .split_whitespace()
            .any(|word| word.starts_with(token))
        {
            score += 65;
        } else if entry.title_lower.contains(token) {
            score += 35;
        }
        if entry
            .artist_lower
            .split_whitespace()
            .any(|word| word.starts_with(token))
        {
            score += 40;
        } else if entry.artist_lower.contains(token) {
            score += 20;
        }
        if entry.album_lower.contains(token) {
            score += 10;
        }
    }

    if score > 0 {
        Some(score)
    } else {
        None
    }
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
            let album_lower = record.album.to_lowercase();
            self.key_to_index.insert(record.track_key.clone(), idx);
            self.tracks.push(IndexedTrack {
                record,
                title_lower,
                artist_lower,
                album_lower,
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

    fn filter_and_sort(
        &self,
        query: &str,
        favorites_only: bool,
        sort: SortOrder,
    ) -> Vec<&TrackRecord> {
        let q_lower = query.trim().to_lowercase();
        let tokens: Vec<&str> = q_lower.split_whitespace().collect();

        let mut scored: Vec<(i32, &IndexedTrack)> = self
            .tracks
            .iter()
            .filter_map(|entry| {
                if favorites_only && !self.favorites.contains(&entry.record.track_key) {
                    return None;
                }
                let score = score_match(entry, &q_lower, &tokens)?;
                Some((score, entry))
            })
            .collect();

        scored.sort_by(|(score_a, entry_a), (score_b, entry_b)| {
            score_b
                .cmp(score_a)
                .then_with(|| compare_tracks(entry_a, entry_b, sort))
        });

        scored.into_iter().map(|(_, entry)| &entry.record).collect()
    }

    fn find_by_key(&self, key: &str) -> Option<&TrackRecord> {
        self.key_to_index
            .get(key)
            .and_then(|&idx| self.tracks.get(idx))
            .map(|entry| &entry.record)
    }

    fn find_index_by_key(&self, key: &str) -> Option<usize> {
        self.key_to_index.get(key).copied()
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

pub fn next_index(
    current_index: i32,
    count: usize,
    repeat_mode: i32,
    shuffle_enabled: bool,
    seed: u64,
) -> i32 {
    if count == 0 {
        return -1;
    }
    let safe_current = current_index.clamp(0, count as i32 - 1);
    if repeat_mode == 1 {
        return safe_current;
    }
    if shuffle_enabled && count > 1 {
        let order = build_shuffled_order(count, 0, seed);
        if let Some(pos) = order.iter().position(|&idx| idx == safe_current) {
            if pos + 1 < order.len() {
                return order[pos + 1];
            }
            return if repeat_mode == 2 { order[0] } else { -1 };
        }
    }
    if safe_current + 1 < count as i32 {
        safe_current + 1
    } else if repeat_mode == 2 {
        0
    } else {
        -1
    }
}

pub fn prev_index(
    current_index: i32,
    count: usize,
    repeat_mode: i32,
    shuffle_enabled: bool,
    seed: u64,
) -> i32 {
    if count == 0 {
        return -1;
    }
    let safe_current = current_index.clamp(0, count as i32 - 1);
    if repeat_mode == 1 {
        return safe_current;
    }
    if shuffle_enabled && count > 1 {
        let order = build_shuffled_order(count, 0, seed);
        if let Some(pos) = order.iter().position(|&idx| idx == safe_current) {
            if pos > 0 {
                return order[pos - 1];
            }
            return if repeat_mode == 2 {
                *order.last().unwrap_or(&safe_current)
            } else {
                order[0]
            };
        }
    }
    if safe_current > 0 {
        safe_current - 1
    } else if repeat_mode == 2 {
        (count - 1) as i32
    } else {
        0
    }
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
        let filtered = guard.filter_and_sort(&q, fav_only, SortOrder::Title);
        serde_json::to_string(&filtered).unwrap_or_else(|_| "[]".to_string())
    } else {
        "[]".to_string()
    };
    make_jstring(&mut env, &payload)
}

#[no_mangle]
pub extern "system" fn Java_com_example_rust_AziNativeCore_nativeFilterAndSortTracks(
    mut env: JNIEnv,
    _class: JClass,
    query: JString,
    favorites_only: jboolean,
    sort_order: JString,
) -> jstring {
    let q = read_jstring(&mut env, &query).unwrap_or_default();
    let fav_only = favorites_only == JNI_TRUE;
    let sort_raw = read_jstring(&mut env, &sort_order).unwrap_or_default();
    let sort = SortOrder::from_str(&sort_raw);
    let payload = if let Ok(guard) = engine().lock() {
        let filtered = guard.filter_and_sort(&q, fav_only, sort);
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
pub extern "system" fn Java_com_example_rust_AziNativeCore_nativeFindIndexByKey(
    mut env: JNIEnv,
    _class: JClass,
    track_key: JString,
) -> jint {
    let Some(key) = read_jstring(&mut env, &track_key) else {
        return -1;
    };
    if let Ok(guard) = engine().lock() {
        guard
            .find_index_by_key(&key)
            .map(|i| i as jint)
            .unwrap_or(-1)
    } else {
        -1
    }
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

#[no_mangle]
pub extern "system" fn Java_com_example_rust_AziNativeCore_nativeNextIndex(
    _env: JNIEnv,
    _class: JClass,
    current_index: jint,
    count: jint,
    repeat_mode: jint,
    shuffle_enabled: jboolean,
    seed: jlong,
) -> jint {
    next_index(
        current_index,
        count.max(0) as usize,
        repeat_mode,
        shuffle_enabled == JNI_TRUE,
        seed as u64,
    )
}

#[no_mangle]
pub extern "system" fn Java_com_example_rust_AziNativeCore_nativePrevIndex(
    _env: JNIEnv,
    _class: JClass,
    current_index: jint,
    count: jint,
    repeat_mode: jint,
    shuffle_enabled: jboolean,
    seed: jlong,
) -> jint {
    prev_index(
        current_index,
        count.max(0) as usize,
        repeat_mode,
        shuffle_enabled == JNI_TRUE,
        seed as u64,
    )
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
            TrackRecord {
                id: 3,
                content_uri: "content://media/3".into(),
                title: "Afterglow".into(),
                artist: "Bronze".into(),
                album: "Gold Edition".into(),
                duration_ms: 245_000,
                album_art_uri: None,
                track_key: "3".into(),
            },
        ]
    }

    #[test]
    fn filters_unicode_multi_field_and_ranks_relevance() {
        let mut eng = CoreEngine::default();
        eng.set_tracks(sample_tracks());

        let cyr = eng.filter_and_sort("ночной", false, SortOrder::Title);
        assert_eq!(cyr.len(), 1);
        assert_eq!(cyr[0].id, 1);

        // "gold" appears in track 2 title and track 3 album -> track 2 ranks higher
        let ranked = eng.filter_and_sort("gold", false, SortOrder::Title);
        assert_eq!(ranked.len(), 2);
        assert_eq!(ranked[0].id, 2);
        assert_eq!(ranked[1].id, 3);

        // multi-word query across title + artist
        let multi = eng.filter_and_sort("velvet midnight", false, SortOrder::Title);
        assert_eq!(multi.len(), 1);
        assert_eq!(multi[0].id, 2);
    }

    #[test]
    fn sorts_by_all_supported_orders() {
        let mut eng = CoreEngine::default();
        eng.set_tracks(sample_tracks());

        let by_title: Vec<i64> = eng
            .filter_and_sort("", false, SortOrder::Title)
            .iter()
            .map(|t| t.id)
            .collect();
        assert_eq!(by_title, vec![3, 2, 1]);

        let by_artist: Vec<i64> = eng
            .filter_and_sort("", false, SortOrder::Artist)
            .iter()
            .map(|t| t.id)
            .collect();
        assert_eq!(by_artist, vec![1, 3, 2]);

        let by_duration: Vec<i64> = eng
            .filter_and_sort("", false, SortOrder::Duration)
            .iter()
            .map(|t| t.id)
            .collect();
        assert_eq!(by_duration, vec![3, 1, 2]);

        let by_recent: Vec<i64> = eng
            .filter_and_sort("", false, SortOrder::Recent)
            .iter()
            .map(|t| t.id)
            .collect();
        assert_eq!(by_recent, vec![3, 2, 1]);
    }

    #[test]
    fn filters_favorites_and_finds_index() {
        let mut eng = CoreEngine::default();
        eng.set_tracks(sample_tracks());
        eng.set_favorites(vec!["2".into()]);

        let favs = eng.filter_and_sort("", true, SortOrder::Title);
        assert_eq!(favs.len(), 1);
        assert_eq!(favs[0].id, 2);
        assert_eq!(eng.find_index_by_key("3"), Some(2));
        assert_eq!(eng.find_index_by_key("missing"), None);
    }

    #[test]
    fn shuffle_keeps_anchor_first_and_contains_all_indices() {
        let order = build_shuffled_order(10, 4, 42);
        assert_eq!(order.len(), 10);
        assert_eq!(order[0], 4);
        let mut sorted = order.clone();
        sorted.sort();
        assert_eq!(sorted, (0..10).collect::<Vec<i32>>());
    }

    #[test]
    fn computes_next_and_prev_indices() {
        assert_eq!(next_index(0, 3, 0, false, 7), 1);
        assert_eq!(next_index(2, 3, 0, false, 7), -1);
        assert_eq!(next_index(2, 3, 2, false, 7), 0);
        assert_eq!(next_index(1, 3, 1, false, 7), 1);
        assert_eq!(prev_index(0, 3, 0, false, 7), 0);
        assert_eq!(prev_index(0, 3, 2, false, 7), 2);

        let nxt = next_index(0, 5, 2, true, 99);
        assert!((0..5).contains(&nxt));
        assert_ne!(nxt, 0);
    }

    #[test]
    fn formats_duration_cleanly() {
        assert_eq!(format_duration(0), "0:00");
        assert_eq!(format_duration(65_000), "1:05");
        assert_eq!(format_duration(195_000), "3:15");
    }
}

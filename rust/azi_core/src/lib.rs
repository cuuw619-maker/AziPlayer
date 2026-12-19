pub mod api;
pub mod audio_fft;
pub mod crash_shield;
pub mod crypto;
pub mod lyrics;
pub mod messenger;
pub mod plugins;
pub mod wgsl_glow;

use std::cmp::Ordering;
use std::collections::{HashMap, HashSet};
use std::sync::{Mutex, OnceLock};

use jni::objects::{JClass, JString};
use jni::sys::{jboolean, jbyteArray, jfloat, jint, jintArray, jlong, jstring, JNI_TRUE};
use jni::JNIEnv;
use serde::{Deserialize, Serialize};

use crate::crypto::{generate_identity_keypair, public_key_from_private};
use crate::lyrics::parse_synclrc_lyrics;
use crate::messenger::{
    build_session_security_summary, canonical_chat_id, open_chat_messages_batch,
    seal_chat_message, RawEncryptedMessageInput,
};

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

// --- SyncLRC Parser JNI ---

#[no_mangle]
pub extern "system" fn Java_com_example_rust_AziNativeCore_nativeParseSyncLrc(
    mut env: JNIEnv,
    _class: JClass,
    raw_lrc: JString,
    fallback_plain: JString,
    track_duration_ms: jlong,
) -> jstring {
    let raw = read_jstring(&mut env, &raw_lrc).unwrap_or_default();
    let plain = read_jstring(&mut env, &fallback_plain).unwrap_or_default();
    let json = crash_shield::guard_panic_or(
        "jni.parseSyncLrc",
        r#"{"mode":"plain","lines":[]}"#.to_string(),
        || {
            let parsed = parse_synclrc_lyrics(&raw, &plain, track_duration_ms as i64);
            let processed = plugins::apply_lyrics_plugins(parsed, 0);
            serde_json::to_string(&processed)
                .unwrap_or_else(|_| r#"{"mode":"plain","lines":[]}"#.to_string())
        },
    );
    make_jstring(&mut env, &json)
}

// --- Crash Shield & Plugin Sandbox JNI ---

#[no_mangle]
pub extern "system" fn Java_com_example_rust_AziNativeCore_nativeRecordCrash(
    mut env: JNIEnv,
    _class: JClass,
    source: JString,
    message: JString,
    stack_trace: JString,
    fatal: jboolean,
) -> jstring {
    let s = read_jstring(&mut env, &source).unwrap_or_default();
    let m = read_jstring(&mut env, &message).unwrap_or_default();
    let st = read_jstring(&mut env, &stack_trace).unwrap_or_default();
    let entry = crash_shield::record_crash(&s, &m, &st, fatal == JNI_TRUE);
    let json = serde_json::to_string(&entry).unwrap_or_else(|_| "{}".to_string());
    make_jstring(&mut env, &json)
}

#[no_mangle]
pub extern "system" fn Java_com_example_rust_AziNativeCore_nativeGetCrashLogs(
    mut env: JNIEnv,
    _class: JClass,
) -> jstring {
    let logs = crash_shield::get_crash_logs();
    let json = serde_json::to_string(&logs).unwrap_or_else(|_| "[]".to_string());
    make_jstring(&mut env, &json)
}

#[no_mangle]
pub extern "system" fn Java_com_example_rust_AziNativeCore_nativeClearCrashLogs(
    _env: JNIEnv,
    _class: JClass,
) {
    crash_shield::clear_crash_logs();
}

#[no_mangle]
pub extern "system" fn Java_com_example_rust_AziNativeCore_nativeSetSafeMode(
    _env: JNIEnv,
    _class: JClass,
    enabled: jboolean,
) {
    plugins::set_safe_mode(enabled == JNI_TRUE);
}

#[no_mangle]
pub extern "system" fn Java_com_example_rust_AziNativeCore_nativeListPlugins(
    mut env: JNIEnv,
    _class: JClass,
) -> jstring {
    let json = crash_shield::guard_panic_or("jni.listPlugins", "[]".to_string(), || {
        serde_json::to_string(&plugins::list_plugins()).unwrap_or_else(|_| "[]".to_string())
    });
    make_jstring(&mut env, &json)
}

#[no_mangle]
pub extern "system" fn Java_com_example_rust_AziNativeCore_nativeUpsertPluginJson(
    mut env: JNIEnv,
    _class: JClass,
    raw_json: JString,
) -> jstring {
    let raw = read_jstring(&mut env, &raw_json).unwrap_or_default();
    let out = match crash_shield::guard_panic("jni.upsertPlugin", || plugins::upsert_plugin_json(&raw)) {
        Ok(Ok(manifest)) => serde_json::json!({
            "ok": true,
            "plugin": manifest,
            "plugins": plugins::list_plugins(),
        })
        .to_string(),
        Ok(Err(err)) => serde_json::json!({ "ok": false, "error": err }).to_string(),
        Err(err) => serde_json::json!({ "ok": false, "error": err }).to_string(),
    };
    make_jstring(&mut env, &out)
}

#[no_mangle]
pub extern "system" fn Java_com_example_rust_AziNativeCore_nativeTogglePlugin(
    mut env: JNIEnv,
    _class: JClass,
    plugin_id: JString,
    enabled: jboolean,
) -> jstring {
    let id = read_jstring(&mut env, &plugin_id).unwrap_or_default();
    let out = match crash_shield::guard_panic("jni.togglePlugin", || {
        plugins::set_plugin_enabled(&id, enabled == JNI_TRUE)
    }) {
        Ok(Ok(list)) => serde_json::json!({ "ok": true, "plugins": list }).to_string(),
        Ok(Err(err)) => serde_json::json!({ "ok": false, "error": err }).to_string(),
        Err(err) => serde_json::json!({ "ok": false, "error": err }).to_string(),
    };
    make_jstring(&mut env, &out)
}

#[no_mangle]
pub extern "system" fn Java_com_example_rust_AziNativeCore_nativeRemovePlugin(
    mut env: JNIEnv,
    _class: JClass,
    plugin_id: JString,
) -> jstring {
    let id = read_jstring(&mut env, &plugin_id).unwrap_or_default();
    let out = match crash_shield::guard_panic("jni.removePlugin", || plugins::remove_plugin(&id)) {
        Ok(Ok(list)) => serde_json::json!({ "ok": true, "plugins": list }).to_string(),
        Ok(Err(err)) => serde_json::json!({ "ok": false, "error": err }).to_string(),
        Err(err) => serde_json::json!({ "ok": false, "error": err }).to_string(),
    };
    make_jstring(&mut env, &out)
}

#[no_mangle]
pub extern "system" fn Java_com_example_rust_AziNativeCore_nativeDisableAllPlugins(
    mut env: JNIEnv,
    _class: JClass,
) -> jstring {
    let json = crash_shield::guard_panic_or("jni.disableAllPlugins", "[]".to_string(), || {
        serde_json::to_string(&plugins::disable_all_plugins()).unwrap_or_else(|_| "[]".to_string())
    });
    make_jstring(&mut env, &json)
}

#[no_mangle]
pub extern "system" fn Java_com_example_rust_AziNativeCore_nativeExportPluginsJson(
    mut env: JNIEnv,
    _class: JClass,
) -> jstring {
    let json = crash_shield::guard_panic_or(
        "jni.exportPlugins",
        "[]".to_string(),
        plugins::export_plugins_json,
    );
    make_jstring(&mut env, &json)
}

#[no_mangle]
pub extern "system" fn Java_com_example_rust_AziNativeCore_nativeImportPluginsJson(
    mut env: JNIEnv,
    _class: JClass,
    raw_json: JString,
) -> jstring {
    let raw = read_jstring(&mut env, &raw_json).unwrap_or_default();
    let out = match crash_shield::guard_panic("jni.importPlugins", || plugins::import_plugins_json(&raw)) {
        Ok(Ok(list)) => serde_json::json!({ "ok": true, "plugins": list }).to_string(),
        Ok(Err(err)) => serde_json::json!({ "ok": false, "error": err }).to_string(),
        Err(err) => serde_json::json!({ "ok": false, "error": err }).to_string(),
    };
    make_jstring(&mut env, &out)
}

#[no_mangle]
pub extern "system" fn Java_com_example_rust_AziNativeCore_nativeGetShaderOverridesJson(
    mut env: JNIEnv,
    _class: JClass,
) -> jstring {
    let json = crash_shield::guard_panic_or(
        "jni.shaderOverrides",
        "{}".to_string(),
        || serde_json::to_string(&plugins::active_shader_overrides()).unwrap_or_else(|_| "{}".to_string()),
    );
    make_jstring(&mut env, &json)
}

// --- WGSL Glow Shader JNI ---

#[no_mangle]
pub extern "system" fn Java_com_example_rust_AziNativeCore_nativeGetWgslStatusJson(
    mut env: JNIEnv,
    _class: JClass,
) -> jstring {
    let json = crash_shield::guard_panic_or(
        "jni.wgslStatus",
        r#"{"wgslLoaded":false}"#.to_string(),
        wgsl_glow::wgsl_backend_status_json,
    );
    make_jstring(&mut env, &json)
}

#[no_mangle]
pub extern "system" fn Java_com_example_rust_AziNativeCore_nativeRenderWgslGlowFrame(
    env: JNIEnv,
    _class: JClass,
    width: jint,
    height: jint,
    time_sec: jfloat,
    energy: jfloat,
    intensity: jfloat,
    is_dark: jboolean,
    color_a: jlong,
    color_b: jlong,
    color_c: jlong,
) -> jbyteArray {
    let bytes = crash_shield::guard_panic_or(
        "jni.wgslGlowFrame",
        Vec::new(),
        || {
            wgsl_glow::render_ambient_glow_rgba(wgsl_glow::WgslGlowParams {
                width: width.clamp(8, 128) as usize,
                height: height.clamp(8, 128) as usize,
                time_sec,
                energy,
                intensity,
                is_dark: is_dark == JNI_TRUE,
                color_a: wgsl_glow::unpack_argb_rgb(color_a as i64),
                color_b: wgsl_glow::unpack_argb_rgb(color_b as i64),
                color_c: wgsl_glow::unpack_argb_rgb(color_c as i64),
            })
        },
    );
    match env.byte_array_from_slice(&bytes) {
        Ok(arr) => arr.into_raw(),
        Err(_) => std::ptr::null_mut(),
    }
}

// --- Messenger & E2EE Crypto JNI ---

#[no_mangle]
pub extern "system" fn Java_com_example_rust_AziNativeCore_nativeGenerateIdentityKeypair(
    mut env: JNIEnv,
    _class: JClass,
) -> jstring {
    let json = match generate_identity_keypair() {
        Ok(pair) => serde_json::to_string(&pair).unwrap_or_default(),
        Err(_) => String::new(),
    };
    make_jstring(&mut env, &json)
}

#[no_mangle]
pub extern "system" fn Java_com_example_rust_AziNativeCore_nativePublicKeyFromPrivate(
    mut env: JNIEnv,
    _class: JClass,
    private_key_b64: JString,
) -> jstring {
    let raw = read_jstring(&mut env, &private_key_b64).unwrap_or_default();
    let pub_b64 = public_key_from_private(&raw).unwrap_or_default();
    make_jstring(&mut env, &pub_b64)
}

#[no_mangle]
pub extern "system" fn Java_com_example_rust_AziNativeCore_nativeCanonicalChatId(
    mut env: JNIEnv,
    _class: JClass,
    uid_a: JString,
    uid_b: JString,
) -> jstring {
    let a = read_jstring(&mut env, &uid_a).unwrap_or_default();
    let b = read_jstring(&mut env, &uid_b).unwrap_or_default();
    let cid = canonical_chat_id(&a, &b);
    make_jstring(&mut env, &cid)
}

#[no_mangle]
pub extern "system" fn Java_com_example_rust_AziNativeCore_nativeSafetyFingerprint(
    mut env: JNIEnv,
    _class: JClass,
    our_pub_b64: JString,
    peer_pub_b64: JString,
) -> jstring {
    let a = read_jstring(&mut env, &our_pub_b64).unwrap_or_default();
    let b = read_jstring(&mut env, &peer_pub_b64).unwrap_or_default();
    let fp = build_session_security_summary(&a, &b);
    make_jstring(&mut env, &fp)
}

#[no_mangle]
pub extern "system" fn Java_com_example_rust_AziNativeCore_nativeSealChatMessage(
    mut env: JNIEnv,
    _class: JClass,
    our_priv_b64: JString,
    peer_pub_b64: JString,
    chat_id: JString,
    kind: JString,
    text: JString,
    media_b64: JString,
    media_mime_type: JString,
    media_duration_ms: jlong,
) -> jstring {
    let priv_k = read_jstring(&mut env, &our_priv_b64).unwrap_or_default();
    let peer_k = read_jstring(&mut env, &peer_pub_b64).unwrap_or_default();
    let cid = read_jstring(&mut env, &chat_id).unwrap_or_default();
    let k = read_jstring(&mut env, &kind).unwrap_or_default();
    let t = read_jstring(&mut env, &text).unwrap_or_default();
    let mb = read_jstring(&mut env, &media_b64).unwrap_or_default();
    let mm = read_jstring(&mut env, &media_mime_type).unwrap_or_default();

    let json = seal_chat_message(
        &priv_k,
        &peer_k,
        &cid,
        &k,
        &t,
        &mb,
        &mm,
        media_duration_ms as i64,
    );
    make_jstring(&mut env, &json)
}

#[no_mangle]
pub extern "system" fn Java_com_example_rust_AziNativeCore_nativeOpenChatMessagesBatch(
    mut env: JNIEnv,
    _class: JClass,
    my_uid: JString,
    our_priv_b64: JString,
    peer_pub_b64: JString,
    chat_id: JString,
    messages_json: JString,
) -> jstring {
    let uid = read_jstring(&mut env, &my_uid).unwrap_or_default();
    let priv_k = read_jstring(&mut env, &our_priv_b64).unwrap_or_default();
    let peer_k = read_jstring(&mut env, &peer_pub_b64).unwrap_or_default();
    let cid = read_jstring(&mut env, &chat_id).unwrap_or_default();
    let raw_json = read_jstring(&mut env, &messages_json).unwrap_or_else(|| "[]".to_string());

    let parsed: Vec<RawEncryptedMessageInput> =
        serde_json::from_str(&raw_json).unwrap_or_default();
    let opened = open_chat_messages_batch(&uid, &priv_k, &peer_k, &cid, parsed);
    let out_json = serde_json::to_string(&opened).unwrap_or_else(|_| "[]".to_string());
    make_jstring(&mut env, &out_json)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::crypto::{decrypt_chat_payload, encrypt_chat_payload};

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

        let ranked = eng.filter_and_sort("gold", false, SortOrder::Title);
        assert_eq!(ranked.len(), 2);
        assert_eq!(ranked[0].id, 2);
        assert_eq!(ranked[1].id, 3);
    }

    #[test]
    fn e2ee_roundtrip_and_tamper_detection() {
        let alice = generate_identity_keypair().expect("alice keygen");
        let bob = generate_identity_keypair().expect("bob keygen");
        let chat_id = canonical_chat_id("alice", "bob");
        assert_eq!(chat_id, "alice_bob");

        let fp_alice = build_session_security_summary(&alice.public_key_b64, &bob.public_key_b64);
        let fp_bob = build_session_security_summary(&bob.public_key_b64, &alice.public_key_b64);
        assert_eq!(fp_alice, fp_bob);
        assert!(!fp_alice.is_empty());

        let sealed_json = seal_chat_message(
            &alice.private_key_b64,
            &bob.public_key_b64,
            &chat_id,
            "text",
            "Привет, это зашифровано в Rust!",
            "",
            "",
            0,
        );
        let env: crate::crypto::EncryptedEnvelope = serde_json::from_str(&sealed_json).unwrap();
        assert!(env.ok);

        let opened = open_chat_messages_batch(
            "bob",
            &bob.private_key_b64,
            &alice.public_key_b64,
            &chat_id,
            vec![RawEncryptedMessageInput {
                message_id: "m1".into(),
                sender_uid: "alice".into(),
                kind: "text".into(),
                ciphertext_b64: env.ciphertext_b64.clone(),
                nonce_b64: env.nonce_b64.clone(),
                sender_pub_key_b64: alice.public_key_b64.clone(),
                media_duration_ms: 0,
                created_at_ms: 1000,
                reactions: HashMap::new(),
            }],
        );
        assert_eq!(opened.len(), 1);
        assert_eq!(opened[0].text, "Привет, это зашифровано в Rust!");
        assert!(opened[0].decrypt_error.is_none());

        // Wrong AAD chatId must fail decryption
        let wrong_aad = decrypt_chat_payload(
            &bob.private_key_b64,
            &alice.public_key_b64,
            "evil_chat",
            &env.ciphertext_b64,
            &env.nonce_b64,
        );
        assert!(wrong_aad.is_err());

        // Raw binary encrypt/decrypt
        let enc = encrypt_chat_payload(&alice.private_key_b64, &bob.public_key_b64, &chat_id, b"raw-bytes");
        let dec = decrypt_chat_payload(&bob.private_key_b64, &alice.public_key_b64, &chat_id, &enc.ciphertext_b64, &enc.nonce_b64).unwrap();
        assert_eq!(dec, b"raw-bytes");
    }

    #[test]
    fn parses_synclrc_karaoke_word_timings() {
        let lrc = "[ti:Midnight]\n[00:12.34]<00:12.34>Ночной <00:12.90>город <00:13.50>спит\n[00:15.00]<00:15.00>Вторые <00:15.60>слова\n";
        let parsed = parse_synclrc_lyrics(lrc, "", 180_000);
        assert_eq!(parsed.mode, "karaoke");
        assert_eq!(parsed.lines.len(), 2);
        assert_eq!(parsed.lines[0].words.len(), 3);
        assert_eq!(parsed.lines[0].words[0].text, "Ночной");
        assert_eq!(parsed.lines[0].words[0].start_ms, 12_340);
        assert_eq!(parsed.lines[0].words[1].text, "город");
        assert_eq!(parsed.lines[0].words[1].start_ms, 12_900);
        assert_eq!(parsed.lines[0].words[2].text, "спит");
    }

    #[test]
    fn crash_shield_catches_panics_and_logs_them() {
        crash_shield::clear_crash_logs();
        let res: Result<i32, String> = crash_shield::guard_panic("test.panic", || {
            panic!("boom inside rust");
        });
        assert!(res.is_err());
        let logs = crash_shield::get_crash_logs();
        assert!(!logs.is_empty());
        assert_eq!(logs[0].source, "test.panic");
        assert!(logs[0].message.contains("boom inside rust"));
    }

    #[test]
    fn plugin_sandbox_rejects_dcl_and_validates_declarative_json() {
        let bad = r#"{"id":"evil","name":"Evil","version":"1.0","author":"x","category":"shader","enabled":true,"description":"dcl","configJson":"{\"path\":\"evil.dex\"}"}"#;
        assert!(plugins::validate_plugin_json(bad).is_err());

        let good = r#"{"id":"custom_neon_glow","name":"Неон","version":"1.0.0","author":"User","category":"shader","enabled":true,"description":"Мягкое свечение","configJson":"{\"glowIntensity\":1.15,\"speedMultiplier\":1.2}"}"#;
        let validated = plugins::validate_plugin_json(good).expect("valid plugin");
        assert_eq!(validated.id, "custom_neon_glow");
        assert_eq!(validated.category, "shader");
    }

    #[test]
    fn fft_bars_and_smoothing_stay_normalized() {
        let wave: Vec<f32> = (0..256).map(|i| ((i as f32) * 0.25).sin()).collect();
        let raw = audio_fft::compute_fft_bars(&wave, 16);
        assert_eq!(raw.len(), 16);
        assert!(raw.iter().all(|v| (0.0..=1.0).contains(v)));
        let smoothed = audio_fft::smooth_bars(&vec![0.0; 16], &raw, 0.5, 0.2);
        let energy = audio_fft::compute_energy(&smoothed);
        assert!((0.0..=1.0).contains(&energy));
    }

    #[test]
    fn parses_syllables_srt_vtt_and_json_lyrics() {
        let syl = "[00:05.00]<00:05.00>не<00:05.25>бо <00:05.60>поёт";
        let p_syl = parse_synclrc_lyrics(syl, "", 30_000);
        assert_eq!(p_syl.mode, "karaoke");
        assert_eq!(p_syl.lines[0].words.len(), 3);
        assert_eq!(p_syl.lines[0].words[0].text, "не");
        assert_eq!(p_syl.lines[0].words[1].text, "бо");
        assert!(!p_syl.lines[0].words[1].space_before);
        assert!(p_syl.lines[0].words[2].space_before);

        let srt = "1\n00:00:01,000 --> 00:00:03,500\nПервая строка\n\n2\n00:00:09,000 --> 00:00:12,000\nВторая строка\n";
        let p_srt = parse_synclrc_lyrics(srt, "", 30_000);
        assert_eq!(p_srt.lines.len(), 2);
        assert_eq!(p_srt.lines[0].start_ms, 1_000);
        assert_eq!(p_srt.lines[0].end_ms, 3_500);
        assert_eq!(p_srt.lines[1].start_ms, 9_000);

        let vtt = "WEBVTT\n\n00:02.100 --> 00:04.900\n<00:02.100>Привет <00:02.800>мир\n";
        let p_vtt = parse_synclrc_lyrics(vtt, "", 30_000);
        assert_eq!(p_vtt.mode, "karaoke");
        assert_eq!(p_vtt.lines.len(), 1);
        assert_eq!(p_vtt.lines[0].words[0].text, "Привет");

        let json_l = r#"{"lines":[{"startMs":1000,"endMs":2400,"text":"Glow night"}]}"#;
        let p_json = parse_synclrc_lyrics(json_l, "", 30_000);
        assert_eq!(p_json.lines.len(), 1);
        assert_eq!(p_json.lines[0].text, "Glow night");
    }

    #[test]
    fn default_plugins_are_empty_and_wgsl_renders_rgba() {
        assert!(plugins::default_plugins().is_empty());
        assert!(wgsl_glow::AMBIENT_GLOW_WGSL.contains("fn fs_main"));
        let frame = wgsl_glow::render_ambient_glow_rgba(wgsl_glow::WgslGlowParams {
            width: 16,
            height: 16,
            time_sec: 1.5,
            energy: 0.4,
            intensity: 0.9,
            is_dark: true,
            color_a: [0.8, 0.2, 0.4],
            color_b: [0.2, 0.5, 0.9],
            color_c: [0.5, 0.3, 0.7],
        });
        assert_eq!(frame.len(), 16 * 16 * 4);
        assert_eq!(frame[3], 255);
    }
}

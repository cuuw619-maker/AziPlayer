//! Public flutter_rust_bridge v2 API surface.
//! Every entry point is guarded with `crash_shield::guard_panic` so a panic in Rust
//! is captured into the Crash Shield ring buffer instead of terminating the app.

use crate::audio_fft::{compute_crossfade_gains, compute_energy, compute_fft_bars, smooth_bars};
use crate::crash_shield::{self, CrashEntry};
use crate::crypto::{generate_identity_keypair, public_key_from_private};
use crate::lyrics::{parse_synclrc_lyrics, ParsedLyrics};
use crate::messenger::{build_session_security_summary, canonical_chat_id, seal_chat_message};
use crate::plugins::{
    self, AudioEqOverrides, PluginManifest, ShaderOverrides,
};
use crate::wgsl_glow;
use crate::{build_shuffled_order, format_duration, next_index, prev_index};

pub fn core_version() -> String {
    "azi_core 0.3.0-alpha (frb v2 + wgsl + synclrc-waterfall + audio-dsp)".to_string()
}

pub fn frb_format_duration(ms: i64) -> String {
    crash_shield::guard_panic_or("rust.format_duration", "0:00".to_string(), || {
        format_duration(ms)
    })
}

pub fn frb_build_shuffled_order(count: u32, anchor_index: u32, seed: i64) -> Vec<i32> {
    crash_shield::guard_panic_or("rust.shuffle", Vec::new(), || {
        build_shuffled_order(count as usize, anchor_index as usize, seed as u64)
    })
}

pub fn frb_next_index(
    current_index: i32,
    count: u32,
    repeat_mode: i32,
    shuffle_enabled: bool,
    seed: i64,
) -> i32 {
    crash_shield::guard_panic_or("rust.next_index", -1, || {
        next_index(current_index, count as usize, repeat_mode, shuffle_enabled, seed as u64)
    })
}

pub fn frb_prev_index(
    current_index: i32,
    count: u32,
    repeat_mode: i32,
    shuffle_enabled: bool,
    seed: i64,
) -> i32 {
    crash_shield::guard_panic_or("rust.prev_index", 0, || {
        prev_index(current_index, count as usize, repeat_mode, shuffle_enabled, seed as u64)
    })
}

/// Parses SyncLRC lyrics and applies active declarative lyrics plugins (timing offset / tag cleanup).
pub fn frb_parse_lyrics_with_plugins(
    raw_lrc: String,
    fallback_plain: String,
    track_duration_ms: i64,
    extra_offset_ms: i64,
) -> Result<String, String> {
    crash_shield::guard_panic("rust.lyrics", || {
        let parsed = parse_synclrc_lyrics(&raw_lrc, &fallback_plain, track_duration_ms);
        let processed: ParsedLyrics = plugins::apply_lyrics_plugins(parsed, extra_offset_ms);
        serde_json::to_string(&processed)
            .unwrap_or_else(|_| r#"{"mode":"plain","lines":[]}"#.to_string())
    })
}

// --- E2EE helpers ---

pub fn frb_generate_identity_keypair() -> Result<String, String> {
    crash_shield::guard_panic("rust.crypto.keygen", || {
        generate_identity_keypair()
            .and_then(|kp| serde_json::to_string(&kp).map_err(|e| e.to_string()))
    })?
}

pub fn frb_derive_public_key(private_key_b64: String) -> Result<String, String> {
    crash_shield::guard_panic("rust.crypto.pubkey", || {
        public_key_from_private(&private_key_b64)
    })?
}

pub fn frb_canonical_chat_id(uid_a: String, uid_b: String) -> String {
    crash_shield::guard_panic_or("rust.chat.id", String::new(), || {
        canonical_chat_id(&uid_a, &uid_b)
    })
}

pub fn frb_safety_fingerprint(our_pub_b64: String, peer_pub_b64: String) -> String {
    crash_shield::guard_panic_or("rust.crypto.fingerprint", String::new(), || {
        build_session_security_summary(&our_pub_b64, &peer_pub_b64)
    })
}

pub fn frb_seal_chat_message(
    our_priv_b64: String,
    peer_pub_b64: String,
    chat_id: String,
    kind: String,
    text: String,
    media_b64: String,
    media_mime_type: String,
    media_duration_ms: i64,
) -> Result<String, String> {
    crash_shield::guard_panic("rust.crypto.seal", || {
        seal_chat_message(
            &our_priv_b64,
            &peer_pub_b64,
            &chat_id,
            &kind,
            &text,
            &media_b64,
            &media_mime_type,
            media_duration_ms,
        )
    })
}

// --- Declarative Plugin Sandbox API (Zero DCL) ---

pub fn frb_list_plugins_json() -> String {
    crash_shield::guard_panic_or("rust.plugins.list", "[]".to_string(), || {
        let items: Vec<PluginManifest> = plugins::list_plugins();
        serde_json::to_string(&items).unwrap_or_else(|_| "[]".to_string())
    })
}

pub fn frb_upsert_plugin_json(raw_json: String) -> Result<String, String> {
    crash_shield::guard_panic("rust.plugins.upsert", || {
        plugins::upsert_plugin_json(&raw_json)
            .and_then(|p| serde_json::to_string(&p).map_err(|e| e.to_string()))
    })?
}

pub fn frb_toggle_plugin(id: String, enabled: bool) -> Result<String, String> {
    crash_shield::guard_panic("rust.plugins.toggle", || {
        plugins::set_plugin_enabled(&id, enabled)
            .and_then(|list| serde_json::to_string(&list).map_err(|e| e.to_string()))
    })?
}

pub fn frb_remove_plugin(id: String) -> Result<String, String> {
    crash_shield::guard_panic("rust.plugins.remove", || {
        plugins::remove_plugin(&id)
            .and_then(|list| serde_json::to_string(&list).map_err(|e| e.to_string()))
    })?
}

pub fn frb_disable_all_plugins() -> String {
    crash_shield::guard_panic_or("rust.plugins.safe_mode", "[]".to_string(), || {
        let list = plugins::disable_all_plugins();
        serde_json::to_string(&list).unwrap_or_else(|_| "[]".to_string())
    })
}

pub fn frb_export_plugins_json() -> String {
    crash_shield::guard_panic_or("rust.plugins.export", "[]".to_string(), plugins::export_plugins_json)
}

pub fn frb_import_plugins_json(raw_json: String) -> Result<String, String> {
    crash_shield::guard_panic("rust.plugins.import", || {
        plugins::import_plugins_json(&raw_json)
            .and_then(|list| serde_json::to_string(&list).map_err(|e| e.to_string()))
    })?
}

pub fn frb_active_shader_overrides_json() -> String {
    crash_shield::guard_panic_or(
        "rust.plugins.shader_overrides",
        serde_json::to_string(&ShaderOverrides::default()).unwrap_or_else(|_| "{}".to_string()),
        || serde_json::to_string(&plugins::active_shader_overrides()).unwrap_or_else(|_| "{}".to_string()),
    )
}

pub fn frb_active_audio_eq_json() -> String {
    crash_shield::guard_panic_or(
        "rust.plugins.audio_eq",
        serde_json::to_string(&AudioEqOverrides::default()).unwrap_or_else(|_| "{}".to_string()),
        || serde_json::to_string(&plugins::active_audio_eq_overrides()).unwrap_or_else(|_| "{}".to_string()),
    )
}

// --- Visualizer FFT API ---

pub fn frb_compute_fft_bars(samples: Vec<f32>, bar_count: u32, prev_bars: Vec<f32>) -> Vec<f32> {
    crash_shield::guard_panic_or("rust.fft", vec![0.0; bar_count.clamp(4, 64) as usize], || {
        let raw = compute_fft_bars(&samples, bar_count as usize);
        smooth_bars(&prev_bars, &raw, 0.55, 0.22)
    })
}

pub fn frb_compute_audio_energy(bars: Vec<f32>) -> f32 {
    crash_shield::guard_panic_or("rust.fft.energy", 0.0, || compute_energy(&bars))
}

pub fn frb_crossfade_gains(progress: f32) -> Vec<f32> {
    crash_shield::guard_panic_or("rust.dsp.crossfade", vec![1.0, 0.0], || {
        let (out_g, in_g) = compute_crossfade_gains(progress);
        vec![out_g, in_g]
    })
}

// --- Crash Shield Ring Buffer API ---

pub fn frb_record_crash(source: String, message: String, stack_trace: String, fatal: bool) -> String {
    let entry: CrashEntry = crash_shield::record_crash(&source, &message, &stack_trace, fatal);
    serde_json::to_string(&entry).unwrap_or_else(|_| "{}".to_string())
}

pub fn frb_get_crash_logs_json() -> String {
    let logs = crash_shield::get_crash_logs();
    serde_json::to_string(&logs).unwrap_or_else(|_| "[]".to_string())
}

pub fn frb_clear_crash_logs() {
    crash_shield::clear_crash_logs();
}

// --- WGSL Glow Shader API ---

pub fn frb_wgsl_status_json() -> String {
    crash_shield::guard_panic_or(
        "rust.wgsl.status",
        r#"{"wgslLoaded":false}"#.to_string(),
        wgsl_glow::wgsl_backend_status_json,
    )
}

pub fn frb_render_wgsl_glow_frame(
    width: u32,
    height: u32,
    time_sec: f32,
    energy: f32,
    intensity: f32,
    is_dark: bool,
    color_a: i64,
    color_b: i64,
    color_c: i64,
) -> Vec<u8> {
    crash_shield::guard_panic_or("rust.wgsl.render", Vec::new(), || {
        wgsl_glow::render_ambient_glow_rgba(wgsl_glow::WgslGlowParams {
            width: width.clamp(8, 128) as usize,
            height: height.clamp(8, 128) as usize,
            time_sec,
            energy,
            intensity,
            is_dark,
            color_a: wgsl_glow::unpack_argb_rgb(color_a),
            color_b: wgsl_glow::unpack_argb_rgb(color_b),
            color_c: wgsl_glow::unpack_argb_rgb(color_c),
        })
    })
}

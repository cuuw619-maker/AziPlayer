//! WGSL ambient glow shader module for Rust (`azi_core`).
//!
//! Ships real WGSL source (`shaders/ambient_glow.wgsl`) with a matching
//! deterministic CPU uniform evaluator that renders compact RGBA8 frames
//! on devices without an active `wgpu` GPU adapter, ensuring smooth playback
//! and zero black screens on older phones or emulators.

pub const AMBIENT_GLOW_WGSL: &str = include_str!("../shaders/ambient_glow.wgsl");

#[derive(Clone, Copy, Debug)]
pub struct WgslGlowParams {
    pub width: usize,
    pub height: usize,
    pub time_sec: f32,
    pub energy: f32,
    pub intensity: f32,
    pub is_dark: bool,
    pub color_a: [f32; 3],
    pub color_b: [f32; 3],
    pub color_c: [f32; 3],
}

fn orb_field(ux: f32, uy: f32, cx: f32, cy: f32, radius: f32) -> f32 {
    let dx = ux - cx;
    let dy = uy - cy;
    let d = (dx * dx + dy * dy).sqrt() / radius.max(0.05);
    (1.0 - d).clamp(0.0, 1.0).powf(1.9)
}

fn mix_rgb(base: [f32; 3], target: [f32; 3], t: f32) -> [f32; 3] {
    let k = t.clamp(0.0, 1.0);
    [
        base[0] + (target[0] - base[0]) * k,
        base[1] + (target[1] - base[1]) * k,
        base[2] + (target[2] - base[2]) * k,
    ]
}

/// Evaluates the exact same math as `shaders/ambient_glow.wgsl` into RGBA8 bytes.
/// Kept intentionally low-res (typically 48x48 or 64x64) so linear GPU upscaling
/// produces silky-smooth aura gradients at minimal CPU/battery cost.
pub fn render_ambient_glow_rgba(params: WgslGlowParams) -> Vec<u8> {
    let w = params.width.clamp(8, 128);
    let h = params.height.clamp(8, 128);
    let mut out = vec![0u8; w * h * 4];

    let base = if params.is_dark {
        [0.031, 0.031, 0.043]
    } else {
        [0.961, 0.957, 0.941]
    };

    let t = params.time_sec * 0.22;
    let pulse = 0.92 + params.energy.clamp(0.0, 1.0) * 0.16;

    let c0x = 0.26 + (t * 0.9).sin() * 0.08;
    let c0y = 0.24 + (t * 0.7).cos() * 0.06;
    let c1x = 0.74 + (t * 0.6).cos() * 0.07;
    let c1y = 0.44 + (t * 0.8).sin() * 0.08;
    let c2x = 0.42 + (t * 0.5 + 1.4).sin() * 0.09;
    let c2y = 0.80 + (t * 0.6 + 0.7).cos() * 0.05;

    let gain = if params.is_dark { 0.52 } else { 0.24 } * params.intensity.clamp(0.1, 1.6) * pulse;
    let vig_strength = if params.is_dark { 0.34 } else { 0.14 };

    for y in 0..h {
        let uy = y as f32 / (h - 1).max(1) as f32;
        let vig = ((uy - 0.45) / 0.55).clamp(0.0, 1.0);
        let vig_smooth = vig * vig * (3.0 - 2.0 * vig) * vig_strength;
        for x in 0..w {
            let ux = x as f32 / (w - 1).max(1) as f32;
            let w0 = orb_field(ux, uy, c0x, c0y, 0.78) * gain;
            let w1 = orb_field(ux, uy, c1x, c1y, 0.72) * gain * 0.88;
            let w2 = orb_field(ux, uy, c2x, c2y, 0.82) * gain * 0.74;

            let mut col = mix_rgb(base, params.color_a, w0.clamp(0.0, 0.85));
            col = mix_rgb(col, params.color_b, w1.clamp(0.0, 0.80));
            col = mix_rgb(col, params.color_c, w2.clamp(0.0, 0.75));
            col = mix_rgb(col, base, vig_smooth);

            let idx = (y * w + x) * 4;
            out[idx] = (col[0].clamp(0.0, 1.0) * 255.0) as u8;
            out[idx + 1] = (col[1].clamp(0.0, 1.0) * 255.0) as u8;
            out[idx + 2] = (col[2].clamp(0.0, 1.0) * 255.0) as u8;
            out[idx + 3] = 255;
        }
    }
    out
}

pub fn wgsl_backend_status_json() -> String {
    serde_json::json!({
        "wgslLoaded": true,
        "shaderName": "ambient_glow.wgsl",
        "shaderBytes": AMBIENT_GLOW_WGSL.len(),
        "gpuFeatureEnabled": cfg!(feature = "wgpu-gpu"),
        "entryPoints": ["vs_main", "fs_main"],
        "mode": if cfg!(feature = "wgpu-gpu") { "wgpu" } else { "wgsl-soft-fallback" }
    })
    .to_string()
}

pub fn unpack_argb_rgb(argb: i64) -> [f32; 3] {
    let u = argb as u32;
    [
        ((u >> 16) & 0xFF) as f32 / 255.0,
        ((u >> 8) & 0xFF) as f32 / 255.0,
        (u & 0xFF) as f32 / 255.0,
    ]
}

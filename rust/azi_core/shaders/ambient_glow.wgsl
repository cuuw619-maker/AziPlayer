// Azi Player — WGSL atmospheric cover glow shader for Rust wgpu pipelines.
// Renders soft drifting radial orbs derived from dominant album-art colors.

struct GlowUniforms {
    resolution: vec2<f32>,
    time: f32,
    energy: f32,
    color_a: vec4<f32>,
    color_b: vec4<f32>,
    color_c: vec4<f32>,
    base_color: vec4<f32>,
    intensity: f32,
    is_dark: f32,
    _pad0: f32,
    _pad1: f32,
};

@group(0) @binding(0)
var<uniform> u: GlowUniforms;

struct VertexOut {
    @builtin(position) pos: vec4<f32>,
    @location(0) uv: vec2<f32>,
};

@vertex
fn vs_main(@builtin(vertex_index) idx: u32) -> VertexOut {
    var positions = array<vec2<f32>, 3>(
        vec2<f32>(-1.0, -1.0),
        vec2<f32>(3.0, -1.0),
        vec2<f32>(-1.0, 3.0),
    );
    let p = positions[idx];
    var out: VertexOut;
    out.pos = vec4<f32>(p, 0.0, 1.0);
    out.uv = p * 0.5 + vec2<f32>(0.5, 0.5);
    return out;
}

fn orb_field(uv: vec2<f32>, center: vec2<f32>, radius: f32) -> f32 {
    let d = length(uv - center) / max(radius, 0.05);
    return pow(clamp(1.0 - d, 0.0, 1.0), 1.9);
}

@fragment
fn fs_main(in: VertexOut) -> @location(0) vec4<f32> {
    let uv = in.uv;
    let t = u.time * 0.22;
    let pulse = 0.92 + clamp(u.energy, 0.0, 1.0) * 0.16;

    let c0 = vec2<f32>(0.26 + sin(t * 0.9) * 0.08, 0.24 + cos(t * 0.7) * 0.06);
    let c1 = vec2<f32>(0.74 + cos(t * 0.6) * 0.07, 0.44 + sin(t * 0.8) * 0.08);
    let c2 = vec2<f32>(0.42 + sin(t * 0.5 + 1.4) * 0.09, 0.80 + cos(t * 0.6 + 0.7) * 0.05);

    let gain = select(0.24, 0.52, u.is_dark > 0.5) * clamp(u.intensity, 0.1, 1.6) * pulse;
    let w0 = orb_field(uv, c0, 0.78) * gain;
    let w1 = orb_field(uv, c1, 0.72) * gain * 0.88;
    let w2 = orb_field(uv, c2, 0.82) * gain * 0.74;

    var col = u.base_color.rgb;
    col = mix(col, u.color_a.rgb, clamp(w0, 0.0, 0.85));
    col = mix(col, u.color_b.rgb, clamp(w1, 0.0, 0.80));
    col = mix(col, u.color_c.rgb, clamp(w2, 0.0, 0.75));

    // Gentle bottom vignette so lyric text remains crisp.
    let vig = smoothstep(0.45, 1.0, uv.y) * select(0.14, 0.34, u.is_dark > 0.5);
    col = mix(col, u.base_color.rgb, vig);
    return vec4<f32>(clamp(col, vec3<f32>(0.0), vec3<f32>(1.0)), 1.0);
}

/// Lightweight pure-Rust spectral bar computation and glow smoothing
/// for the Dark Studio GLSL shader backdrop and mini-player visualizer.
pub fn compute_fft_bars(samples: &[f32], bar_count: usize) -> Vec<f32> {
    let count = bar_count.clamp(4, 64);
    if samples.is_empty() {
        return vec![0.0; count];
    }

    let n = samples.len().min(512);
    let slice = &samples[..n];
    let mut bars = vec![0.0f32; count];

    // Log-spaced Goertzel-like energy bins for crisp low/mid/high motion without external FFT deps.
    let half = (n / 2).max(1) as f32;
    for (b, slot) in bars.iter_mut().enumerate() {
        let t0 = b as f32 / count as f32;
        let t1 = (b + 1) as f32 / count as f32;
        let bin_f = ((t0 + t1) * 0.5).powf(1.8) * half;
        let k = bin_f.max(1.0);
        let omega = 2.0 * std::f32::consts::PI * k / n as f32;
        let coeff = 2.0 * omega.cos();

        let mut q1 = 0.0f32;
        let mut q2 = 0.0f32;
        for (i, &x) in slice.iter().enumerate() {
            // Hann window to avoid spectral leakage
            let w = 0.5 * (1.0 - (2.0 * std::f32::consts::PI * i as f32 / (n as f32)).cos());
            let sample = x.clamp(-1.0, 1.0) * w;
            let q0 = coeff * q1 - q2 + sample;
            q2 = q1;
            q1 = q0;
        }
        let power = (q1 * q1 + q2 * q2 - q1 * q2 * coeff).max(0.0).sqrt() / (n as f32 * 0.28);
        let shaped = power.powf(0.68).clamp(0.0, 1.0);
        *slot = shaped;
    }

    bars
}

pub fn smooth_bars(prev: &[f32], next: &[f32], attack: f32, decay: f32) -> Vec<f32> {
    let len = next.len();
    let atk = attack.clamp(0.05, 1.0);
    let dec = decay.clamp(0.02, 1.0);
    let mut out = Vec::with_capacity(len);
    for i in 0..len {
        let center = next[i].clamp(0.0, 1.0);
        let left = if i > 0 { next[i - 1].clamp(0.0, 1.0) } else { center };
        let right = if i + 1 < len { next[i + 1].clamp(0.0, 1.0) } else { center };
        let target = (center * 0.72 + left * 0.14 + right * 0.14).clamp(0.0, 1.0);
        let current = prev.get(i).copied().unwrap_or(0.0).clamp(0.0, 1.0);
        let blended = if target >= current {
            current + (target - current) * atk
        } else {
            current + (target - current) * dec
        };
        out.push(blended.clamp(0.0, 1.0));
    }
    out
}

pub fn compute_energy(bars: &[f32]) -> f32 {
    if bars.is_empty() {
        return 0.0;
    }
    let bass_count = (bars.len() / 3).max(1);
    let bass_avg: f32 = bars[..bass_count].iter().copied().sum::<f32>() / bass_count as f32;
    let total_avg: f32 = bars.iter().copied().sum::<f32>() / bars.len() as f32;
    (bass_avg * 0.65 + total_avg * 0.35).clamp(0.0, 1.0)
}

/// Equal-power crossfade gains `(outgoing_gain, incoming_gain)` for normalized progress `[0.0, 1.0]`.
pub fn compute_crossfade_gains(progress: f32) -> (f32, f32) {
    let t = progress.clamp(0.0, 1.0);
    let angle = t * std::f32::consts::FRAC_PI_2;
    (angle.cos().clamp(0.0, 1.0), angle.sin().clamp(0.0, 1.0))
}

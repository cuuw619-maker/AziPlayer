#version 460 core

#include <flutter/runtime_effect.glsl>

precision highp float;

uniform vec2 uSize;
uniform float uTime;
uniform float uEnergy;
uniform float uPlaying;
uniform float uGlowIntensity;
uniform float uVignette;
uniform vec3 uColor0;
uniform vec3 uColor1;
uniform vec3 uColor2;
uniform float uDarkMode;

out vec4 fragColor;

float hash21(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}

void main() {
  vec2 safeSize = max(uSize, vec2(1.0));
  vec2 uv = FlutterFragCoord().xy / safeSize;
  float aspect = safeSize.x / safeSize.y;
  vec2 p = (uv - 0.5) * vec2(aspect, 1.0);

  float t = uTime * mix(0.28, 0.85, clamp(uPlaying, 0.0, 1.0));
  float energy = clamp(uEnergy, 0.0, 1.0);
  float pulse = 1.0 + energy * 0.16;

  // Three drifting soft studio light clouds derived from album artwork
  vec2 c0 = vec2(sin(t * 0.43) * 0.34, cos(t * 0.31) * 0.24 - 0.14);
  vec2 c1 = vec2(cos(t * 0.37) * 0.42, sin(t * 0.29) * 0.30 + 0.18);
  vec2 c2 = vec2(sin(t * 0.23 + 2.1) * 0.28, cos(t * 0.41 + 1.4) * 0.26 - 0.02);

  float d0 = length(p - c0);
  float d1 = length(p - c1);
  float d2 = length(p - c2);

  float w0 = exp(-d0 * d0 * (2.6 / pulse));
  float w1 = exp(-d1 * d1 * (3.1 / pulse));
  float w2 = exp(-d2 * d2 * (3.4 / pulse));

  vec3 baseDark = vec3(0.039, 0.039, 0.051);   // #0A0A0D deep graphite
  vec3 baseLight = vec3(0.957, 0.953, 0.937);  // #F4F3EF matte alabaster
  vec3 base = mix(baseLight, baseDark, clamp(uDarkMode, 0.0, 1.0));

  float glowStrength = clamp(uGlowIntensity, 0.0, 1.6) * (0.42 + energy * 0.32);
  vec3 glow = (uColor0 * w0 + uColor1 * w1 + uColor2 * w2) * glowStrength;

  // Dark studio blends additively for rich depth; light studio tints softly
  vec3 darkOut = base + glow * 0.72;
  vec3 lightOut = mix(base, (uColor0 * w0 + uColor1 * w1 + uColor2 * w2) / max(w0 + w1 + w2, 0.001), clamp((w0 + w1 + w2) * 0.18 * glowStrength, 0.0, 0.34));
  vec3 color = mix(lightOut, darkOut, clamp(uDarkMode, 0.0, 1.0));

  // Subtle top-to-bottom studio vignette
  float dist = length((uv - vec2(0.5, 0.44)) * vec2(1.05, 1.15));
  float vig = smoothstep(0.28, 1.15, dist) * clamp(uVignette, 0.0, 1.0);
  color = mix(color, mix(vec3(0.90, 0.89, 0.87), vec3(0.025, 0.025, 0.035), clamp(uDarkMode, 0.0, 1.0)), vig * 0.78);

  // Imperceptible dithering to eliminate banding on OLED gradients
  float grain = (hash21(FlutterFragCoord().xy) - 0.5) * 0.008;
  color = clamp(color + grain, 0.0, 1.0);

  fragColor = vec4(color, 1.0);
}

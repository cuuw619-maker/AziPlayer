#version 460 core

#include <flutter/runtime_effect.glsl>

precision highp float;

uniform vec2 uSize;
uniform float uTopFade;
uniform float uBottomFade;

out vec4 fragColor;

void main() {
  vec2 safeSize = max(uSize, vec2(1.0));
  vec2 uv = FlutterFragCoord().xy / safeSize;

  float topBand = max(uTopFade, 0.001);
  float bottomBand = max(uBottomFade, 0.001);

  float topAlpha = smoothstep(0.0, topBand, uv.y);
  float bottomAlpha = smoothstep(1.0, 1.0 - bottomBand, uv.y);
  float mask = clamp(topAlpha * bottomAlpha, 0.0, 1.0);

  fragColor = vec4(1.0, 1.0, 1.0, mask);
}

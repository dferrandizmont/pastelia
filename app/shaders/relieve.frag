#include <flutter/runtime_effect.glsl>
#include "a1_color.glsl"

uniform vec2 uSize;
uniform float uSoftness;
uniform float uGrain;
uniform vec3 uValley;
uniform vec3 uPeak;
uniform vec4 uHill[4]; // Center, Gaussian falloff and signed height.
uniform vec3 uPhase;
uniform vec3 uRange;   // Minimum, inverse range and contour count.

out vec4 fragColor;

vec3 hill(vec2 p, vec4 g) {
  vec2 delta = p - g.xy;
  float h = g.w * exp(-dot(delta, delta) * g.z);
  return vec3(h, -2.0 * g.z * h * delta);
}

vec3 heightAndGradient(vec2 p) {
  vec3 a = vec3(3.9 * p.y, 3.5 * p.x, 4.5 * p.y) + uPhase;
  vec3 w = sin(a);
  p += vec2(0.09 * w.x, 0.10 * w.y + 0.045 * w.z);
  vec3 h = hill(p, uHill[0]) + hill(p, uHill[1]) +
      hill(p, uHill[2]) + hill(p, uHill[3]);
  vec3 d = cos(a) * vec3(0.09 * 3.9, 0.10 * 3.5, 0.045 * 4.5);
  vec2 gradient = vec2(h.y + d.y * h.z, dot(h.yz, vec2(d.x, 1.0 + d.z)));
  return vec3(h.x - uRange.x, gradient) * uRange.y;
}

void main() {
  vec2 pixel = FlutterFragCoord();
  vec3 field = heightAndGradient(pixel / uSize.x);
  float height = clamp(field.x, 0.0, 1.0);
  vec3 col = mix(uValley, uPeak, height);
  col.x += 0.024 * (height - 0.5);

  // The analytical slope keeps the fine ink consistent along each contour.
  float t = field.x * uRange.z;
  float slope = length(field.yz) * uRange.z;
  float distance = abs(fract(t + 0.5) - 0.5) * uSize.x / max(slope, 1e-4);
  float width = 0.00145 * uSize.x;
  float line = 1.0 - smoothstep(max(0.0, width - 0.5), width + 0.5, distance);
  col.x -= mix(0.085, 0.059, uSoftness) * line * smoothstep(0.0, 2.0, slope);
  fragColor = paperColor(col, pixel, uGrain, vec2(0.55));
}

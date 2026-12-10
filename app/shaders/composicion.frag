#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uSoftness;
uniform float uGrain;
uniform float uPhase;
uniform float uCount;
uniform vec3 uSplit;
uniform float uLayoutAspect;
uniform vec3 uField1;
uniform vec3 uField2;
uniform vec4 uPosition[7]; // center, radius, rotation
uniform vec2 uShape[7];    // type, width or thickness
uniform vec3 uInk[7];
uniform vec3 uArcInk;

#include "a3_color.glsl"
out vec4 fragColor;

float arc(vec2 q, float r, float thickness, float join) {
  float band = abs(length(q) - (r - thickness)) - thickness;
  return max(band, -q.y - join);
}

float shape(float kind, vec2 q, float r, float parameter, float aa) {
  if (kind < 1.5) return length(q) - r;
  if (kind < 2.5) return max(length(q) - r, -q.y);
  if (kind < 3.5) {
    return (abs(q.x) + abs(q.y) * parameter - r * parameter) /
        sqrt(1.0 + parameter * parameter);
  }
  if (kind < 4.5) return max(length(q) - r, max(-q.x, -q.y));
  if (kind < 6.5) {
    float thickness = 0.5 * parameter * r;
    float step = 2.0 * (r - thickness);
    float shift = kind < 5.5 ? 0.5 * step : step;
    vec2 a = q + vec2(shift, 0.0);
    vec2 b = vec2(a.x - step, -q.y);
    // Overlap the two half-planes through the shared chord for antialiasing.
    float d = min(arc(a, r, thickness, aa), arc(b, r, thickness, aa));
    if (kind > 5.5) d = min(d, arc(q - vec2(step, 0.0), r, thickness, aa));
    return d;
  }
  return max(max(-q.x, -q.y), (q.x + q.y - r) * 0.70710678);
}

vec3 paint(vec3 col, vec2 pos, float aa, vec4 figure, vec2 kind, vec3 ink) {
  vec2 q = pos - figure.xy;
  float c = cos(figure.w);
  float s = sin(figure.w);
  q = vec2(c * q.x + s * q.y, -s * q.x + c * q.y);
  float d = shape(kind.x, q, figure.z, kind.y, aa);
  float coverage = 1.0 - smoothstep(-aa, aa, d);
  if (kind.x > 4.5 && kind.x < 6.5) {
    ink = mixLab(uArcInk, ink, smoothstep(-aa, aa, q.y));
  }
  ink.x += mix(0.003, 0.011, uSoftness) * clamp(-q.y / figure.z, -1.0, 1.0);
  return mixLab(col, ink, coverage);
}

#define PAINT(i) if (uCount > float(i)) col = paint(col, pos, aa, uPosition[i], uShape[i], uInk[i])

void main() {
  vec2 pixel = FlutterFragCoord();
  vec2 uv = pixel / uSize;
  bool landscape = uSize.x > uSize.y;
  vec2 pos = landscape ? vec2(uv.y, 1.0 - uv.x) : uv;
  pos.y *= uLayoutAspect;
  vec2 pixelSize = landscape ? uSize.yx : uSize;
  float aa = (0.82 + 1.18 * uSoftness) / min(pixelSize.x, pixelSize.y / uLayoutAspect);
  vec2 center = vec2(0.5, 0.5 * uLayoutAspect);
  float d = dot(pos - center, uSplit.xy) - uSplit.z;
  vec3 col = mixLab(uField1, uField2, smoothstep(-aa, aa, d));
  col.x += mix(0.003, 0.010, uSoftness) * sin(dot(pos, vec2(1.3, 2.1)) + uPhase);
  PAINT(0);
  PAINT(1);
  PAINT(2);
  PAINT(3);
  PAINT(4);
  PAINT(5);
  PAINT(6);
  fragColor = paperColor(col, pixel, uGrain);
}

#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uSoftness;
uniform float uGrain;
uniform float uRampSpan;
uniform vec3 uColor[9];
uniform vec4 uPhase[2];
uniform vec4 uFold; // direction, frequency, warp strength
uniform sampler2D uNoise;

out vec4 fragColor;

#include "pastel.glsl"

vec2 warp(vec2 p, out vec2 gradX, out vec2 gradY) {
  const vec2 x1 = vec2(0.0, 2.1);
  const vec2 x2 = vec2(1.7, 4.3);
  const vec2 y1 = vec2(1.9, 0.0);
  const vec2 y2 = vec2(3.7, -2.3);
  vec4 a = vec4(dot(p, x1), dot(p, x2), dot(p, y1), dot(p, y2)) + uPhase[0];
  vec4 s = sin(a);
  vec4 c = cos(a);
  float w = uFold.w;
  vec2 q = p + w * (s.xz + 0.5 * s.yw);
  vec2 dx = vec2(1.0, 0.0) + w * (c.x * x1 + 0.5 * c.y * x2);
  vec2 dy = vec2(0.0, 1.0) + w * (c.z * y1 + 0.5 * c.w * y2);
  vec2 b = vec2(dot(q, vec2(0.8, 3.1)), dot(q, vec2(2.7, -1.1))) + uPhase[1].xy;
  // Chain rule through the second warp for one height evaluation per pixel.
  vec2 gain = 0.6 * w * cos(b);
  gradX = dx + gain.x * (0.8 * dx + 3.1 * dy);
  gradY = dy + gain.y * (2.7 * dx - 1.1 * dy);
  return q + 0.6 * w * sin(b);
}

vec3 mixSilk(vec3 a, vec3 b, float t) {
  float ca = length(a.yz);
  float cb = length(b.yz);
  if (min(ca, cb) < 0.001) return mix(a, b, t);
  // Follow the shorter hue arc while interpolating OKLab lightness and chroma.
  float cross = a.y * b.z - a.z * b.y;
  float alignment = dot(a.yz, b.yz);
  // Always take the positive half-turn when the hues are opposite.
  float arc = alignment < 0.0 && abs(cross) < 1e-5 * ca * cb
              ? 3.141592653589793
              : atan(cross, alignment);
  float angle = t * arc;
  float c = cos(angle);
  float s = sin(angle);
  vec2 hue = vec2(c * a.y - s * a.z, s * a.y + c * a.z) / ca;
  return vec3(mix(a.x, b.x, t), hue * mix(ca, cb, t));
}

vec3 ramp(float x) {
  float t = smoothstep(0.0, 1.0, fract(x));
  if (x < 1.0) return mixSilk(uColor[0], uColor[1], t);
  if (x < 2.0) return mixSilk(uColor[1], uColor[2], t);
  if (x < 3.0) return mixSilk(uColor[2], uColor[3], t);
  if (x < 4.0) return mixSilk(uColor[3], uColor[4], t);
  if (x < 5.0) return mixSilk(uColor[4], uColor[5], t);
  if (x < 6.0) return mixSilk(uColor[5], uColor[6], t);
  if (x < 7.0) return mixSilk(uColor[6], uColor[7], t);
  if (x < 8.0) return mixSilk(uColor[7], uColor[8], t);
  return uColor[8];
}

void main() {
  vec2 px = FlutterFragCoord();
  vec2 p = (px - 0.5 * uSize) / uSize.x;
  vec2 dx;
  vec2 dy;
  vec2 q = warp(p * 1.15, dx, dy);
  float phase = dot(q, uFold.xy) * uFold.z;
  vec2 gradient = uFold.z * (dx * uFold.x + dy * uFold.y);
  float overtone = 2.0 * phase + 1.7 * q.y + uPhase[1].z;
  gradient = 1.15 * (cos(phase) * gradient +
                     0.31 * cos(overtone) * (2.0 * gradient + 1.7 * dy));
  float calm = mix(0.65, 1.0, smoothstep(0.0, 0.63, px.y / uSize.y));
  gradient *= calm * mix(0.071, 0.038, uSoftness);
  vec3 n = normalize(vec3(-gradient, 1.0));
  const vec3 light = normalize(vec3(-0.49, -0.62, 0.80));
  const vec3 halfVector = normalize(light + vec3(0.0, 0.0, 1.0));
  float diffuse = dot(n, light);
  float satin = pow(max(dot(n, halfVector), 0.0), mix(41.0, 19.0, uSoftness));

  vec2 tintDir = vec2(-uFold.y, uFold.x) * 1.22 + uFold.xy * 0.56;
  float tint = 0.5 + 0.47 * sin(dot(q, tintDir) + uPhase[1].w);
  vec3 lab = ramp(tint * uRampSpan);
  float shade = 0.145 * (diffuse - 0.76);
  // Yellow and green need brighter shadows to retain their pastel color.
  float chroma = length(lab.yz);
  vec2 hue = lab.yz / max(chroma, 1e-4);
  float warmGreen = smoothstep(0.20, 0.60, dot(hue, vec2(-0.49, 0.87)))
                  * smoothstep(0.025, 0.054, chroma);
  shade += max(-shade, 0.0) * 0.82 * warmGreen;
  lab.x = min(mix(0.981, 0.968, smoothstep(0.02, 0.065, chroma)), lab.x + shade + 0.095 * satin);
  float angle = clamp(0.15 * (gradient.x - gradient.y) / calm, -0.15, 0.15);
  float c = cos(angle);
  float s = sin(angle);
  lab.yz = vec2(c * lab.y - s * lab.z, s * lab.y + c * lab.z);
  lab.yz *= min(1.0, 0.087 / max(length(lab.yz), 1e-4));
  float noise = tileNoise(px) - 0.5;
  lab.x += noise * (0.016 * uGrain);
  fragColor = finishPastel(lab, noise / 255.0);
}

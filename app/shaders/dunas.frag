#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uCount;
uniform float uSoftness;
uniform float uGrain;
uniform vec4 uMass[6];   // center and radii, in screen widths
uniform vec4 uWarp[6];   // rotation (cos, sin), amplitude, phase
uniform vec4 uRidge[6];  // normal, offset, wave amplitude
uniform vec2 uWave[6];   // frequency, phase
uniform vec3 uLight[6];
uniform vec3 uShadow[6];

#include "a3_color.glsl"
out vec4 fragColor;

vec3 fold(vec3 under, vec2 pos, float px, vec4 mass, vec4 warp,
          vec4 ridge, vec2 wave, vec3 light, vec3 shadow, bool base) {
  vec2 q = pos - mass.xy;
  float inside = 1.0;
  float edge = 0.0;
  if (!base) {
    vec2 local = vec2(warp.x * q.x + warp.y * q.y,
                      -warp.y * q.x + warp.x * q.y);
    vec2 phase = local.yx * vec2(3.2, 2.56) + vec2(warp.w, warp.w * 1.7 + 1.3);
    vec2 warped = local + warp.z * sin(phase);
    vec2 ellipse = warped / mass.zw;
    float radial = length(ellipse);
    // Analytic slope of the warped ellipse for stable antialiasing.
    vec2 gradient = ellipse / (mass.zw * max(radial, 1e-4));
    gradient += gradient.yx * warp.z * vec2(2.56, 3.2) * cos(phase.yx);
    edge = (radial - 1.0) / max(length(gradient), 0.25);
    float aa = (0.85 + 0.9 * uSoftness) * px;
    inside = 1.0 - smoothstep(-aa, aa, edge);
    if (inside <= 0.0) return under;
  }
  vec2 tangent = vec2(-ridge.y, ridge.x);
  float phase = wave.x * dot(q, tangent) + wave.y;
  float slope = ridge.w * wave.x * cos(phase);
  float d = (dot(q, ridge.xy) - ridge.z + ridge.w * sin(phase)) /
            sqrt(1.0 + slope * slope);
  float span = mass.z * mix(0.72, 1.30, uSoftness);
  float awayLight = clamp(-d / span, 0.0, 1.0);
  float awayShadow = clamp(d / span, 0.0, 1.0);
  light.x += mix(0.033, -0.014, awayLight);
  shadow.x += 0.035 * awayShadow - 0.006;
  shadow.x -= mix(0.022, 0.011, uSoftness) * exp(-max(d, 0.0) / 0.027);
  float crestWidth = (0.78 + 1.40 * uSoftness) * px;
  float shade = smoothstep(-crestWidth, crestWidth, d);
  vec3 top = mixLab(light, shadow, shade);
  if (!base) top.x += 0.014 * exp(min(edge, 0.0) / 0.009) * (1.0 - shade);
  return mixLab(under, top, inside);
}

// These calls use literal uniform indices on every runtime backend.
#define FOLD(i) if (uCount > float(i)) col = fold(col, pos, px, uMass[i], uWarp[i], uRidge[i], uWave[i], uLight[i], uShadow[i], false)

void main() {
  vec2 pixel = FlutterFragCoord();
  vec2 pos = pixel / uSize.x;
  float px = 1.0 / uSize.x;
  vec3 col = fold(uLight[0], pos, px, uMass[0], uWarp[0], uRidge[0],
                  uWave[0], uLight[0], uShadow[0], true);
  FOLD(1);
  FOLD(2);
  FOLD(3);
  FOLD(4);
  FOLD(5);
  fragColor = paperColor(col, pixel, uGrain);
}

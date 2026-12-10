#include <flutter/runtime_effect.glsl>
#include "a1_color.glsl"

uniform vec2 uSize;
uniform float uSoftness;
uniform float uGrain;
uniform float uCount;
uniform float uPhase;
uniform vec3 uColors[9];
uniform vec4 uCut[8];  // Normal, offset and amplitude.
uniform vec4 uWave[8]; // Frequency and phase of each wave.

out vec4 fragColor;

vec3 cutout(vec3 under, vec3 paper, vec4 cut, vec4 wave, vec2 p, float aa) {
  vec2 tangent = vec2(-cut.y, cut.x);
  float d = dot(p, cut.xy);
  float s = dot(p, tangent);
  float a = wave.x * s + wave.y + 1.3 * d;
  float b = wave.z * s + wave.w - 0.9 * d;
  float field = d - cut.z + cut.w * (sin(a) + 0.5 * sin(b));
  vec2 gradient = cut.xy + cut.w *
      (cos(a) * (wave.x * tangent + 1.3 * cut.xy) +
       0.5 * cos(b) * (wave.z * tangent - 0.9 * cut.xy));
  float dist = field / max(length(gradient), 0.01);
  float cover = 1.0 - smoothstep(-aa, aa, dist);

  vec2 normal = normalize(gradient);
  float light = dot(normal, vec2(0.53, 0.85));
  float broad = (1.0 - smoothstep(-0.027, mix(0.018, 0.041, uSoftness),
                                 dist - 0.019 * light));
  float contact = 1.0 - smoothstep(-0.006, 0.004, dist - 0.005 * light);
  float shadow = (0.55 * broad + 0.45 * contact) * (1.0 - cover);
  under.x -= mix(0.097, 0.068, uSoftness) * shadow;
  under.yz *= 1.0 + 0.2 * shadow;
  float rim = 1.0 - smoothstep(-aa, aa, dist + max(-light, 0.0) * 0.0045);
  float depth = clamp(-dist * 14.0, 0.0, 1.0);
  paper.x += mix(0.022, -0.012, depth) + 0.064 * max(cover - rim, 0.0);
  return mixLab(under, paper, cover);
}

void main() {
  vec2 pixel = FlutterFragCoord();
  vec2 p = (pixel - 0.5 * uSize) / uSize.x;
  float aa = 1.2 / uSize.x;
  vec3 col = uColors[0];
  col.x += 0.012 * sin(2.0 * p.y + 1.3 * p.x + uPhase);
  col = cutout(col, uColors[1], uCut[0], uWave[0], p, aa);
  col = cutout(col, uColors[2], uCut[1], uWave[1], p, aa);
  col = cutout(col, uColors[3], uCut[2], uWave[2], p, aa);
  col = cutout(col, uColors[4], uCut[3], uWave[3], p, aa);
  col = cutout(col, uColors[5], uCut[4], uWave[4], p, aa);
  if (uCount > 5.0) col = cutout(col, uColors[6], uCut[5], uWave[5], p, aa);
  if (uCount > 6.0) col = cutout(col, uColors[7], uCut[6], uWave[6], p, aa);
  if (uCount > 7.0) col = cutout(col, uColors[8], uCut[7], uWave[7], p, aa);
  fragColor = paperColor(col, pixel, uGrain, vec2(0.35, 0.16));
}

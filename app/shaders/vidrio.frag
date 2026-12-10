#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uBlur;
uniform float uGrain;
uniform vec3 uBase[2];
uniform vec4 uSpot[11]; // center, radius, opacity
uniform vec3 uColor[11];
uniform vec4 uPane[3]; // center, half extents
uniform vec3 uFrame[3]; // cosine, sine, corner radius
uniform sampler2D uNoise;

out vec4 fragColor;

#include "pastel.glsl"

vec2 toPane(vec2 p, vec3 frame) {
  return vec2(dot(p, frame.xy), dot(p, vec2(-frame.y, frame.x)));
}

float roundedBox(vec2 q) {
  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0);
}

void frostPane(vec2 p, vec4 pane, vec3 frame, float aa,
               inout vec2 refraction, inout float frost, inout float lightness) {
  vec2 local = toPane(p - pane.xy, frame);
  vec2 q = abs(local) - pane.zw + frame.z;
  float d = roundedBox(q) - frame.z;
  vec2 shadowQ = abs(local - toPane(vec2(0.012, 0.028), frame)) - pane.zw + frame.z;
  float shadow = 1.0 - smoothstep(-0.02, 0.071, roundedBox(shadowQ) - frame.z);
  lightness -= 0.048 * shadow;
  if (d >= aa) return;

  float mask = 1.0 - smoothstep(-aa, aa, d);
  float edge = 1.0 - smoothstep(0.0, 0.086, -d);
  // The gradient of the rounded box changes from an axial normal to the
  // radial corner normal. Only the rim needs it.
  vec2 bend = vec2(0.0);
  float finish = 0.028;
  if (edge > 0.0) {
    vec2 n = max(q, 0.0);
    if (max(q.x, q.y) > 0.0) {
      n = normalize(n);
    } else {
      n = q.x > q.y ? vec2(1.0, 0.0) : vec2(0.0, 1.0);
    }
    n *= sign(local);
    n = vec2(frame.x * n.x - frame.y * n.y, frame.y * n.x + frame.x * n.y);
    bend = -0.039 * edge * edge * n;
    float facing = dot(n, vec2(-0.6, -0.8));
    float rim = 1.0 - smoothstep(0.0, max(0.0038, 1.8 * aa), abs(d + 0.001));
    finish += edge * (0.008 + 0.024 * max(facing, 0.0))
            + rim * (0.034 + 0.069 * max(facing, 0.0));
  }
  refraction = mix(refraction, bend, mask);
  frost = mix(frost, 1.0, mask);
  lightness = mix(lightness, finish, mask);
}

void addSpot(vec2 p, float blur, vec4 spot, vec3 color,
             inout vec3 lab, inout float chroma) {
  if (spot.w == 0.0) return;
  // Widen the analytic disc profile in glass. Squared radii avoid a root per
  // spot, and the same pass serves sharp and defocused pixels.
  float soft = spot.z > 0.3 ? 0.22 : blur;
  vec2 delta = p - spot.xy;
  float inner = max(spot.z - soft, 0.0);
  float outer = spot.z + soft;
  float alpha = (1.0 - smoothstep(inner * inner, outer * outer, dot(delta, delta))) * spot.w;
  lab = mix(lab, color, alpha);
  chroma = mix(chroma, length(color.yz), alpha);
}

void main() {
  vec2 px = FlutterFragCoord();
  vec2 p = px / uSize.x;
  float aa = 1.0 / uSize.x;
  vec2 offset = vec2(0.0);
  float frost = 0.0;
  float lightness = 0.0;
  frostPane(p, uPane[0], uFrame[0], aa, offset, frost, lightness);
  frostPane(p, uPane[1], uFrame[1], aa, offset, frost, lightness);
  frostPane(p, uPane[2], uFrame[2], aa, offset, frost, lightness);

  p += offset;
  float baseT = clamp(0.5 + dot(px / uSize - 0.5, vec2(0.38, 0.63)), 0.0, 1.0);
  vec3 lab = mix(uBase[0], uBase[1], baseT);
  float chroma = mix(length(uBase[0].yz), length(uBase[1].yz), baseT);
  float blur = mix(max(0.0035, aa), uBlur, frost);
  addSpot(p, blur, uSpot[0], uColor[0], lab, chroma);
  addSpot(p, blur, uSpot[1], uColor[1], lab, chroma);
  addSpot(p, blur, uSpot[2], uColor[2], lab, chroma);
  addSpot(p, blur, uSpot[3], uColor[3], lab, chroma);
  addSpot(p, blur, uSpot[4], uColor[4], lab, chroma);
  addSpot(p, blur, uSpot[5], uColor[5], lab, chroma);
  addSpot(p, blur, uSpot[6], uColor[6], lab, chroma);
  addSpot(p, blur, uSpot[7], uColor[7], lab, chroma);
  addSpot(p, blur, uSpot[8], uColor[8], lab, chroma);
  addSpot(p, blur, uSpot[9], uColor[9], lab, chroma);
  addSpot(p, blur, uSpot[10], uColor[10], lab, chroma);
  lab.yz = keepChroma(lab.yz, chroma, 0.50);
  // Keep the colored undertone of the glass where two strong hues cancel.
  lab.yz += uBase[0].yz * (0.25 * (1.0 - smoothstep(0.01, 0.035, length(lab.yz))));
  lab.yz *= (1.0 - 0.04 * frost) * min(1.0, 0.090 / max(length(lab.yz), 1e-4));
  lightness += max(-lightness, 0.0) * 0.28 * yellowShadowMask(lab);
  float fine = tileNoise(px) - 0.5;
  float coarse = tileNoise(px * 0.5 + 31.0) - 0.5;
  lab.x += lightness + uGrain * (fine * (0.010 + 0.055 * frost)
                                              + coarse * 0.026 * frost);
  fragColor = finishPastel(lab, fine / 255.0);
}

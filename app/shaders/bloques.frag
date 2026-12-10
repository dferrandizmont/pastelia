#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uSoftness;
uniform float uGrain;
uniform vec3 uColumn[7]; // left and right bounds, first row's start
uniform vec4 uBlock[35]; // OKLab and lower edge, five slots per column
uniform sampler2D uNoise;

out vec4 fragColor;

#include "pastel.glsl"

vec3 shadeBlock(float y, float aa, float start, vec4 row, vec4 previous) {
  float dy = y - start;
  float falloff = mix(0.084, 0.060, uSoftness);
  float t = smoothstep(start, row.w, y);
  vec3 lab = row.xyz;
  lab.x -= falloff * (1.0 - 0.34 * yellowShadowMask(lab)) * t
           + 0.012 * exp(-max(dy, 0.0) / 0.010);
  lab.x += mix(0.077, 0.052, uSoftness) * (1.0 - smoothstep(0.0, max(2.4 * aa, 0.006), dy));
  if (dy < aa) {
    // At the seam the preceding block is already at its lower shade.
    vec3 bottom = vec3(previous.x - falloff * (1.0 - 0.34 * yellowShadowMask(previous.xyz)),
                       previous.yz);
    lab = mixLab(bottom, lab, smoothstep(-aa, aa, dy), 0.45);
  }
  return lab;
}

vec3 rows(float y, float aa, float start,
          vec4 a, vec4 b, vec4 c, vec4 d, vec4 e) {
  if (y < c.w - aa) {
    if (y < a.w - aa) return shadeBlock(y, aa, start, a, a);
    if (y < b.w - aa) return shadeBlock(y, aa, a.w, b, a);
    return shadeBlock(y, aa, b.w, c, b);
  }
  if (y < d.w - aa) return shadeBlock(y, aa, c.w, d, c);
  return shadeBlock(y, aa, d.w, e, d);
}

void drawColumn(vec2 p, float aa, vec3 bounds, vec4 a, vec4 b, vec4 c,
                vec4 d, vec4 e, inout vec3 lab) {
  if (p.x < bounds.x - aa || p.x > bounds.y + aa) return;
  vec3 next = rows(p.y, aa, bounds.z, a, b, c, d, e);
  float dx = p.x - bounds.x;
  next.x -= 0.018 * exp(-max(dx, 0.0) / 0.009);
  float coverage = bounds.x == 0.0 ? 1.0 : smoothstep(-aa, aa, dx);
  lab = mixLab(lab, next, coverage, 0.45);
}

void main() {
  vec2 px = FlutterFragCoord();
  vec2 p = px / uSize.x;
  float aa = mix(0.65, 1.6, uSoftness) / uSize.x;
  vec3 lab = vec3(0.0);
  drawColumn(p, aa, uColumn[0], uBlock[0], uBlock[1], uBlock[2], uBlock[3], uBlock[4], lab);
  drawColumn(p, aa, uColumn[1], uBlock[5], uBlock[6], uBlock[7], uBlock[8], uBlock[9], lab);
  drawColumn(p, aa, uColumn[2], uBlock[10], uBlock[11], uBlock[12], uBlock[13], uBlock[14], lab);
  drawColumn(p, aa, uColumn[3], uBlock[15], uBlock[16], uBlock[17], uBlock[18], uBlock[19], lab);
  drawColumn(p, aa, uColumn[4], uBlock[20], uBlock[21], uBlock[22], uBlock[23], uBlock[24], lab);
  drawColumn(p, aa, uColumn[5], uBlock[25], uBlock[26], uBlock[27], uBlock[28], uBlock[29], lab);
  drawColumn(p, aa, uColumn[6], uBlock[30], uBlock[31], uBlock[32], uBlock[33], uBlock[34], lab);
  lab.yz *= min(1.0, 0.068 / max(1e-4, length(lab.yz)));
  float fine = tileNoise(px) - 0.5;
  float coarse = tileNoise(px * 0.5 + 7.0) - 0.5;
  lab.x += uGrain * (0.022 * fine + 0.010 * coarse);
  fragColor = finishPastel(lab, fine / 255.0);
}

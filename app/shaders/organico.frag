#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uMode;
uniform float uSoftness;
uniform float uGrain;
uniform float uPhase;
uniform float uCount;
uniform vec3 uBackground;
uniform vec4 uWarp[3];    // domain direction and waves for bands or pieces
uniform vec4 uPosition[16];
uniform vec2 uShape[16];
uniform vec4 uDetail[16];
uniform vec3 uInk[16];

#include "a3_color.glsl"
out vec4 fragColor;

float blobDistance(vec2 q, float radius, float aspect, vec4 detail) {
  q.x /= aspect;
  float angle = dot(q, q) > 1e-8 ? atan(q.y, q.x) : 0.0;
  float localRadius = radius * (1.0 + detail.x * sin(2.0 * angle + detail.w)
      + detail.y * sin(3.0 * angle + detail.w * 2.3 + 1.0)
      + detail.z * sin(5.0 * angle + detail.w * 3.7 + 2.0));
  return (length(q) - localRadius) * 0.82 * min(1.0, aspect);
}

float leafDistance(vec2 q, float halfLength, float width, float bend) {
  float slope = 2.0 * bend * q.x;
  q.y -= bend * q.x * q.x;
  float radius = (halfLength * halfLength + width * width) / (2.0 * width);
  float offset = radius - width;
  return (length(vec2(q.x, abs(q.y) + offset)) - radius) /
         sqrt(1.0 + slope * slope);
}

float stemDistance(vec2 q, float halfLength, float thickness, float bend) {
  float slope = 2.0 * bend * q.x;
  float dy = (q.y - bend * q.x * q.x) / sqrt(1.0 + slope * slope);
  float dx = max(abs(q.x) - halfLength, 0.0);
  return length(vec2(dx, dy)) - thickness;
}

vec3 cutout(vec3 col, vec2 pos, float aa, float edge, vec4 p, vec2 shape,
            vec4 detail, vec3 ink) {
  vec2 q = pos - p.xy;
  if (dot(q, q) > (p.w * 1.46 + aa) * (p.w * 1.46 + aa)) return col;
  float c = cos(p.z);
  float s = sin(p.z);
  q = vec2(c * q.x + s * q.y, -s * q.x + c * q.y);
  float d;
  if (shape.x < 0.5) d = blobDistance(q, p.w, shape.y, detail);
  else if (shape.x < 1.5) d = leafDistance(q, p.w, shape.y, detail.x);
  else if (shape.x < 2.5) d = stemDistance(q, p.w, shape.y, detail.x);
  else if (shape.x < 3.5) d = length(q) - p.w;
  else {
    float thickness = 0.5 * shape.y * p.w;
    d = max(abs(length(q) - p.w + thickness) - thickness, -q.y);
  }
  ink.x += 0.012 * clamp(-q.y / p.w, -1.0, 1.0);
  return mixLab(col, ink, 1.0 - smoothstep(-aa, aa, d + edge));
}

float bandField(vec2 p) {
  vec4 dir = uWarp[0];
  vec4 w1 = uWarp[1];
  vec4 w2 = uWarp[2];
  p += w1.x * sin(w1.y * vec2(p.y, 0.85 * p.x) + w1.zw);
  p += w2.x * sin(w2.y * vec2(p.y, 1.15 * p.x) + w2.zw);
  return dot(p, dir.xy) * dir.z + dir.w;
}

vec3 bandTone(float index) {
  float k = 4.0 - abs(mod(index, 8.0) - 4.0);
  if (k < 0.5) return uInk[0];
  if (k < 1.5) return uInk[1];
  if (k < 2.5) return uInk[2];
  if (k < 3.5) return uInk[3];
  return uInk[4];
}

vec3 bands(vec2 p, float px, float aa) {
  float f = bandField(p);
  float fx = bandField(p + vec2(px, 0.0));
  float fy = bandField(p + vec2(0.0, px));
  float slope = max(length(vec2(fx - f, fy - f)), 1e-4) / px;
  float index = floor(f);
  float offset = f - index;
  float distance = min(offset, 1.0 - offset) / slope;
  return mixLab(bandTone(index + (offset < 0.5 ? -1.0 : 1.0)),
                bandTone(index), smoothstep(-aa, aa, distance));
}

struct Closest {
  float d1;
  float d2;
  vec2 gradient1;
  vec2 gradient2;
  vec3 first;
  vec3 second;
};

Closest site(Closest best, vec2 p, vec3 point, vec3 ink) {
  vec2 delta = p - point.xy;
  float radius = max(length(delta), 1e-4);
  float d = radius - point.z;
  if (d < best.d1) {
    return Closest(d, best.d1, delta / radius, best.gradient1, ink, best.first);
  }
  if (d < best.d2) {
    return Closest(best.d1, d, best.gradient1, delta / radius, best.first, ink);
  }
  return best;
}

#define SITE(i) if (uCount > float(i)) best = site(best, warped, uPosition[i].xyz, uInk[i])

vec3 pieces(vec2 pos, float aa) {
  vec4 w = uWarp[0];
  vec4 phase = uWarp[1];
  vec2 warped = pos + w.x * sin(w.y * vec2(pos.y, 0.9 * pos.x) + phase.xy)
                   + w.z * sin(w.w * vec2(pos.y, 1.1 * pos.x) + phase.zw);
  Closest best = Closest(1e3, 1e3, vec2(1.0, 0.0), vec2(-1.0, 0.0),
                         uBackground, uBackground);
  SITE(0);
  SITE(1);
  SITE(2);
  SITE(3);
  SITE(4);
  SITE(5);
  SITE(6);
  SITE(7);
  SITE(8);
  SITE(9);
  SITE(10);
  SITE(11);
  float d = (best.d2 - best.d1) / max(length(best.gradient1 - best.gradient2), 0.3);
  return mixLab(best.second, best.first, smoothstep(-aa, aa, d));
}

#define CUT(i) if (uCount > float(i)) col = cutout(col, pos, aa, edge, uPosition[i], uShape[i], uDetail[i], uInk[i])

void main() {
  vec2 pixel = FlutterFragCoord();
  vec2 pos = pixel / uSize.x;
  float aa = (0.78 + 1.26 * uSoftness) / uSize.x;
  vec3 col;
  if (uMode > 1.5) {
    col = bands(pos, 1.0 / uSize.x, aa);
  } else if (uMode > 0.5) {
    col = pieces(pos, aa);
  } else {
    col = uBackground;
    col.x += 0.010 * sin(dot(pos, vec2(1.1, 1.7)) + uPhase);
    float edge = 0.0014 * uGrain * paperNoise(pixel * 0.25 + vec2(82.0, 13.0));
    CUT(0);
    CUT(1);
    CUT(2);
    CUT(3);
    CUT(4);
    CUT(5);
    CUT(6);
    CUT(7);
    CUT(8);
    CUT(9);
    CUT(10);
    CUT(11);
    CUT(12);
    CUT(13);
    CUT(14);
    CUT(15);
  }
  fragColor = paperColor(col, pixel, uGrain);
}

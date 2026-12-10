#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uSoftness;
uniform float uGrain;
uniform vec3 uPaper;
uniform vec3 uInk[3];
uniform vec4 uScreen[3]; // cosine, sine, cells per short side, density
uniform vec2 uRegister[3];
uniform vec4 uShape[12]; // two contours per plate: center and axes, then orientation and bend
uniform sampler2D uNoise;

out vec4 fragColor;

#include "pastel.glsl"

float contour(vec2 p, vec4 bounds, vec4 shape, float wobble) {
  if (bounds.z <= 0.0) return 0.0;
  vec2 d = p - bounds.xy;
  vec2 q = vec2(dot(d, shape.xy), dot(d, vec2(-shape.y, shape.x))) / bounds.zw;
  float fade = 0.09;
  if (shape.z > 1.5) {
    float x = clamp(q.x, -1.0, 1.0);
    q.y -= shape.w * (x * x - 0.35);
    q.x = max(abs(q.x) - 0.45, 0.0) / 0.55;
    fade = 0.28;
  } else if (shape.z > 0.5) {
    float y = clamp(q.y, -1.0, 1.0);
    q.x -= shape.w * (y * y - 0.35);
    q.y += shape.w * 0.32 * clamp(q.x, -1.0, 1.0);
    fade = 0.49;
  }
  float feather = fade * mix(0.76, 1.32, uSoftness);
  return 1.0 - smoothstep(0.74 - feather, 1.06 + feather * 0.44, length(q) + wobble);
}

float printInk(vec2 px, vec2 p, vec4 screen, vec2 shift, vec4 a, vec4 b,
               vec4 c, vec4 d, float shortSide, float phase) {
  vec2 q = p - shift;
  vec2 r = vec2(dot(q, screen.xy), dot(q, vec2(-screen.y, screen.x))) * screen.z;
  vec2 cell = (floor(r) + 0.5) / screen.z;
  vec2 center = vec2(dot(cell, vec2(screen.x, -screen.y)), dot(cell, screen.yx));
  float wobble = (tileNoise(px * 0.25 + phase) - 0.5) * mix(0.024, 0.077, uGrain);
  float mask = max(contour(center, a, b, wobble), contour(center, c, d, wobble));
  float density = tileNoise(px + phase);
  float tone = mask * screen.w * (0.97 + 0.06 * tileNoise(px * 0.12 + phase));
  float radius = 0.70 * sqrt(tone);
  float edge = min(0.4, 0.60 * screen.z / shortSide);
  float dots = 1.0 - smoothstep(radius - edge, radius + edge, length(fract(r) - 0.5));
  dots *= smoothstep(0.0, 0.11, tone);
  float ink = mix(dots, tone, smoothstep(0.24, 0.7, screen.z / shortSide));
  float flecks = mix(1.0, step(0.041, density), 0.72 * uGrain);
  return ink * (0.97 - 0.22 * uGrain * density) * flecks;
}

void main() {
  vec2 px = FlutterFragCoord();
  float shortSide = min(uSize.x, uSize.y);
  vec2 p = (uSize.x > uSize.y ? px.yx : px) / shortSide;
  float a = printInk(px, p, uScreen[0], uRegister[0], uShape[0], uShape[1], uShape[2], uShape[3], shortSide, 41.0);
  float b = printInk(px, p, uScreen[1], uRegister[1], uShape[4], uShape[5], uShape[6], uShape[7], shortSide, 113.0);
  float c = printInk(px, p, uScreen[2], uRegister[2], uShape[8], uShape[9], uShape[10], uShape[11], shortSide, 177.0);

  float total = max(a + b + c, 0.001);
  float printed = 1.0 - (1.0 - a) * (1.0 - b) * (1.0 - c);
  vec3 ink = (a * uInk[0] + b * uInk[1] + c * uInk[2]) / total;
  float chroma = (a * length(uInk[0].yz) + b * length(uInk[1].yz) +
                  c * length(uInk[2].yz)) / total;
  ink.yz = keepChroma(ink.yz, chroma, 0.35);
  ink.yz *= min(1.0, 0.090 / max(1e-4, length(ink.yz)));
  vec3 lab = mix(uPaper, ink, printed);
  float overlap = min(a * b + a * c + b * c, 1.0);
  lab.x -= 0.036 * overlap * (1.0 - 0.6 * yellowShadowMask(lab));
  float fiber = tileNoise(px * vec2(1.0, 0.45) + 3.0) - 0.5;
  float fleck = tileNoise(px * 0.35 + 11.0) - 0.5;
  lab.x += uGrain * (0.028 * fiber + 0.018 * fleck);
  fragColor = finishPastel(lab, (tileNoise(px) - 0.5) / 255.0);
}

#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uCount;
uniform float uSoftness;
uniform float uGrain;
uniform vec3 uLight;
uniform vec3 uGround;
uniform vec4 uShape[7];  // normalized center and radii in short-side units
uniform vec4 uForm[7];   // cos, sin, taper and bend
uniform vec4 uPaint[7];  // OKLab pigment and relief
uniform sampler2D uNoise;

#include "pastel.glsl"

out vec4 fragColor;

// Value and local gradient of the warped ellipse, with slightly fuller sides.
vec3 profile(vec2 q, vec2 warp, float corner) {
  vec2 p = vec2(q.x * (1.0 + warp.x * q.y),
                q.y + warp.y * (q.x * q.x - 0.35));
  vec2 sq = p * p;
  vec2 scale = 1.0 / (1.0 + 0.5 * sq);
  vec2 rounded = sq * scale;
  vec2 g = 2.0 * p * (1.0 - corner * rounded.yx * scale * scale);
  return vec3(sq.x + sq.y - corner * rounded.x * rounded.y,
              g.x * (1.0 + warp.x * q.y) + g.y * 2.0 * warp.y * q.x,
              g.y + g.x * warp.x * q.x);
}

float edgeDistance(vec3 surface, vec2 invRadius) {
  return (surface.x - 1.0) /
      max(length(surface.yz * invRadius), min(invRadius.x, invRadius.y));
}

vec3 pebble(vec3 under, vec2 pos, vec2 frame, float px,
            vec4 shape, vec4 form, vec4 paint) {
  vec2 delta = pos - shape.xy * frame;
  vec2 radius = shape.zw;
  vec2 local = vec2(dot(delta, form.xy), dot(delta, vec2(-form.y, form.x)));
  float blur = mix(0.026, 0.060, uSoftness);
  vec2 shadowOffset = -uLight.xy * mix(0.027, 0.049, uSoftness);
  if (any(greaterThan(abs(local), radius * 1.27 + blur + length(shadowOffset) + px))) {
    return under;
  }

  vec2 invRadius = 1.0 / radius;
  float corner = mix(0.53, 0.25, uSoftness);
  vec3 surface = profile(local * invRadius, form.zw, corner);
  float edge = edgeDistance(surface, invRadius);
  float aa = 0.77 * px;
  float coverage = 1.0 - smoothstep(-aa, aa, edge);
  if (coverage < 1.0) {
    vec2 shift = vec2(dot(shadowOffset, form.xy),
                      dot(shadowOffset, vec2(-form.y, form.x)));
    vec3 displaced = profile((local - shift) * invRadius, form.zw, corner);
    float falloff = 1.0 - smoothstep(-0.006, blur, edgeDistance(displaced, invRadius));
    float contact = 1.0 - smoothstep(0.0, mix(0.017, 0.032, uSoftness), edge);
    under.x -= (0.054 * falloff + 0.045 * contact) * (0.62 + 0.38 * under.x);
  }
  if (coverage <= 0.0) return under;

  vec2 slope = 0.42 * paint.w * surface.yz * min(radius.x, radius.y) * invRadius;
  vec2 worldSlope = vec2(form.x * slope.x - form.y * slope.y,
                         form.y * slope.x + form.x * slope.y);
  float dome = sqrt(max(1.0 - 0.77 * surface.x, 0.20));
  vec3 normal = normalize(vec3(worldSlope, dome));
  float diffuse = dot(normal, uLight);
  float reflection = smoothstep(0.78, 1.0, diffuse);
  vec3 color = paint.xyz;
  float yellow = yellowShadowMask(color);
  float shade = 0.145 * (diffuse - 0.68) * (1.0 - 0.27 * yellow);
  color.x = mix(0.075, 0.968, color.x) + shade + 0.008 * reflection;
  float vivid = smoothstep(0.075, 0.13, length(color.yz));
  color.yz *= 1.0 - 0.12 * vivid - 0.06 * (1.0 - diffuse);
  return mix(under, color, coverage);
}

// Literal uniform indices keep the runtime effect compatible with GLES.
#define PEBBLE(i) if (uCount > float(i)) col = pebble(col, pos, frame, px, uShape[i], uForm[i], uPaint[i])

void main() {
  vec2 pixel = FlutterFragCoord();
  float px = 1.0 / min(uSize.x, uSize.y);
  vec2 pos = pixel * px;
  vec2 frame = uSize * px;
  vec3 col = uGround;
  col.x += 0.043 * dot(pixel / uSize - 0.5, uLight.xy);
  PEBBLE(0);
  PEBBLE(1);
  PEBBLE(2);
  PEBBLE(3);
  PEBBLE(4);
  PEBBLE(5);
  PEBBLE(6);
  float fine = tileNoise(pixel) - 0.5;
  col.x += 0.014 * uGrain * fine;
  fragColor = finishPastel(col, fine / 255.0);
}

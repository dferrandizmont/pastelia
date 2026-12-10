#include <flutter/runtime_effect.glsl>

const int maxPoints = 9;
uniform vec2 uSize;
uniform float uCount;
uniform vec2 uPositions[maxPoints];
uniform vec3 uColors[maxPoints];
uniform vec2 uRadiusWeight[maxPoints];
uniform vec4 uWarp[3]; // x/y frequencies, x/y phases
uniform float uWarpStrength;
uniform float uGrain;
uniform float uChromaKeep;
uniform sampler2D uNoise;

out vec4 fragColor;

vec3 toLinearSrgb(vec3 lab) {
  float l = lab.x + 0.3963377774 * lab.y + 0.2158037573 * lab.z;
  float m = lab.x - 0.1055613458 * lab.y - 0.0638541728 * lab.z;
  float s = lab.x - 0.0894841775 * lab.y - 1.2914855480 * lab.z;
  l = l * l * l;
  m = m * m * m;
  s = s * s * s;
  return vec3(
     4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
    -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
    -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s
  );
}

bool inSrgbGamut(vec3 rgb) {
  return all(greaterThanEqual(rgb, vec3(0.0))) &&
         all(lessThanEqual(rgb, vec3(1.0)));
}

vec3 fitLinearSrgb(vec3 lab) {
  vec3 rgb = toLinearSrgb(lab);
  if (inSrgbGamut(rgb)) return rgb;

  // Scaling a and b preserves lightness and hue along the search ray.
  float low = 0.0;
  float high = 1.0;
  rgb = vec3(lab.x * lab.x * lab.x);
  for (int i = 0; i < 8; i++) {
    float mid = (low + high) * 0.5;
    vec3 candidate = toLinearSrgb(vec3(lab.x, lab.yz * mid));
    if (inSrgbGamut(candidate)) {
      low = mid;
      rgb = candidate;
    } else {
      high = mid;
    }
  }
  return rgb;
}

float encodeSrgb(float channel) {
  float c = clamp(channel, 0.0, 1.0);
  return c <= 0.0031308 ? 12.92 * c : 1.055 * pow(c, 1.0 / 2.4) - 0.055;
}

float siteDistanceSquared(vec2 p, vec2 position, vec2 aspect, float radius) {
  vec2 delta = (p - (position - 0.5) * aspect) / radius;
  return dot(delta, delta);
}

void main() {
  vec2 pixel = FlutterFragCoord();
  vec2 uv = pixel / uSize;
  // Both axes use the same physical unit, the geometric mean of the sides.
  vec2 aspect = uSize / sqrt(uSize.x * uSize.y);
  vec2 p = (uv - 0.5) * aspect;

  vec2 wave = vec2(0.0);
  float amplitude = 1.0;
  for (int i = 0; i < 3; i++) {
    wave += amplitude * sin(vec2(uv.y + 0.31 * uv.x, uv.x - 0.27 * uv.y)
                           * uWarp[i].xy + uWarp[i].zw);
    amplitude *= 0.43;
  }
  p += uWarpStrength * wave;

  // Shift exponents by the smallest distance so normalization stays stable.
  // Recompute the distances in the second pass for GLSL ES 1.00 compatibility.
  float nearest = 1e30;
  for (int i = 0; i < maxPoints; i++) {
    if (i >= int(uCount)) break;
    float distanceSquared = siteDistanceSquared(p, uPositions[i], aspect, uRadiusWeight[i].x);
    nearest = min(nearest, distanceSquared);
  }
  vec3 lab = vec3(0.0);
  float chroma = 0.0;
  float total = 0.0;
  for (int i = 0; i < maxPoints; i++) {
    if (i >= int(uCount)) break;
    float distanceSquared = siteDistanceSquared(p, uPositions[i], aspect, uRadiusWeight[i].x);
    float weight = exp(nearest - distanceSquared) * uRadiusWeight[i].y;
    lab += weight * uColors[i];
    chroma += weight * length(uColors[i].yz);
    total += weight;
  }
  lab /= total;
  float averageChroma = chroma / total;
  float mixedChroma = length(lab.yz);
  if (mixedChroma > 0.004) {
    // Pull the mixed chroma back toward the weighted average of the sites, in
    // proportion to how much chroma the mix kept. Where opposite hues cancel
    // (mixedChroma << averageChroma) the hue is unreliable, so keep ~0 and the
    // transition stays soft instead of leaving grey islands with hard edges.
    float keep = uChromaKeep *
        smoothstep(0.0, 0.6, mixedChroma / max(averageChroma, 1e-4)) *
        smoothstep(0.004, 0.008, mixedChroma); // starts at 0 at the cutoff
    lab.yz *= mix(mixedChroma, averageChroma, keep) / mixedChroma;
  }
  vec3 linearRgb = fitLinearSrgb(lab);

  // Flutter's image samplers clamp. Wrap explicitly and sample texel centers
  // at 1 texel per physical pixel, with nearest filtering set in Dart.
  vec2 noiseUv = (mod(floor(pixel), 256.0) + 0.5) / 256.0;
  float dither = (texture(uNoise, noiseUv).r - 0.5) * uGrain;
  vec3 rgb = vec3(encodeSrgb(linearRgb.r), encodeSrgb(linearRgb.g),
                  encodeSrgb(linearRgb.b));
  fragColor = vec4(clamp(rgb + dither, 0.0, 1.0), 1.0);
}

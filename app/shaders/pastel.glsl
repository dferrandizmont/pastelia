#ifndef PASTEL_GLSL
#define PASTEL_GLSL

// Same OKLab matrices, gamut fit and transfer as Malla.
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

vec2 keepChroma(vec2 ab, float average, float strength) {
  float mixed = length(ab);
  float keep = strength * smoothstep(0.0, 0.6, mixed / max(average, 1e-4))
                       * smoothstep(0.004, 0.008, mixed);
  return ab * (1.0 + keep * (average - mixed) / max(mixed, 1e-4));
}

vec3 mixLab(vec3 a, vec3 b, float t, float strength) {
  vec3 lab = mix(a, b, t);
  lab.yz = keepChroma(lab.yz, mix(length(a.yz), length(b.yz), t), strength);
  return lab;
}

// Light yellow and yellow-green hues turn olive when shaded as deeply as
// their neighbors. Reduce the shadows in proportion to this mask.
float yellowShadowMask(vec3 lab) {
  float chroma = length(lab.yz);
  return smoothstep(0.60, 0.86, lab.z / max(chroma, 1e-4)) *
         smoothstep(0.030, 0.057, chroma) * smoothstep(0.85, 0.91, lab.x);
}

float tileNoise(vec2 pixel) {
  vec2 uv = (mod(floor(pixel), 256.0) + 0.5) / 256.0;
  return texture(uNoise, uv).r;
}

vec4 finishPastel(vec3 lab, float dither) {
  lab.x = clamp(lab.x, 0.0, 1.0);
  vec3 linearRgb = fitLinearSrgb(lab);
  vec3 rgb = vec3(encodeSrgb(linearRgb.r), encodeSrgb(linearRgb.g), encodeSrgb(linearRgb.b));
  return vec4(clamp(rgb + dither, 0.0, 1.0), 1.0);
}

#endif

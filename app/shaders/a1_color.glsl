// Shared OKLab output and paper texture for the A1 styles.
uniform sampler2D uNoise;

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

vec3 mixLab(vec3 a, vec3 b, float t) {
  vec3 lab = mix(a, b, t);
  float mixedChroma = length(lab.yz);
  if (mixedChroma > 0.004) {
    float averageChroma = mix(length(a.yz), length(b.yz), t);
    float keep = 0.85 * smoothstep(0.0, 0.6, mixedChroma / max(averageChroma, 1e-4))
        * smoothstep(0.004, 0.008, mixedChroma);
    lab.yz *= mix(mixedChroma, averageChroma, keep) / mixedChroma;
  }
  return lab;
}

// Route wide hue gaps through a midpoint before the linear OKLab mix.
vec3 mixRamp(vec3 a, vec3 b, float t) {
  float ca = length(a.yz);
  float cb = length(b.yz);
  if (ca > 0.018 && cb > 0.018 && dot(a.yz, b.yz) < 0.25 * ca * cb) {
    vec2 middle = a.yz / ca + b.yz / cb;
    if (length(middle) < 0.02) middle = vec2(-a.z, a.y);
    vec3 bridge = vec3((a.x + b.x) * 0.5, (ca + cb) * 0.5 * normalize(middle));
    if (t < 0.5) return mixLab(a, bridge, 2.0 * t);
    return mixLab(bridge, b, 2.0 * t - 1.0);
  }
  return mixLab(a, b, t);
}

float noiseAt(vec2 pixel) {
  vec2 uv = (mod(floor(pixel), 256.0) + 0.5) / 256.0;
  return texture(uNoise, uv).r - 0.5;
}

vec4 paperColor(vec3 lab, vec2 pixel, float grain, vec2 fiberScale) {
  float fine = noiseAt(pixel);
  lab.x = clamp(lab.x + grain * (0.022 * fine +
                0.013 * noiseAt(pixel * fiberScale + 17.0)), 0.0, 1.0);
  vec3 linear = fitLinearSrgb(lab);
  vec3 rgb = vec3(encodeSrgb(linear.r), encodeSrgb(linear.g), encodeSrgb(linear.b));
  return vec4(clamp(rgb + fine / 255.0, 0.0, 1.0), 1.0);
}

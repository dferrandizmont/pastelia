#include <flutter/runtime_effect.glsl>

// Polished pastel terrazzo. Four aggregate grids, from large to small pieces,
// and two dust grids. Each aggregate grid reads only the 3 x 3 cells around
// the pixel: the nearest jittered site owns the pixel (a Voronoi cell) and its
// piece is that cell shrunk towards the site with a random factor per edge.
uniform vec2 uSize;
uniform float uSoftness;
uniform float uGrain;
uniform vec2 uNoiseOffset;
uniform vec3 uGround;
uniform vec3 uMean;       // weighted mean of the inks, for unresolved pieces
uniform vec4 uSheen;      // direction, offset, strength
uniform vec4 uDensity;    // direction, strength, center
uniform float uBigLimit;  // hash limit of the inks of the largest pieces
uniform vec4 uPigment[8]; // OKLab and cumulative weight
uniform vec4 uLayer[4];   // cell, presence, smallest and largest shrink
uniform vec4 uFrame[4];   // rotation cosine and sine, offset in cells
uniform vec4 uDust[2];    // cell, presence, speck radius range in cells
uniform vec4 uDustFrame[2];
uniform sampler2D uNoise;

out vec4 fragColor;

#include "pastel.glsl"

float hash(vec2 cell) {
  return tileNoise(cell + uNoiseOffset);
}

float valueNoise(vec2 x) {
  vec2 i = floor(x);
  vec2 f = x - i;
  f = f * f * (3.0 - 2.0 * f);
  float a = hash(i);
  float b = hash(i + vec2(1.0, 0.0));
  float c = hash(i + vec2(0.0, 1.0));
  float d = hash(i + vec2(1.0, 1.0));
  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

vec3 pickPigment(float h) {
  vec3 ink = uPigment[7].xyz;
  bool found = false;
  for (int i = 0; i < 8; i++) {
    if (!found && h < uPigment[i].w) {
      ink = uPigment[i].xyz;
      found = true;
    }
  }
  return ink;
}

vec2 rotate(vec2 p, vec4 frame) {
  return vec2(frame.x * p.x + frame.y * p.y, -frame.y * p.x + frame.x * p.y);
}

vec2 unrotate(vec2 r, vec4 frame) {
  return vec2(frame.x * r.x - frame.y * r.y, frame.y * r.x + frame.x * r.y);
}

// Cementitious matrix: a soft cloud, a fine mottle and a hint of the inks.
vec3 matrixColor(vec2 p, float px) {
  vec3 lab = uGround;
  float cloud = valueNoise(p / 0.34 + vec2(17.0, 3.0)) +
                0.5 * valueNoise(p / 0.12 + vec2(41.0, 89.0));
  cloud = cloud / 1.5 - 0.5;
  lab.x += 0.014 * cloud;
  lab.yz = mix(lab.yz, uMean.yz, 0.06 + 0.06 * cloud);
  float mottle = valueNoise(p / 0.0045 + vec2(7.0, 151.0)) - 0.5;
  lab.x += 0.010 * mottle * smoothstep(1.2, 3.5, 0.0045 / px);
  return lab;
}

// Returns the alpha of the piece of one grid at p and its color in ink.
float aggregate(vec2 p, float px, vec4 layer, vec4 frame, vec2 salt,
                float limit, vec3 under, out vec3 ink) {
  ink = under;
  float cell = layer.x;
  float typical = 0.5 * cell * 0.5 * (layer.z + layer.w);
  float fade = smoothstep(0.8, 2.2, typical / px);
  if (fade <= 0.0) return 0.0;

  vec2 g = rotate(p, frame) / cell + frame.zw;
  vec2 ip = floor(g);
  vec2 fp = g - ip;
  vec2 sites[9];
  float best = 1e9;
  vec2 site = vec2(0.0);
  vec2 owner = ip;
  for (int j = 0; j < 3; j++) {
    for (int i = 0; i < 3; i++) {
      vec2 offset = vec2(float(i - 1), float(j - 1));
      vec2 c = ip + offset;
      vec2 jitter = vec2(hash(c + salt), hash(c + salt + vec2(83.0, 151.0)));
      vec2 s = offset + 0.1 + 0.8 * jitter;
      sites[j * 3 + i] = s;
      vec2 d = s - fp;
      float dd = dot(d, d);
      if (dd < best) {
        best = dd;
        site = s;
        owner = c;
      }
    }
  }

  // Presence follows the density field at the site.
  vec2 world = unrotate((ip + site - frame.zw) * cell, frame);
  float density = clamp(1.0 + uDensity.z * (dot(world, uDensity.xy) - uDensity.w),
                        0.15, 1.8);
  float presence = hash(owner + salt + vec2(17.0, 211.0));
  if (presence >= layer.y * density) return 0.0;

  float hk = hash(owner + salt + vec2(5.0, 97.0));
  float ha = hash(owner + salt + vec2(131.0, 41.0));
  float hv = hash(owner + salt + vec2(59.0, 173.0));
  float hc = hash(owner + salt + vec2(191.0, 23.0));
  // Smaller shrink factors are more frequent within a grid.
  float k = mix(layer.z, layer.w, hk * hk);
  float angle = 6.2831853 * ha;
  vec2 axis = vec2(cos(angle), sin(angle));
  float stretch = 0.62 * fract(hv * 7.0);

  vec2 q = fp - site;
  float dist = -1e9;
  for (int n = 0; n < 9; n++) {
    vec2 d = sites[n] - site;
    float len2 = dot(d, d);
    if (len2 < 1e-6) continue;
    float len = sqrt(len2);
    vec2 dir = d / len;
    // One random factor per edge, consistent across neighboring pixels.
    float w = mix(0.55, 1.0, fract(37.0 * sites[n].x + 53.0 * sites[n].y + 11.0 * hk));
    float along = dot(dir, axis);
    w *= 1.0 - stretch * along * along;
    dist = max(dist, dot(q, dir) - 0.5 * k * w * len);
  }
  if (fract(hc * 7.0 + hv) < 0.25) {
    // A concave bite: removes a wedge whose apex sits inside the piece.
    float turn = 6.2831853 * fract(hk * 5.0 + ha);
    vec2 toward = vec2(cos(turn), sin(turn));
    vec2 apex = toward * (0.5 * k) * mix(0.45, 0.75, fract(hc * 3.0));
    float open = mix(0.75, 1.15, fract(hv * 13.0));
    vec2 n1 = vec2(cos(turn + open), sin(turn + open));
    vec2 n2 = vec2(cos(turn - open), sin(turn - open));
    dist = max(dist, min(dot(q - apex, n1), dot(q - apex, n2)));
  }
  float distUnits = dist * cell;
  float aa = px * (0.75 + 1.1 * uSoftness);
  float alpha = (1.0 - smoothstep(-aa, aa, distUnits)) * fade;
  if (alpha <= 0.0) return 0.0;

  // Color: one ink, a soft gradient across the piece and rare veins or glass.
  ink = pickPigment(hc * limit);
  float size = 0.5 * k * cell;
  float sizePx = size / px;
  vec2 local = q * cell / size;
  if (sizePx > 10.0) {
    // Stone grain inside the larger pieces: a soft cloud and fine crystals.
    vec2 seed = 64.0 * vec2(hk, hc);
    float cloud = valueNoise(local * 1.6 + seed) - 0.5;
    float crystals = valueNoise(p / 0.0055 + seed) - 0.5;
    float detail = smoothstep(10.0, 30.0, sizePx);
    ink.x += detail * (0.032 * cloud + 0.018 * crystals);
    ink.yz *= 1.0 + detail * 0.22 * cloud;
  }
  ink.x += 0.022 * (fract(hc * 13.0) - 0.5);
  ink.yz *= mix(0.86, 1.08, fract(hc * 29.0));
  ink.x += 0.016 * dot(local, axis);
  vec2 across = vec2(-axis.y, axis.x);
  if (fract(hv * 3.0) < 0.35) {
    // Marble-like veining: a soft band with a faint seam inside it.
    float bend = dot(local, axis);
    float vein = abs(dot(local, across) - 0.8 * (fract(hv * 11.0) - 0.5) -
                     0.12 * bend * bend);
    float seam = 0.03 + 0.8 / max(sizePx, 1.0);
    float band = 1.0 - smoothstep(0.0, 0.32, vein);
    float line = 1.0 - smoothstep(seam * 0.5, seam, vein);
    ink.x += (0.012 * band + 0.006 * line) * smoothstep(6.0, 16.0, sizePx);
  }
  if (fract(hv * 5.0 + hc * 3.0) < 0.12) {
    // Glass or mother-of-pearl: lets the matrix through, with a bright rim
    // and a faint hue drift.
    float drift = 0.5 * dot(local, axis);
    float cs = cos(drift);
    float sn = sin(drift);
    ink.yz = vec2(cs * ink.y - sn * ink.z, sn * ink.y + cs * ink.z);
    ink = mix(under, ink, 0.55);
    ink.x += 0.010;
    float rim = 1.0 - smoothstep(0.0, 0.14 * size + px, -distUnits);
    ink.x += 0.016 * rim * smoothstep(4.0, 12.0, sizePx);
  }
  return alpha;
}

// Mineral dust: one speck per cell, entirely inside it.
float speck(vec2 p, float px, vec4 dust, vec4 frame, vec2 salt, out vec3 ink) {
  ink = uGround;
  float cell = dust.x;
  float typical = 0.5 * (dust.z + dust.w) * cell;
  float fade = smoothstep(0.45, 1.3, typical / px);
  if (fade <= 0.0) return 0.0;
  vec2 g = rotate(p, frame) / cell + frame.zw;
  vec2 c = floor(g);
  vec2 f = g - c;
  float h = hash(c + salt);
  if (h >= dust.y) return 0.0;
  float h2 = hash(c + salt + vec2(29.0, 71.0));
  float h3 = hash(c + salt + vec2(113.0, 5.0));
  float radius = mix(dust.z, dust.w, h2 * h2);
  vec2 center = 0.3 + 0.4 * vec2(h3, fract(h2 * 16.0));
  vec2 q = f - center;
  float angle = 6.2831853 * fract(h3 * 7.0);
  vec2 u = vec2(cos(angle), sin(angle));
  float a = dot(q, u);
  float b = dot(q, vec2(-u.y, u.x));
  float shape = max(max(abs(a), abs(b) * 1.45), 0.72 * (abs(a) + abs(b)) + 0.1 * a);
  float dist = (shape - radius) * cell;
  float aa = 0.8 * px;
  ink = mix(pickPigment(fract(h * 7.0 + h3)), uGround, 0.18);
  return (1.0 - smoothstep(-aa, aa, dist)) * fade * 0.9;
}

void main() {
  vec2 pixel = FlutterFragCoord();
  float shortSide = min(uSize.x, uSize.y);
  vec2 p = pixel / shortSide;
  float px = 1.0 / shortSide;

  vec3 under = matrixColor(p, px);
  // Pieces too small for the pixel grid tint the matrix with their mean.
  for (int i = 0; i < 4; i++) {
    vec4 layer = uLayer[i];
    float typical = 0.25 * layer.x * (layer.z + layer.w);
    float coverage = layer.y * 0.42 * 0.25 * (layer.z + layer.w) * (layer.z + layer.w);
    under = mix(under, uMean, coverage * (1.0 - smoothstep(0.8, 2.2, typical / px)));
  }
  for (int i = 0; i < 2; i++) {
    vec4 dust = uDust[i];
    float typical = 0.5 * (dust.z + dust.w) * dust.x;
    float coverage = dust.y * 2.4 * typical * typical / (dust.x * dust.x);
    under = mix(under, uMean, 0.9 * coverage * (1.0 - smoothstep(0.45, 1.3, typical / px)));
  }

  // Front to back: larger pieces cover smaller ones, which cover the dust.
  vec3 lab = vec3(0.0);
  float cover = 0.0;
  for (int i = 0; i < 4; i++) {
    if (cover > 0.999) break;
    vec3 ink;
    float salt = float(i);
    float limit = i == 0 ? uBigLimit : 1.0;
    float alpha = aggregate(p, px, uLayer[i], uFrame[i],
                            vec2(37.0 * salt, 101.0 * salt), limit, under, ink);
    lab += (1.0 - cover) * alpha * ink;
    cover += (1.0 - cover) * alpha;
  }
  for (int i = 0; i < 2; i++) {
    if (cover > 0.999) break;
    vec3 ink;
    float salt = float(i);
    float alpha = speck(p, px, uDust[i], uDustFrame[i],
                        vec2(61.0 + 47.0 * salt, 13.0 + 89.0 * salt), ink);
    lab += (1.0 - cover) * alpha * ink;
    cover += (1.0 - cover) * alpha;
  }
  lab += (1.0 - cover) * under;

  // Polish: a broad, faint reflection, without any cast shadow.
  float s = dot(p, uSheen.xy) - uSheen.z;
  lab.x += uSheen.w * (1.0 / (1.0 + 6.0 * s * s) - 0.5);

  float noise = tileNoise(pixel) - 0.5;
  float matteness = mix(0.45, 1.0, smoothstep(42.0, 160.0, shortSide));
  lab.x += 0.020 * uGrain * matteness * noise;
  fragColor = finishPastel(lab, noise / 255.0);
}

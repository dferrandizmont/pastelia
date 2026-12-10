#include <flutter/runtime_effect.glsl>
#include "a1_color.glsl"

uniform vec2 uSize;
uniform float uSoftness;
uniform float uGrain;
uniform vec4 uDirection; // Normal, base wave amplitude and modulation phase.
uniform vec4 uWave;      // Frequency and phase of each wave.
uniform vec2 uDrift;
uniform float uEdge[30];
uniform vec3 uColors[29];

out vec4 fragColor;

vec3 bandAt(float t, out vec2 edges) {
  if (t < uEdge[14]) {
    if (t < uEdge[7]) {
      if (t < uEdge[3]) {
        if (t < uEdge[1]) {
          edges = vec2(uEdge[0], uEdge[1]);
          return uColors[0];
        } else {
          if (t < uEdge[2]) {
            edges = vec2(uEdge[1], uEdge[2]);
            return uColors[1];
          } else {
            edges = vec2(uEdge[2], uEdge[3]);
            return uColors[2];
          }
        }
      } else {
        if (t < uEdge[5]) {
          if (t < uEdge[4]) {
            edges = vec2(uEdge[3], uEdge[4]);
            return uColors[3];
          } else {
            edges = vec2(uEdge[4], uEdge[5]);
            return uColors[4];
          }
        } else {
          if (t < uEdge[6]) {
            edges = vec2(uEdge[5], uEdge[6]);
            return uColors[5];
          } else {
            edges = vec2(uEdge[6], uEdge[7]);
            return uColors[6];
          }
        }
      }
    } else {
      if (t < uEdge[10]) {
        if (t < uEdge[8]) {
          edges = vec2(uEdge[7], uEdge[8]);
          return uColors[7];
        } else {
          if (t < uEdge[9]) {
            edges = vec2(uEdge[8], uEdge[9]);
            return uColors[8];
          } else {
            edges = vec2(uEdge[9], uEdge[10]);
            return uColors[9];
          }
        }
      } else {
        if (t < uEdge[12]) {
          if (t < uEdge[11]) {
            edges = vec2(uEdge[10], uEdge[11]);
            return uColors[10];
          } else {
            edges = vec2(uEdge[11], uEdge[12]);
            return uColors[11];
          }
        } else {
          if (t < uEdge[13]) {
            edges = vec2(uEdge[12], uEdge[13]);
            return uColors[12];
          } else {
            edges = vec2(uEdge[13], uEdge[14]);
            return uColors[13];
          }
        }
      }
    }
  } else {
    if (t < uEdge[21]) {
      if (t < uEdge[17]) {
        if (t < uEdge[15]) {
          edges = vec2(uEdge[14], uEdge[15]);
          return uColors[14];
        } else {
          if (t < uEdge[16]) {
            edges = vec2(uEdge[15], uEdge[16]);
            return uColors[15];
          } else {
            edges = vec2(uEdge[16], uEdge[17]);
            return uColors[16];
          }
        }
      } else {
        if (t < uEdge[19]) {
          if (t < uEdge[18]) {
            edges = vec2(uEdge[17], uEdge[18]);
            return uColors[17];
          } else {
            edges = vec2(uEdge[18], uEdge[19]);
            return uColors[18];
          }
        } else {
          if (t < uEdge[20]) {
            edges = vec2(uEdge[19], uEdge[20]);
            return uColors[19];
          } else {
            edges = vec2(uEdge[20], uEdge[21]);
            return uColors[20];
          }
        }
      }
    } else {
      if (t < uEdge[25]) {
        if (t < uEdge[23]) {
          if (t < uEdge[22]) {
            edges = vec2(uEdge[21], uEdge[22]);
            return uColors[21];
          } else {
            edges = vec2(uEdge[22], uEdge[23]);
            return uColors[22];
          }
        } else {
          if (t < uEdge[24]) {
            edges = vec2(uEdge[23], uEdge[24]);
            return uColors[23];
          } else {
            edges = vec2(uEdge[24], uEdge[25]);
            return uColors[24];
          }
        }
      } else {
        if (t < uEdge[27]) {
          if (t < uEdge[26]) {
            edges = vec2(uEdge[25], uEdge[26]);
            return uColors[25];
          } else {
            edges = vec2(uEdge[26], uEdge[27]);
            return uColors[26];
          }
        } else {
          if (t < uEdge[28]) {
            edges = vec2(uEdge[27], uEdge[28]);
            return uColors[27];
          } else {
            edges = vec2(uEdge[28], uEdge[29]);
            return uColors[28];
          }
        }
      }
    }
  }
}

vec3 shadeBand(vec3 color, vec2 edges, float t, float gradient) {
  float d = (t - edges.x) / gradient;
  float width = (edges.y - edges.x) / gradient;
  float spread = clamp(width * mix(0.38, 0.68, uSoftness), 0.004, 0.038);
  float strength = mix(0.055, 0.093, smoothstep(0.012, 0.06, width));
  float shade = exp(-max(d, 0.0) / spread) * strength * mix(1.0, 0.70, uSoftness);
  color.x += 0.018 * clamp(d / max(width, 0.001), 0.0, 1.0) - shade;
  color.yz *= 1.0 + 2.5 * shade;
  return color;
}

void main() {
  vec2 pixel = FlutterFragCoord();
  vec2 pos = (pixel - 0.5 * uSize) / uSize.x;
  vec2 dir = uDirection.xy;
  float t = dot(pos, dir);
  float s = dot(pos, vec2(-dir.y, dir.x));
  float modulation = 2.6 * t + uDirection.w;
  float amplitude = uDirection.z * (1.0 + 0.45 * sin(modulation));
  float a = uWave.x * s + uWave.y + uDrift.x * t;
  float b = uWave.z * s + uWave.w - uDrift.y * t;
  float w = sin(a) + 0.55 * sin(b);
  float wa = cos(a);
  float wb = 0.55 * cos(b);
  float tp = t + amplitude * w;
  float ds = amplitude * (uWave.x * wa + uWave.z * wb);
  float dt = amplitude * (uDrift.x * wa - uDrift.y * wb)
      + uDirection.z * 1.17 * cos(modulation) * w;
  float g = max(length(vec2(1.0 + dt, ds)), 0.01);
  float aa = g / uSize.x;

  vec2 edge;
  vec3 base = bandAt(tp - aa, edge);
  vec3 col = shadeBand(base, edge, tp, g);
  if (tp + aa > edge.y) {
    vec2 nextEdge;
    vec3 next = bandAt(tp + aa, nextEdge);
    col = mixLab(col, shadeBand(next, nextEdge, tp, g),
                 smoothstep(-aa, aa, tp - edge.y));
  }
  fragColor = paperColor(col, pixel, uGrain, vec2(0.5));
}

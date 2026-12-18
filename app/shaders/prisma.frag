#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uFrequency;
uniform float uSoftness;
uniform float uGrain;
uniform vec2 uAxis;
uniform float uPhase;
uniform float uReflection;
uniform vec4 uMass[6];  // center and reciprocal radii in canvas UV
uniform vec3 uPigment[6];
uniform sampler2D uNoise;

out vec4 fragColor;

#include "pastel.glsl"

void addMass(vec2 p, vec4 mass, vec3 pigment, inout vec4 sum,
             inout float chroma) {
  if (mass.z == 0.0) return;
  vec2 q = (p - mass.xy) * mass.zw;
  float radius = dot(q, q);
  float edge = mix(2.2, 1.05, uSoftness);
  // A smooth, reciprocal falloff has no contour and stays defined beyond
  // the canvas, including where the glass displaces the background.
  float falloff = 1.0 + radius * edge;
  float weight = 1.0 / (falloff * falloff * falloff);
  sum += weight * vec4(pigment, 1.0);
  chroma += weight * length(pigment.yz);
}

void main() {
  vec2 pixel = FlutterFragCoord();
  vec2 uv = pixel / uSize;
  float rate = uFrequency / (uSize.x * uAxis.x);
  float cell = fract(dot(pixel - 0.5 * uSize, uAxis) * rate + uPhase);

  // The cross-section's normal drives the sideways displacement. Closing
  // the profile at both ends makes adjacent lenses meet continuously.
  float normal = sin((cell - 0.5) * 3.14159265);
  float lens = 2.6 * normal * (1.0 - normal * normal);
  float refraction = 1.0 - smoothstep(0.13, 0.34, rate);
  float bend = lens * mix(0.076, 0.044, uSoftness) * refraction;
  vec2 p = uv + bend * uAxis * vec2(1.0, uSize.x / uSize.y);

  vec4 sum = vec4(0.0);
  float chroma = 0.0;
  addMass(p, uMass[0], uPigment[0], sum, chroma);
  addMass(p, uMass[1], uPigment[1], sum, chroma);
  addMass(p, uMass[2], uPigment[2], sum, chroma);
  addMass(p, uMass[3], uPigment[3], sum, chroma);
  addMass(p, uMass[4], uPigment[4], sum, chroma);
  addMass(p, uMass[5], uPigment[5], sum, chroma);
  vec3 lab = sum.xyz / sum.w;
  lab.yz = keepChroma(lab.yz, chroma / sum.w, 0.57);

  // The narrower reflection fades out before the broader valley or bend.
  float highlightAA = 1.0 - smoothstep(0.070, 0.20, rate);
  float valleyAA = 1.0 - smoothstep(0.12, 0.32, rate);
  float highlight = 1.0 - smoothstep(
      0.01, mix(0.17, 0.245, uSoftness), abs(cell - 0.25));
  float valley = 1.0 - smoothstep(0.01, 0.25, abs(cell - 0.73));
  float across = (uv.x - uReflection) + 0.30 * (uv.y - 0.5);
  float reflection = 0.30 + 0.70 / (1.0 + 12.0 * across * across);
  float light = reflection * highlight * highlightAA *
                mix(0.077, 0.058, uSoftness);
  float shade = valley * valleyAA * mix(0.028, 0.016, uSoftness) *
                (1.0 - 0.56 * yellowShadowMask(lab));
  float noise = tileNoise(pixel) - 0.5;
  // A broad wash also gives a monochrome glass tint some depth at icon size.
  lab.x += (0.25 + 0.75 * (1.0 - lab.x)) * (0.055 * reflection + light)
         - shade * smoothstep(0.0, 0.35, lab.x) + 0.028 * uGrain * noise;
  fragColor = finishPastel(lab, noise / 255.0);
}

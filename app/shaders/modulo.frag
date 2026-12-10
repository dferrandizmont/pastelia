#include <flutter/runtime_effect.glsl>
#include "a1_color.glsl"

uniform vec2 uSize;
uniform float uSoftness;
uniform float uGrain;
uniform vec3 uColors[9];
uniform vec4 uModules[12]; // Grid origin and size of each module.
uniform vec4 uPaint[12];   // Shape, quarter turns, ground and ink.

out vec4 fragColor;

vec3 colorAt(float index) {
  if (index < 0.5) return uColors[0];
  if (index < 1.5) return uColors[1];
  if (index < 2.5) return uColors[2];
  if (index < 3.5) return uColors[3];
  if (index < 4.5) return uColors[4];
  if (index < 5.5) return uColors[5];
  if (index < 6.5) return uColors[6];
  if (index < 7.5) return uColors[7];
  return uColors[8];
}

float shapeDistance(float shape, vec2 p) {
  if (shape == 0.0) return length(p) - 1.0;
  if (shape == 1.0) return length(p - vec2(-1.0, 1.0)) - 2.0;
  if (shape == 2.0) return (p.x + p.y) * 0.707107;
  if (shape == 3.0) return length(vec2(p.x, min(p.y + 1.0, 0.0))) - 1.0;
  if (shape == 4.0) return length(vec2(p.x, p.y - clamp(p.y, -1.0, 1.0))) - 1.0;
  return length(p - vec2(0.0, 1.0)) - 1.0;
}

bool inside(vec2 grid, vec4 bounds) {
  vec2 p = grid - bounds.xy;
  return all(greaterThanEqual(p, vec2(0.0))) && all(lessThan(p, bounds.zw));
}

vec3 paintModule(vec2 grid, vec2 cellPixels, vec4 bounds, vec4 paint) {
  vec2 p = ((grid - bounds.xy) * 2.0 - bounds.zw) / bounds.z;
  if (paint.y == 1.0) p = vec2(-p.y, p.x);
  else if (paint.y == 2.0) p = -p;
  else if (paint.y == 3.0) p = vec2(p.y, -p.x);
  float aa = mix(0.85, 2.0, uSoftness) * 2.0 /
      (bounds.z * min(cellPixels.x, cellPixels.y));
  float coverage = 1.0 - smoothstep(-aa, aa, shapeDistance(paint.x, p));
  return mixLab(colorAt(paint.z), colorAt(paint.w), coverage);
}

vec3 gridColor(vec2 grid, vec2 cellPixels) {
  if (inside(grid, uModules[0])) return paintModule(grid, cellPixels, uModules[0], uPaint[0]);
  if (inside(grid, uModules[1])) return paintModule(grid, cellPixels, uModules[1], uPaint[1]);
  if (inside(grid, uModules[2])) return paintModule(grid, cellPixels, uModules[2], uPaint[2]);
  if (inside(grid, uModules[3])) return paintModule(grid, cellPixels, uModules[3], uPaint[3]);
  if (inside(grid, uModules[4])) return paintModule(grid, cellPixels, uModules[4], uPaint[4]);
  if (inside(grid, uModules[5])) return paintModule(grid, cellPixels, uModules[5], uPaint[5]);
  if (inside(grid, uModules[6])) return paintModule(grid, cellPixels, uModules[6], uPaint[6]);
  if (inside(grid, uModules[7])) return paintModule(grid, cellPixels, uModules[7], uPaint[7]);
  if (inside(grid, uModules[8])) return paintModule(grid, cellPixels, uModules[8], uPaint[8]);
  if (inside(grid, uModules[9])) return paintModule(grid, cellPixels, uModules[9], uPaint[9]);
  if (inside(grid, uModules[10])) return paintModule(grid, cellPixels, uModules[10], uPaint[10]);
  if (inside(grid, uModules[11])) return paintModule(grid, cellPixels, uModules[11], uPaint[11]);
  return uColors[0];
}

void main() {
  vec2 pixel = FlutterFragCoord();
  vec2 cellPixels = uSize / vec2(4.0, 9.0);
  vec3 col = gridColor(pixel / cellPixels, cellPixels);
  fragColor = paperColor(col, pixel, uGrain, vec2(0.5));
}

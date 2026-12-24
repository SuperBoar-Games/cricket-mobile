#version 460 core
// The brush lines of the sea, painted once: how light each band is (red) and how strong the lines are (green).
#include <flutter/runtime_effect.glsl>
precision highp float;

uniform vec2 uPage;    // the sea, in units, as is all that follows
uniform float uScale;
uniform float uWide;   // the map on it
uniform float uColumns;
uniform vec3 uRows;    // the middle of the two rows of islands and of the island of your friends
uniform vec4 uTitle;   // left, top, right and bottom of words that lie on the water
uniform vec4 uWords;
out vec4 colour;

vec2 way(vec2 p) {
  vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
  q += dot(q, q.yzx + 33.33);
  return fract((q.xx + q.yz) * q.zy) * 2.0 - 1.0;
}

// About -1 to 1.
float noise(vec2 p) {
  vec2 i = floor(p), f = p - i, u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
  return 1.7 * mix(
    mix(dot(way(i), f), dot(way(i + vec2(1.0, 0.0)), f - vec2(1.0, 0.0)), u.x),
    mix(dot(way(i + vec2(0.0, 1.0)), f - vec2(0.0, 1.0)), dot(way(i + vec2(1.0, 1.0)), f - vec2(1.0, 1.0)), u.x), u.y);
}

float bell(vec2 d) { return exp(-dot(d, d)); }

// The water parts in front of an island and closes behind it. The lines are where this is a multiple of the gap.
float stream(vec2 p) {
  float x = p.x - 0.5 * uPage.x, s = p.y;
  s += 15.0 * noise(p / vec2(205.0, 62.0) + 3.7) + 9.0 * noise(p / vec2(140.0, 140.0) + 9.2) + 6.6 * sin(x / 55.0 + p.y / 66.0);
  float across = 0.0;
  for (int i = 0; i < 4; i++) {
    float d = (x + 0.5 * uWide - 15.0 - (float(i) + 0.5) * (uWide - 30.0) / uColumns) / 47.0;
    across += step(float(i) + 0.5, uColumns) * exp(-0.9 * d * d);
  }
  float a = p.y - uRows.x, b = p.y - uRows.y;
  s -= 1.45 * across * (a * exp(-0.9 * a * a / 1850.0) + b * exp(-0.9 * b * b / 1850.0));
  vec2 f = vec2(x + 0.5 * uWide - 100.0, p.y - uRows.z);
  s -= 1.45 * f.y * exp(-0.9 * (f.x * f.x / 11000.0 + f.y * f.y / 3100.0));
  // Eddies.
  s += 38.0 * bell((p - vec2(0.74 * uPage.x, uRows.z - 62.0)) / vec2(37.0, 19.0));
  s -= 30.0 * bell((p - vec2(0.62 * uPage.x, uRows.z + 96.0)) / vec2(42.0, 22.0));
  s += 26.0 * bell((p - vec2(0.24 * uPage.x, uRows.z + 92.0)) / vec2(34.0, 18.0));
  s -= 20.0 * bell((p - vec2(0.52 * uPage.x, 0.5 * (uRows.x + uRows.y))) / vec2(26.0, 13.0));
  s += 34.0 * bell((p - vec2(0.95 * uPage.x, uRows.z + 50.0)) / vec2(36.0, 19.0));
  return s / 14.2;
}

float calm(vec2 p, vec4 words) {
  return bell(max(max(words.xy - p, p - words.zw), 0.0) / vec2(19.0, 9.0));
}

void main() {
  vec2 p = FlutterFragCoord().xy / uScale;
  float f = stream(p);
  float g = length(vec2(stream(p + vec2(0.7, 0.0)) - f, stream(p + vec2(0.0, 0.7)) - f)) / 0.7 + 1e-4;
  float u = fract(f), band = mod(floor(f), 5.0), near = mod(floor(f + 0.5), 5.0);
  float light = band < 0.5 ? 0.50 : band < 1.5 ? 0.76 : band < 2.5 ? 0.12 : band < 3.5 ? 1.0 : 0.58;
  float even = mod(floor(f + 0.5), 2.0);
  float thick = near < 0.5 ? 1.15 : even < 0.5 ? 0.78 : 0.5, strong = near < 0.5 ? 1.0 : even < 0.5 ? 0.62 : 0.34;
  thick *= clamp(1.0 + 1.5 * noise(p / vec2(108.0, 12.0) + 5.0), 0.15, 2.0);
  float line = clamp((thick - min(u, 1.0 - u) / g) * 1.6 + 0.5, 0.0, 1.0) * strong * clamp((1.1 / 14.2 * 13.0 - g) * 3.0, 0.0, 1.0);
  float still = max(calm(p, uTitle), calm(p, uWords));
  float edge = smoothstep(2.0, 16.0, p.y) * smoothstep(1.0, 10.0, uPage.y - p.y);
  colour = vec4(mix(0.5, light, edge * (1.0 - 0.6 * still)), line * edge * (1.0 - 0.86 * still), 0.0, 1.0);
}

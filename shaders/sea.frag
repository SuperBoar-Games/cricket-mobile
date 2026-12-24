#version 460 core
// The moving sea: the brush lines sway with the swell that also lifts the islands.
#include <flutter/runtime_effect.glsl>
precision highp float;

uniform vec2 uPage;   // the sea, in units
uniform float uShore; // where it begins, in pixels
uniform float uScale;
uniform float uTime;
uniform sampler2D uFlow;
out vec4 colour;

const float turn = 6.2831853;

void main() {
  vec2 p = (FlutterFragCoord().xy - vec2(0.0, uShore)) / uScale;
  float a = turn * (p.x / 230.0 + p.y / 420.0 - uTime / 5.2), b = turn * (p.x / 120.0 - p.y / 210.0 - uTime / 3.4);
  vec2 q = p - vec2(2.0 * cos(a), 3.2 * sin(a) + 1.5 * sin(b));
  vec4 flow = texture(uFlow, clamp(q / uPage, 0.002, 0.998));
  float down = clamp(p.y / uPage.y, 0.0, 1.0);
  vec3 c = mix(vec3(0.165, 0.478, 0.561), vec3(0.051, 0.227, 0.345), down);
  c += (flow.r - 0.5) * vec3(0.040, 0.058, 0.055);
  // Light runs along the lines, as on a current.
  float run = 0.5 + 0.5 * sin(p.x / 30.0 - uTime * 1.1 + 2.4 * sin(p.y / 31.0));
  colour = vec4(mix(c, vec3(0.984, 0.953, 0.875), (0.12 + 0.20 * run * run) * flow.g), 1.0);
}

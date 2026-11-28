#include <flutter/runtime_effect.glsl>
// The night: one dark rectangle over the screen with soft holes where lights are. Up to 10 lights (the fire, up to 8 players, one spare).
precision highp float;
uniform vec4 uDark;       // colour and strength of the darkness
uniform vec4 uLight[10];  // x, y, radius (screen points), strength
out vec4 fragColor;

void main() {
  vec2 p = FlutterFragCoord().xy;
  float a = uDark.a;
  for (int i = 0; i < 10; i++) {
    vec4 L = uLight[i];
    if (L.z <= 0.) continue;
    float d = length(p - L.xy) / L.z;
    float v = d < .45 ? mix(1., .75, d / .45) : d < .8 ? mix(.75, .2, (d - .45) / .35) : mix(.2, 0., clamp((d - .8) / .2, 0., 1.));
    a *= 1. - v * L.w;
  }
  fragColor = vec4(uDark.rgb * a, a);
}

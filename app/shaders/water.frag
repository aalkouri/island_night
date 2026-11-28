#include <flutter/runtime_effect.glsl>
// The sea around the home island (WATER_FRAG in public/game.js).
precision highp float;
uniform vec2 uRes;
uniform vec2 uCam;
uniform float uZoom;
uniform float uTime;
uniform float uR; // radius of the island
out vec4 fragColor;

float edgeI(float a, float r) { return r + 16. * sin(3. * a + 1.3) + 9. * sin(7. * a + .4) + 5. * sin(13. * a + 2.1); }

void main() {
  vec2 p = uCam + (FlutterFragCoord().xy - uRes * .5) / uZoom;
  float d = length(p) - edgeI(atan(p.y, p.x), uR), t = uTime;
  float w = (sin(p.x * .045 + t * .9) + sin(p.y * .05 - t * 1.1) + sin((p.x * .7 + p.y) * .03 + t * .6) + sin(length(p) * .06 - t * 1.4)) * .25;
  vec3 deep = vec3(.03, .13, .24), mid = vec3(.07, .33, .46), shallow = vec3(.22, .62, .62);
  float k = clamp(d / 260., 0., 1.);
  vec3 c = mix(shallow, mid, smoothstep(0., .35, k));
  c = mix(c, deep, smoothstep(.25, 1., k));
  c += vec3(.04, .07, .09) * w;
  float g = smoothstep(.5, .95, w + .12 * sin(p.x * .2 + t * 2.) * sin(p.y * .2 - t * 1.7));
  c += vec3(.5, .7, .8) * g * .1 * (1. - k * .6);
  float e1 = (d - (10. + 7. * sin(t * 1.2))) / 7., e2 = (d - (34. + 10. * sin(t * 1.2 + 1.5))) / 5.;
  float f1 = exp(-e1 * e1), f2 = exp(-e2 * e2) * .55 * (.5 + .5 * sin(p.x * .08 + p.y * .06 + t));
  c = mix(c, vec3(.93, .98, 1.), clamp(f1 * .85 + f2, 0., 1.));
  fragColor = vec4(c, 1.);
}

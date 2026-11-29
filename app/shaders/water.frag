#include <flutter/runtime_effect.glsl>
// The sea around the islands (WATER_FRAG in public/game.js): the up to four islands close to the screen shape its shallows.
precision highp float;
uniform vec2 uRes;
uniform vec2 uCam;
uniform float uZoom;
uniform float uTime;
uniform vec4 uI[4]; // x, y, radius (0 = none), outline seed (0 = the round home island)
out vec4 fragColor;

float edgeI(float a, float r, float s) {
  float k = s == 0. ? 1. : 1. + .17 * sin(2. * a + 2.1 * s) + .11 * sin(3. * a + 3.7 * s) + .06 * sin(5. * a + 1.3 * s);
  return r * k + 16. * sin(3. * a + 1.3 + s) + 9. * sin(7. * a + .4 + 2. * s) + 5. * sin(13. * a + 2.1 + 3. * s);
}

void main() {
  vec2 p = uCam + (FlutterFragCoord().xy - uRes * .5) / uZoom;
  float d = 5000., t = uTime;
  for (int i = 0; i < 4; i++) {
    vec4 I = uI[i];
    if (I.z <= 0.) continue;
    vec2 q = p - I.xy;
    float l = length(q);
    if (l - I.z * 1.36 > d) continue;
    d = min(d, l - edgeI(atan(q.y, q.x), I.z, I.w));
  }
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

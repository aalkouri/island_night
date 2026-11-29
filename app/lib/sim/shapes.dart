// Island shapes, biomes and the seeded random numbers. A port of the shape half of public/recipes.js and of the island generation in server.js:
// the same game code gives the same islands here as on the website (test/parity_test.dart checks that).
import 'dart:math' as math;

const double tau = math.pi * 2;
double hypot(double a, double b) => math.sqrt(a * a + b * b);
int jsRound(double v) => (v + 0.5).floor(); // JavaScript rounds .5 up, Dart rounds it away from zero

const int _m32 = 0xffffffff;

/// The website's `seeded(code)`: text in, repeatable random numbers 0..1 out.
double Function() seeded(String code) {
  var h = 2166136261;
  for (final ch in code.codeUnits) {
    h = ((h ^ ch) * 16777619) & _m32;
  }
  return mulberry(h);
}

double Function() mulberry(int seed) {
  var a = seed & _m32;
  return () {
    a = (a + 0x6D2B79F5) & _m32;
    var t = ((a ^ (a >> 15)) * (1 | a)) & _m32;
    t = ((t + (((t ^ (t >> 7)) * (61 | t)) & _m32)) ^ t) & _m32;
    return (t ^ (t >> 14)) / 4294967296.0;
  };
}

class Island {
  Island(this.x, this.y, this.r, this.b, [this.s = 0, this.big = false]);
  final bool big; // of the app's own map, where a larger island also holds more
  final double x, y, r;
  final double s; // outline seed (0 = the round home island)
  String b; // biome: f forest, s snow, d desert, m snow and desert, l lava
}

const double homeR = 3600, worldR = 24000, islandGap = 450;
const double shapeMax = 1.34; // the furthest an outline can reach, in island radii

double shapeK(double a, double s) => s == 0
    ? 1
    : 1 + .17 * math.sin(2 * a + s * 2.1) + .11 * math.sin(3 * a + s * 3.7) + .06 * math.sin(5 * a + s * 1.3);
double edgeR(Island i, double a) => i.r * shapeK(a, i.s);
double edgeRat(Island i, double x, double y) => edgeR(i, math.atan2(y - i.y, x - i.x));

/// On the island's land (m = margin in from the shore; negative = out into the water).
bool inIsland(Island i, double x, double y, [double m = 0]) {
  final d = hypot(x - i.x, y - i.y);
  return d < i.r * shapeMax - m && d < edgeRat(i, x, y) - m; // (most islands are far off: the first half settles it)
}

/// The drawn coastline, a little wavier than the walkable one (edgeJ in game.js).
double drawnEdge(double a, double r, [double s = 0, double ss = 0]) =>
    r * shapeK(a, ss) + 16 * math.sin(3 * a + 1.3 + s) + 9 * math.sin(7 * a + .4 + s * 2) + 5 * math.sin(13 * a + 2.1 + s * 3);

const double forestCut = 0.404;
(double, double) homeDir(double ix, double iy) {
  var l = hypot(ix, iy);
  if (l == 0) l = 1;
  return (-ix / l, -iy / l);
}

double forestEdge(double ix, double iy, double w) =>
    forestCut + 0.05 * math.sin(w * 7 + ix * 0.001) + 0.025 * math.sin(w * 17 + iy * 0.001);

bool inForestPart(double ix, double iy, double r, double x, double y) {
  final (ux, uy) = homeDir(ix, iy);
  final dx = x - ix, dy = y - iy, t = (dx * ux + dy * uy) / r, w = (dx * -uy + dy * ux) / r;
  return t > forestEdge(ix, iy, w);
}

String biomeAt(Island i, double x, double y) {
  if (inForestPart(i.x, i.y, i.r, x, y)) return 'f';
  if (i.b != 'm') return i.b;
  final (ux, uy) = homeDir(i.x, i.y);
  return ((x - i.x) * -uy + (y - i.y) * ux) < 0 ? 's' : 'd';
}

// home's snow quarter: a wedge to the north
const double snowA = -math.pi / 2;
double snowIn(double a) => 650 + 60 * math.sin(5 * a + 1.3);
double snowHalf(double d) => math.pi / 4 + 0.05 * math.sin(d / 210) + 0.03 * math.sin(d / 77 + 2);
bool inSnow(double x, double y) {
  final d = hypot(x, y), a = math.atan2(y, x);
  if (d < snowIn(a)) return false;
  final da = (a - snowA + math.pi) % tau - math.pi; // Dart's % is never negative
  return da.abs() < snowHalf(d);
}

bool _clash(Island a, Island b, double gap) {
  if (hypot(a.x - b.x, a.y - b.y) > (a.r + b.r) * shapeMax + gap) return false;
  for (final (p, q) in [(a, b), (b, a)]) {
    for (var k = 0; k < 64; k++) {
      final an = k / 64 * 6.2832, e = edgeR(p, an);
      if (inIsland(q, p.x + math.cos(an) * e, p.y + math.sin(an) * e, -gap)) return true;
    }
  }
  return hypot(a.x - b.x, a.y - b.y) < math.min(a.r, b.r) * 0.6;
}

/// How much an island holds, next to one as big as home.
double islandFull(Island s) => math.min(s.big ? 2.5 : 1, (s.r / homeR) * (s.r / homeR) * 1.3);

/// The app's map (version 3): about ten islands, none smaller than home. Games saved on the website's map (version 2) keep it.
List<Island> genBigIslands(String code) {
  final rnd = seeded('$code@big'), out = [Island(0, 0, homeR, 'f')];
  // the two near home first, then the largest; where no room is left for one that size, a somewhat smaller one is tried
  var size = 1.6, tries = 0;
  while (out.length < 13 && size >= 1) {
    final near = out.length <= 2, r = homeR * (near ? 1 + rnd() * .25 : size * (.94 + rnd() * .06));
    final bound = r * shapeMax, lo = homeR + bound + (near ? 500 : islandGap), hi = near ? lo + 600 : worldR - bound - 300;
    final dist = lo + rnd() * (hi - lo), a = rnd() * 6.283, x = math.cos(a) * dist, y = math.sin(a) * dist;
    final s = double.parse((out.length * 1.7).toStringAsFixed(1)), cand = Island(x, y, r, '', s);
    if (hi < lo || r < homeR || out.any((i) => _clash(cand, i, islandGap))) {
      if (++tries > 600) {
        tries = 0;
        size -= .05;
      }
      continue;
    }
    if (!near && size > 1.35) size -= .05;
    out.add(Island(jsRound(x).toDouble(), jsRound(y).toDouble(), jsRound(r).toDouble(), 'f', s, true));
  }
  // what grows where: forest, snow, desert, volcano, harder and harder; the farther from home, the likelier the harder ones
  final far = out.skip(1).toList()..sort((a, b) => (hypot(a.x, a.y) - a.r).compareTo(hypot(b.x, b.y) - b.r));
  for (final (k, i) in far.indexed) {
    final t = ((k / (far.length - 1) - .2) / .7).clamp(0.0, 1.0), u = t * t * (3 - 2 * t);
    var q = rnd();
    i.b = biomeTiers.last.$1;
    for (final (b, atHome, atEdge) in biomeTiers) {
      if ((q -= atHome + (atEdge - atHome) * u) < 0) {
        i.b = b;
        break;
      }
    }
  }
  // each kind of land is somewhere: what is missing takes the place of the farthest island of a kind there are others of
  for (final (b, ok) in [('l', 'l'), ('d', 'dm'), ('s', 'sm')]) {
    if (far.any((i) => ok.contains(i.b))) continue;
    final spare = far.reversed.where((i) => i.b == 'f' || far.where((o) => o.b == i.b).length > 1);
    spare.firstOrNull?.b = b;
  }
  return out;
}

/// Kinds of land from the easiest to the hardest, with the chance of each close to home and at the edge of the world (m: half snow, half desert).
const biomeTiers = [('f', .60, .05), ('s', .30, .15), ('m', .05, .15), ('d', .04, .30), ('l', .01, .35)];

/// Map version 2: every island of the world for a game code; island 0 is home.
List<Island> genIslands(String code) {
  final rnd = seeded(code), out = [Island(0, 0, homeR, 'f')];
  var tries = 0;
  while (out.length < 61 && tries++ < 80000) {
    final near = out.length <= 2, q = rnd();
    final r = near ? homeR * (0.7 + rnd() * 0.7) : q < 0.5 ? homeR * (0.6 + rnd() * 0.3) : homeR * (0.9 + rnd() * 0.5);
    final bound = r * shapeMax, lo = homeR + bound + (near ? 500 : islandGap), hi = near ? lo + 600 : worldR - bound - 300;
    final dist = lo + rnd() * (hi - lo), a = rnd() * 6.283, x = math.cos(a) * dist, y = math.sin(a) * dist;
    final s = double.parse((out.length * 1.7).toStringAsFixed(1));
    final cand = Island(x, y, r, '', s);
    if (out.any((i) => _clash(cand, i, islandGap))) continue;
    final b = rnd();
    out.add(Island(jsRound(x).toDouble(), jsRound(y).toDouble(), jsRound(r).toDouble(),
        b < 0.28 ? 'm' : b < 0.6 ? 's' : b < 0.92 ? 'd' : 'l', s));
  }
  if (out.length > 2 && !out.any((i) => i.b == 's' || i.b == 'm')) out.last.b = 's';
  if (out.length > 2 && !out.skip(1).any((i) => i.b == 'd' || i.b == 'm')) out.last.b = 'd';
  return out;
}

/// How far to turn from angle [b] to reach angle [a], -pi..pi.
double angDiff(double a, double b) => math.atan2(math.sin(a - b), math.cos(a - b));

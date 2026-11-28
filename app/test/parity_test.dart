// The app's world must match the website's: compares against numbers written by tool/parity.js.
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:islandnight/sim/shapes.dart';
import 'package:islandnight/sim/world.dart';

void main() {
  final j = jsonDecode(File('test/parity.json').readAsStringSync()) as Map<String, dynamic>;
  double n(Object? v) => (v as num).toDouble();

  (j['codes'] as Map<String, dynamic>).forEach((code, v) {
    test('random numbers and islands of $code', () {
      final r = seeded('$code#1');
      for (final e in v['rnd'] as List) {
        expect(r(), n(e));
      }
      final isl = genIslands(code), want = v['isl'] as List;
      expect(isl.length, want.length);
      for (var i = 0; i < isl.length; i++) {
        final a = isl[i], b = want[i] as List;
        expect([a.x, a.y, a.r, a.b, a.s], [n(b[0]), n(b[1]), n(b[2]), b[3], n(b[4])], reason: 'island $i');
      }
    });
  });
  test('fire levels', () {
    for (var l = 1; l <= fireMax; l++) {
      expect(campR(l), n(j['camp'][l - 1]));
      expect(fuelMax(l), n(j['fuel'][l - 1]));
    }
  });
  test('snow quarter', () {
    for (final s in j['snow'] as List) {
      expect(inSnow(n(s[0]), n(s[1])), s[2] == 1);
    }
  });
  test('biomes and coastlines', () {
    final isl = genIslands('ABCD');
    for (final b in j['biome'] as List) {
      final i = isl[b[0] as int];
      expect(biomeAt(i, n(b[1]), n(b[2])), b[3]);
      expect(inIsland(i, n(b[1]), n(b[2])), b[4] == 1);
    }
  });
}

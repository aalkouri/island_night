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
  (j['places'] as Map<String, dynamic>).forEach((code, v) {
    test('resources, loot, traders, lava, villages and cabins of $code', () {
      final isl = genIslands(code), loot = genLoot(isl, code), lava = genLava(isl, code, loot), res = [for (final (i, s) in isl.indexed) i == 0 ? <Res>[] : islandRes(s, i, code)];
      expect([for (final r in res) r.length], v['n']);
      const letter = {ResKind.tree: 't', ResKind.pine: 'p', ResKind.cactus: 'c', ResKind.rock: 'r', ResKind.gold: 'g', ResKind.bush: 'b'};
      expect([for (final r in res[5]) [letter[r.kind], r.x.toStringAsFixed(3), r.y.toStringAsFixed(3)]], [for (final r in v['five'] as List) [r[0], n(r[1]).toStringAsFixed(3), n(r[2]).toStringAsFixed(3)]]);
      expect([for (final l in loot) [l.id, l.isl, l.x, l.y, l.b, l.seed, l.tier, l.cx, l.cy, l.trader, l.tx, l.ty, l.twin]], v['loot']);
      expect([for (final l in lava) [l.isl, l.x, l.y, l.r]], v['lava']);
      expect([for (final q in genVillages(isl, code, loot, lava)) [q.id, q.isl, q.x, q.y, q.seed, q.cult ? 1 : 0]], v['villages']);
      final (cabins, inside) = genCabins(isl, code, loot);
      expect([
        for (final c in cabins)
          [c.id, c.isl, c.x, c.y, c.w, c.h, [for (final (s, p) in c.doors) [s, p]], [for (final d in c.divs) [d.vertical ? 1 : 0, d.pos, d.a0, d.a1, d.gap]], [for (final d in c.decor) [d.kind, d.x, d.y, d.w, d.h, d.seed, d.face]], [for (final (x, y, len, rot, r) in c.segments()) [x, y, len, rot, r]]]
      ], v['cabins']);
      expect([for (final l in inside) [l.id, l.isl, l.seed, l.tier, l.cx, l.cy, l.cab, l.kind]], v['cabLoot']);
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

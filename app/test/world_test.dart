import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:islandnight/sim/shapes.dart';
import 'package:islandnight/sim/world.dart';

void run(World w, double sec) {
  for (var i = 0; i < (sec * 30).round(); i++) {
    w.tick(1 / 30);
  }
}

void main() {
  test('home is filled, seeded and the camp is clear of trees', () {
    final a = World('ABCD'), b = World('ABCD');
    expect(a.res.where((r) => r.isl == 0).length, inInclusiveRange(880, 540 + 336 + 132)); // (what would grow in a cabin is left out)
    expect(a.res.length, greaterThan(10000)); // and the other islands
    for (var i = 0; i < a.res.length; i++) {
      expect([a.res[i].x, a.res[i].kind], [b.res[i].x, b.res[i].kind]);
    }
    expect(a.res.where((r) => r.kind.woody && hypot(r.x, r.y) < campR(fireMax) + 30), isEmpty);
    expect(a.res.where((r) => r.isl == 0 && r.kind == ResKind.pine && !inSnow(r.x, r.y)), isEmpty);
    expect(a.res.where((r) => r.isl == 0 && r.kind == ResKind.bush && inSnow(r.x, r.y)), isEmpty);
  });
  test('walks at 150 px a second and runs faster until winded', () {
    final w = World('ABCD'), p = w.addPlayer();
    w.fuel = 0;
    for (final r in w.res) {
      r.hp = 0;
      r.regrow = 1e9;
    }
    p.x = 0;
    p.y = 1000;
    p.input.dx = 1;
    run(w, 1);
    expect(p.x, closeTo(150, 1));
    p.input.run = 1;
    run(w, 1);
    expect(p.x, closeTo(150 + 255, 2));
    run(w, 11.7);
    expect(p.tired, isTrue);
  });
  test('stays on the island', () {
    final w = World('ABCD'), p = w.addPlayer();
    p.x = 3500;
    p.y = 0;
    p.input.dx = 1;
    run(w, 20);
    expect(hypot(p.x, p.y), lessThanOrEqualTo(homeR - 29));
  });
  test('chopping a tree takes 4 hits; the wood is picked up and feeds the fire', () {
    final w = World('ABCD'), p = w.addPlayer(), t = w.res.firstWhere((r) => r.kind == ResKind.tree);
    p.x = t.x + 34;
    p.y = t.y;
    for (final r in w.res) {
      if (r != t) {
        r.hp = 0;
        r.regrow = 1e9;
      }
    }
    expect(w.actLabel(p), 'CHOP');
    p.input.act = true;
    run(w, 2.1);
    expect(w.events.whereType<HitEv>().length, 3);
    expect(w.events.whereType<BreakEv>().length, 1);
    p.input.act = false;
    run(w, 1.2);
    expect(w.drops.where((d) => d.kind == DropKind.wood).length + p.bag[DropKind.wood]!, 6); // 5 x 1.25, rounded
    for (final d in [...w.drops]) {
      p.x = d.x;
      p.y = d.y;
      w.tick(1 / 30);
    }
    expect(p.bag[DropKind.wood], 6);
    p.x = 60;
    p.y = 0;
    w.fuel = 50;
    p.input.act = true;
    w.tick(1 / 30);
    expect(w.fuel, closeTo(125, 1));
    expect(p.bag[DropKind.wood], 1);
  });
  test('stone levels a full fire up', () {
    final w = World('ABCD'), p = w.addPlayer();
    p.x = 60;
    p.y = 0;
    p.bag[DropKind.stone] = 10;
    p.input.act = true;
    w.tick(1 / 30);
    expect([w.fireLvl, p.bag[DropKind.stone]], [2, 0]);
  });
  test('broken things grow back, but not inside the camp', () {
    final w = World('ABCD'), far = w.res.firstWhere((r) => hypot(r.x, r.y) > 1000);
    final near = w.res.firstWhere((r) => r.kind == ResKind.rock && hypot(r.x, r.y) < campR(fireMax));
    w.fireLvl = fireMax; // the biggest camp, so this rock is certainly inside it
    for (final r in [far, near]) {
      r.hp = 0;
      r.regrow = 1;
    }
    run(w, 2);
    expect(far.hp, far.kind.hp);
    expect(near.hp, 0);
  });
  test('day, dusk, night, next day; the fire burns down', () {
    final w = World('ABCD');
    expect(w.phase, 0);
    run(w, 91);
    expect(w.phase, 1);
    run(w, 30);
    expect(w.phase, 2);
    expect(w.fuel, lessThan(150));
    run(w, 60);
    expect([w.phase, w.night], [0, 2]);
  });
  test('a full stack stays on the floor', () {
    final w = World('ABCD'), p = w.addPlayer();
    p.bag[DropKind.wood] = bagMax;
    w.drops.add(Drop(9, DropKind.wood, p.x, p.y));
    w.tick(1 / 30);
    expect(w.drops.where((d) => d.kind == DropKind.wood).length, 1);
  });
  test('the rules are fast enough (an hour of play with 8 players)', () {
    final w = World('ABCD'), rnd = math.Random(1);
    for (var i = 0; i < 8; i++) {
      w.addPlayer().input.act = true;
    }
    final s = Stopwatch()..start();
    for (var i = 0; i < 108000; i++) {
      if (i % 60 == 0) {
        for (final p in w.players) {
          p.input.dx = rnd.nextDouble() * 2 - 1;
          p.input.dy = rnd.nextDouble() * 2 - 1;
        }
      }
      for (final p in w.players) {
        p.hp = p.maxHp; // nobody dies here
      }
      w.tick(1 / 30);
      w.events.clear();
    }
    // ignore: avoid_print
    print('average tick ${(s.elapsedMicroseconds / 108000).toStringAsFixed(1)} microseconds (33000 available)');
    expect(s.elapsedMicroseconds / 108000, lessThan(3000));
  });
}

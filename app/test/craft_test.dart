import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:islandnight/sim/shapes.dart';
import 'package:islandnight/sim/world.dart';

void run(World w, double sec) {
  for (var i = 0; i < (sec * 30).round(); i++) {
    w.tick(1 / 30);
  }
}

Recipe rec(String id) => recipes.firstWhere((r) => r.id == id);

(World, Player) start({bool bench = true, bool rich = true, String cls = 'forester'}) {
  final w = World('ABCD'), p = w.addPlayer(classById(cls));
  for (final r in w.res) {
    r.hp = 0;
    r.regrow = 1e9;
  }
  w.fireLvl = 3;
  p.x = 0;
  p.y = 120;
  p.facing = math.pi / 2;
  if (rich) {
    for (final k in [DropKind.wood, DropKind.stone, DropKind.food, DropKind.meat, DropKind.scrap]) {
      p.bag[k] = bagMax;
    }
  }
  if (bench) w.structs.add(Struct(900, StructKind.bench, -150, 0));
  return (w, p);
}

Struct wall(World w, double x, double y, {double hp = 150, StructKind k = StructKind.wall}) {
  final s = Struct(1000 + w.structs.length, k, x, y, hp: hp);
  w.structs.add(s);
  return s;
}

void main() {
  test('nothing can be made before there is a bench, and only in camp', () {
    final (w, p) = start(bench: false);
    expect(w.craft(p, rec('axe')).ok, isFalse);
    expect(w.craft(p, rec('bench')).ok, isTrue);
    expect([p.bag[DropKind.wood], p.bag[DropKind.stone]], [bagMax - 10, bagMax - 5]);
    expect(w.craft(p, rec('axe')).ok, isTrue);
    expect(w.craft(p, rec('axe')).ok, isFalse); // already have one
    p.y = 2000;
    expect(w.craft(p, rec('pick')).ok, isFalse);
  });
  test('materials have to be there: the bag first, then the chest', () {
    final (w, p) = start(rich: false);
    expect(w.craft(p, rec('axe')).ok, isFalse);
    final c = wall(w, 150, 0, k: StructKind.chest)..items[DropKind.wood] = 2..items[DropKind.stone] = 9;
    p.bag[DropKind.wood] = 1;
    expect(w.craft(p, rec('axe')).ok, isTrue);
    expect([p.bag[DropKind.wood], c.items[DropKind.wood], c.items[DropKind.stone]], [0, 0, 5]);
  });
  test('where things may go', () {
    final (w, p) = start();
    expect(w.craft(p, rec('spike')).ok, isFalse); // no scrap seen yet
    w.scrapFound = true;
    expect(w.craft(p, rec('pot')).ok, isTrue);
    expect(w.craft(p, rec('smelter')).ok, isFalse); // on top of the pot
    expect(w.craft(p, rec('pot')).ok, isFalse); // one is enough
    p.x = 0;
    p.y = 60;
    p.facing = -math.pi / 2;
    expect(w.craft(p, rec('wall')).ok, isFalse); // in the fire
    p.facing = 0;
    p.x = 100;
    p.y = -100;
    expect(w.craft(p, rec('wall')).ok, isTrue);
  });
  test('better tools need fewer hits', () {
    int hits(String gear, ResKind k) {
      final (w, p) = start();
      if (gear.isNotEmpty) p.gear.add(gear);
      final r = w.res.firstWhere((r) => r.kind == k && hypot(r.x, r.y) > 900);
      r.hp = k.hp;
      p.x = r.x + 34;
      p.y = r.y;
      p.input.act = true;
      run(w, 4);
      return w.events.whereType<HitEv>().length + w.events.whereType<BreakEv>().length;
    }

    expect([hits('', ResKind.tree), hits('axe', ResKind.tree), hits('', ResKind.rock), hits('pick', ResKind.rock)], [4, 3, 3, 2]);
  });
  test('the spear reaches further, straight ahead, and hurts more', () {
    final (w, p) = start();
    p.x = 1500;
    p.y = 0;
    p.gear.add('spear');
    final a = Mob(5000, MobKind.alien, 1585, 0, 30);
    w.mobs.add(a);
    w.clock = 130;
    p.input
      ..hit = true
      ..aiming = true
      ..aim = 0;
    w.tick(1 / 30);
    expect(a.hp, 14);
  });
  test('walls are solid, gates open', () {
    final (w, p) = start();
    final g = wall(w, 200, 0, k: StructKind.gate);
    w.structs.last;
    g.open = false;
    p.x = 200;
    p.y = 60;
    p.input.dy = -1;
    run(w, 1);
    expect(p.y, greaterThan(20));
    expect(w.actLabel(p), 'OPEN');
    p.input.act = true;
    run(w, .1);
    expect(g.open, isTrue);
    p.input.act = false;
    run(w, 1);
    expect(p.y, lessThan(0));
  });
  test('holding ACT opens a station once', () {
    final (w, p) = start();
    p.x = -100;
    p.y = 0;
    p.input.act = true;
    run(w, 2);
    expect(w.events.whereType<OpenEv>().length, 1);
  });
  test('walled in: they break the wall before they reach you', () {
    final (w, p) = start();
    w.fuel = 0;
    w.clock = 121;
    p.x = 1500;
    p.y = 0;
    for (var i = 0; i < 12; i++) {
      wall(w, 1500 + math.cos(i / 12 * tau) * 80, math.sin(i / 12 * tau) * 80);
    }
    final a = Mob(5000, MobKind.alien, 1800, 0, 1000, speed: 90, dmg: 30, reach: 28);
    w.mobs
      ..clear()
      ..add(a);
    double least() => w.structs.where((s) => s.kind == StructKind.wall).fold(9999.0, (m, s) => math.min(m, s.hp));
    var t = 0.0;
    while (least() >= 150 && t < 20) {
      run(w, .5);
      w.mobs.removeWhere((m) => m != a);
      t += .5;
    }
    expect(least(), lessThan(150));
    expect(p.hp, p.maxHp);
    while (p.hp >= p.maxHp && t < 50) {
      run(w, .5);
      w.mobs.removeWhere((m) => m != a);
      t += .5;
    }
    expect(p.hp, lessThan(p.maxHp));
    expect(w.structs.where((s) => s.kind == StructKind.wall).length, lessThan(12));
  });
  test('they walk round a wall with an open side', () {
    final (w, p) = start();
    w.fuel = 0;
    w.clock = 121;
    p.x = 1500;
    p.y = 0;
    for (var i = -3; i <= 3; i++) {
      wall(w, 1580, i * 40);
    }
    final a = Mob(5000, MobKind.alien, 1700, 0, 1000, speed: 90, dmg: 10, reach: 28);
    w.mobs
      ..clear()
      ..add(a);
    for (var i = 0; i < 20 && p.hp >= p.maxHp; i++) {
      run(w, .5);
      w.mobs.removeWhere((m) => m != a);
    }
    expect(p.hp, lessThan(p.maxHp));
    expect(w.structs.where((s) => s.kind == StructKind.wall).length, 7);
  });
  test('spikes hurt what runs over them and wear out', () {
    final (w, _) = start();
    w.clock = 121;
    final s = wall(w, 1500, 0, hp: 6, k: StructKind.spike), a = Mob(5000, MobKind.alien, 1500, 0, 100);
    w.mobs.add(a);
    run(w, .3);
    expect([a.hp, s.hp], [90, 3]);
    run(w, .6);
    expect(w.structs.contains(s), isFalse);
  });
  test('the Charger gets stuck in a trap', () {
    final (w, p) = start();
    w.clock = 121;
    p.x = 1500;
    p.y = 0;
    p.slots.add(DropKind.trap);
    expect(w.useSlot(p, 0).ok, isTrue);
    expect(p.slots, isEmpty);
    p.x = 1400;
    final c = Mob(5000, MobKind.charger, 1510, 0, 1, speed: 200, dmg: 25, reach: 50);
    w.mobs.add(c);
    run(w, 2);
    expect(c.x, 1510);
    expect(w.structs.where((s) => s.kind == StructKind.trap), isEmpty);
  });
  test('smelting: 5 rocks, 10 seconds, 1 scrap that unlocks metal', () {
    final (w, p) = start();
    final s = wall(w, 150, 0, k: StructKind.smelter);
    p.x = 150;
    p.y = 70;
    expect(w.smelt(p, s, 9).ok, isTrue);
    expect([s.queue, p.bag[DropKind.stone]], [5, bagMax - 25]);
    p.bag[DropKind.scrap] = 0;
    run(w, 11);
    expect(s.queue, 4);
    expect(p.bag[DropKind.scrap]! + w.drops.where((d) => d.kind == DropKind.scrap).length, 1);
    for (final d in [...w.drops]) {
      p.x = d.x;
      p.y = d.y;
      w.tick(1 / 30);
    }
    expect(w.scrapFound, isTrue);
  });
  test('cooking, eating and full slots', () {
    final (w, p) = start();
    final s = wall(w, 150, 0, k: StructKind.pot);
    p.x = 150;
    p.y = 60;
    expect(w.cook(p, s, DropKind.steak).ok, isTrue);
    expect([p.bag[DropKind.food], p.bag[DropKind.meat]], [bagMax - 2, bagMax - 2]);
    run(w, .6);
    for (final d in [...w.drops.where((d) => d.kind != DropKind.gas)]) {
      p.x = d.x;
      p.y = d.y;
      w.tick(1 / 30);
    }
    expect(p.slots, [DropKind.steak]);
    p.hp = 10;
    w.useSlot(p, 0);
    expect(p.hp, 90);
    p.slots.addAll([DropKind.tea, DropKind.juice, DropKind.juice]);
    w.drops.add(Drop(7000, DropKind.juice, p.x, p.y));
    w.tick(1 / 30);
    expect(w.drops.where((d) => d.kind != DropKind.gas).length, 1); // no room
    w.useSlot(p, 0);
    expect(p.tea, 60);
    w.tick(1 / 30);
    expect(p.slots.length, 3);
  });
  test('dismantling gives everything back', () {
    final (w, p) = start(rich: false);
    final s = wall(w, 150, 0, k: StructKind.chest)..items[DropKind.food] = 30;
    p.x = 150;
    p.y = 60;
    expect(w.dismantle(p, s).ok, isTrue);
    run(w, 1);
    expect(p.bag[DropKind.food]! + w.drops.where((d) => d.kind == DropKind.food).length, 30);
    expect(p.bag[DropKind.wood]! + w.drops.where((d) => d.kind == DropKind.wood).length, 15);
  });
  test('the 20 classes differ', () {
    expect(classes.length, 20);
    expect(classes.map((c) => c.id).toSet().length, 20);
    expect(classes.where((c) => c.price == 0).length, 4);
    final (w, p) = start(cls: 'medic');
    p.x = p.y = 1000; // the camp heals too
    p.hp = 50;
    run(w, 10);
    expect(p.hp, closeTo(80, .5));
    final (w2, p2) = start(cls: 'scout');
    w2.fuel = 0;
    p2.x = 1000;
    p2.y = 1000;
    p2.input.dx = 1;
    run(w2, 1);
    expect(p2.x, closeTo(1190, 1));
  });
  test('levels, diamonds and the payout', () {
    expect([levelOf(0), levelOf(16), levelOf(64), levelOf(1 << 30)], [1, 2, 3, 99]);
    expect([staMax(1), staMax(99)], [200, 1000]);
    expect([runPayout(0), runPayout(20), runPayout(21)], [0, 20, 22]);
    final (w, p) = start(cls: 'forester');
    run(w, 181);
    expect(w.events.whereType<LevelEv>().length, 1); // 40 for the first night
    w.night = 6;
    w.hurt(p, 9999);
    w.tick(1 / 30);
    expect(p.gems['days'], 5);
  });
  test('60 walls and a late night stay cheap to work out', () {
    final (w, p) = start();
    p.x = 1500;
    p.y = 0;
    w.fuel = 0;
    for (var i = 0; i < 60; i++) {
      wall(w, 1500 + math.cos(i / 60 * tau) * 350, math.sin(i / 60 * tau) * 350, hp: 1e9);
    }
    w.night = 25;
    w.clock = 121;
    final s = Stopwatch()..start();
    run(w, 50);
    // ignore: avoid_print
    print('average tick ${(s.elapsedMicroseconds / 1500).round()} microseconds');
    expect(s.elapsedMicroseconds / 1500, lessThan(4000));
  });
}

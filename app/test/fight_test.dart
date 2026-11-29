import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:islandnight/game/synth.dart';
import 'package:islandnight/sim/shapes.dart';
import 'package:islandnight/sim/world.dart';

void run(World w, double sec) {
  for (var i = 0; i < (sec * 30).round(); i++) {
    w.tick(1 / 30);
  }
}

Mob put(World w, MobKind k, double x, double y, {double hp = 30, double speed = 70, double dmg = 10, double reach = 28}) {
  final m = Mob(5000 + w.mobs.length, k, x, y, hp, speed: speed, dmg: dmg, reach: reach);
  w.mobs.add(m);
  return m;
}

void main() {
  test('animals fill their own ground', () {
    final w = World('ABCD')..addPlayer();
    run(w, 1);
    int n(MobKind k) => w.mobs.where((m) => m.kind == k).length;
    expect([n(MobKind.wolf), n(MobKind.boar)], [10, 8]);
    expect(n(MobKind.rabbit), greaterThan(16)); // a boar or a wolf may have caught one already
    expect(n(MobKind.penguin), greaterThan(4));
    run(w, 60);
    for (final m in w.mobs) {
      if (m.kind == MobKind.wolf) expect(inSnow(m.x, m.y), isTrue);
      expect(hypot(m.x, m.y), lessThan(homeR));
    }
  });
  test('three hits kill an alien; it is counted and dies once', () {
    final w = World('ABCD'), p = w.addPlayer();
    w.clock = 130;
    p.x = 1500;
    p.y = 0;
    final a = put(w, MobKind.alien, 1530, 0, dmg: 0);
    p.input.hit = true;
    run(w, .1);
    expect(a.hp, 20);
    expect(a.x, greaterThan(1540)); // knocked back
    run(w, 3);
    expect(w.kills[MobKind.alien], 1);
    expect(w.events.whereType<DeadEv>().where((e) => e.mob == a).length, 1);
    expect(p.sta, p.staMost); // attacking is free
  });
  test('aiming only hits what is in front', () {
    final w = World('ABCD'), p = w.addPlayer();
    w.clock = 130;
    p.x = 1500;
    p.y = 0;
    final a = put(w, MobKind.alien, 1530, 0, speed: 0, dmg: 0);
    p.input
      ..hit = true
      ..aiming = true
      ..aim = math.pi;
    run(w, 1);
    expect(a.hp, 30);
  });
  test('firelight keeps aliens out and the dawn burns them', () {
    final w = World('ABCD'), p = w.addPlayer();
    w.clock = 122;
    run(w, 50);
    final aliens = w.mobs.where((m) => m.kind == MobKind.alien).toList();
    expect(aliens, isNotEmpty);
    for (final a in aliens) {
      expect(hypot(a.x, a.y), greaterThanOrEqualTo(campR(1) - 1));
    }
    expect(p.hp, p.maxHp);
    run(w, 20);
    expect(w.mobs.where((m) => m.kind.night), isEmpty);
  });
  test('in the dark they kill you and the run ends', () {
    final w = World('ABCD'), p = w.addPlayer();
    w.fuel = 0;
    w.clock = 121;
    run(w, 58);
    expect(p.down, isTrue);
    expect(w.over, isTrue);
  });
  test('wolves chase, bite and give up', () {
    final w = World('ABCD'), p = w.addPlayer();
    run(w, .1);
    final wolf = w.mobs.firstWhere((m) => m.kind == MobKind.wolf);
    w.mobs.removeWhere((m) => m != wolf);
    p.x = wolf.x + 150;
    p.y = wolf.y;
    run(w, 4);
    expect(wolf.state, 1);
    expect(p.hp, lessThan(p.maxHp));
    p.x = p.y = 0;
    run(w, .2);
    expect(wolf.state, 2);
  });
  test('the Charger comes on night 4, cannot be hurt and throws you', () {
    final w = World('ABCD'), p = w.addPlayer();
    w.night = 4;
    w.clock = 121;
    run(w, .1);
    expect(w.mobs.where((m) => m.kind == MobKind.charger).length, 1);
    w.mobs.removeWhere((m) => m.kind != MobKind.charger);
    final c = w.mobs.single..x = 1540..y = 0;
    p.x = 1500;
    p.y = 0;
    p.input.hit = true;
    run(w, .5);
    expect(c.hp, 1);
    expect(p.hp, 75);
    expect((p.x - 1500).abs() + p.y.abs(), greaterThan(60));
  });
  test('villagers raid every fifth night and archers shoot', () {
    final w = World('ABCD'), p = w.addPlayer();
    w.night = 5;
    w.clock = 121;
    p.x = 1500;
    run(w, .1);
    expect(w.mobs.where((m) => m.kind.raider).length, 3);
    w.mobs.removeWhere((m) => m.kind != MobKind.archer);
    w.mobs.single
      ..x = 1300
      ..y = 0;
    run(w, 2);
    expect(p.hp, lessThan(p.maxHp));
  });
  test("a lucky rabbit's foot goes in the bag, not in a slot", () {
    final w = World('FOOT'), p = w.addPlayer(classes.first);
    p.slots.addAll([DropKind.juice, DropKind.juice, DropKind.juice]); // even with no slot free
    w.drops.add(Drop(901, DropKind.foot, p.x, p.y));
    w.tick(1 / 30);
    expect([p.bag[DropKind.foot], p.slots.length, w.drops.any((d) => d.id == 901)], [1, 3, false]);
  });
  test('rabbits run away and leave meat', () {
    final w = World('ABCD'), p = w.addPlayer();
    run(w, .1);
    w.mobs.clear();
    p.x = 1000;
    p.y = 1000;
    final b = put(w, MobKind.rabbit, 1100, 1000, hp: 1);
    run(w, 2);
    expect(hypot(b.x - p.x, b.y - p.y), greaterThan(200));
    p.x = b.x - 30;
    p.y = b.y;
    p.input.hit = true;
    run(w, 2);
    expect(p.bag[DropKind.meat]! + w.drops.where((d) => d.kind == DropKind.meat).length, greaterThan(0));
    expect(w.kills[MobKind.rabbit], 1);
  });
  test('a late night stays cheap to work out', () {
    final w = World('ABCD')..addPlayer();
    w.night = 25;
    w.clock = 121;
    final s = Stopwatch()..start();
    run(w, 50);
    expect(s.elapsedMicroseconds / 1500, lessThan(1500));
  });
  test('every sound has something in it and does not clip', () {
    final s = renderSounds();
    expect(s.length, greaterThan(25));
    for (final e in s.entries) {
      final d = e.value.buffer.asInt16List(44);
      var peak = 0, jump = (d.last - d.first).abs();
      for (final v in d) {
        peak = math.max(peak, v.abs());
      }
      expect(peak, inInclusiveRange(500, 32767), reason: e.key);
      if (e.key.startsWith('loop_')) expect(jump, lessThan(9000), reason: e.key);
    }
  });
}

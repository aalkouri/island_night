import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:islandnight/game/map_view.dart';
import 'package:islandnight/sim/shapes.dart';
import 'package:islandnight/sim/world.dart';

void run(World w, double sec) {
  for (var i = 0; i < (sec * 30).round(); i++) {
    w.tick(1 / 30);
  }
}

(World, Player) camp() {
  final w = World('ABCD'), p = w.addPlayer(classById('forester'));
  for (final r in w.res) {
    r.hp = 0;
    r.regrow = 1e9;
  }
  w.scrapFound = true;
  w.structs.add(Struct(9001, StructKind.bench, -110, -60));
  return (w, p);
}

Recipe recipe(String id) => recipes.firstWhere((r) => r.id == id);

void main() {
  test('gas canisters stand on the floor of some cabins, and one fills a fire', () {
    final (w, p) = camp();
    final gas = w.drops.where((d) => d.kind == DropKind.gas).toList();
    expect(gas.length, greaterThan(2));
    expect(gas.every((d) => w.cabinAt(d.x, d.y) != null), isTrue);
    p
      ..x = gas.first.x + 10
      ..y = gas.first.y
      ..isl = -1;
    run(w, .2);
    expect([p.slots, p.bag[DropKind.gas]], [[DropKind.gas], 0]);
    expect(w.useSlot(p, 0).ok, isFalse); // no fire here
    p
      ..x = 60
      ..y = 0
      ..isl = 0;
    w.fuel = 5;
    expect(w.useSlot(p, 0).ok, isTrue);
    expect([w.fuel, p.slots], [fuelMax(1), <DropKind>[]]);
    // burning a quarter slower, for two minutes
    final before = w.fuel;
    run(w, 10);
    expect(before - w.fuel, closeTo(.4 * 10 * .75 * p.cls.burn, .05));
    final m = jsonDecode(jsonEncode(w.save())) as Map<String, dynamic>, again = World('ABCD')..restore(m);
    expect(again.fires.first.gas, closeTo(110, .5));
    expect(again.drops.where((d) => d.kind == DropKind.gas).length, gas.length - 1); // not back on its floor
  });

  test('turrets: what they cost, what they shoot, and that they can be broken', () {
    final (w, p) = camp();
    p
      ..x = 60
      ..y = 100
      ..facing = 0
      ..isl = 0;
    p.bag.addAll({DropKind.wood: 99, DropKind.stone: 99, DropKind.scrap: 99});
    final r = recipe('flameturret');
    expect(w.craft(p, r).ok, isFalse); // no canister
    p.slots.add(DropKind.gas);
    expect(w.craft(p, r).msg, 'Flamethrower Turret placed.');
    expect([p.slots, p.bag[DropKind.scrap]], [<DropKind>[], 84]);
    final s = w.structs.last;
    Mob alien(double dx) {
      final m = Mob(5000 + w.mobs.length, MobKind.alien, s.x + dx, s.y, 100);
      w.mobs.add(m);
      return m;
    }

    final near = alien(100);
    run(w, .5);
    expect(near.hp, lessThan(near.maxHp));
    w.mobs.clear();
    p.facing = 3.14159 / 2;
    expect(w.craft(p, recipe('gunturret')).msg, 'Gun Turret placed.');
    final far = alien(330);
    run(w, 1);
    expect(far.hp, lessThan(far.maxHp));
    expect(w.craft(p, recipe('gunturret')).ok, isFalse); // in the way
    expect(s.blocks, isTrue);
  });

  test('a satellite dish costs a fortune and fills in the map', () {
    final (w, p) = camp();
    p
      ..x = 60
      ..y = 100
      ..facing = 0
      ..isl = 0;
    p.bag.addAll({DropKind.wood: 99, DropKind.stone: 99, DropKind.scrap: 99, DropKind.gold: 30});
    expect(w.craft(p, recipe('dish')).ok, isFalse);
    final chest = Struct(9002, StructKind.chest, 110, -60);
    w.structs.add(chest);
    chest.items.addAll({DropKind.wood: 100, DropKind.stone: 100, DropKind.scrap: 100});
    w.events.clear();
    expect(w.craft(p, recipe('dish')).msg, 'Satellite Dish placed.');
    final d = w.events.whereType<DishEv>().single;
    expect([p.bag[DropKind.gold], p.bag[DropKind.wood], chest.items[DropKind.wood]], [0, 0, 79]);
    final seen = Explored();
    expect(seen.has(9000, 0), isFalse);
    seen.areas.add((d.x, d.y, dishR));
    expect([seen.has(9000, 0), seen.has(0, -14000), seen.has(0, 16000)], [true, true, false]);
    expect(hypot(d.x, d.y), lessThan(400));
  });
}

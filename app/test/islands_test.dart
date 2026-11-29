import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:islandnight/sim/shapes.dart';
import 'package:islandnight/sim/world.dart';

void run(World w, double sec) {
  for (var i = 0; i < (sec * 30).round(); i++) {
    w.tick(1 / 30);
  }
}

void clear(World w) {
  for (final r in w.res) {
    r.hp = 0;
    r.regrow = 1e9;
  }
}

(World, Player) start([String cls = 'forester', String code = 'ABCD']) {
  final w = World(code);
  return (w, w.addPlayer(classById(cls)));
}

void put(Player p, double x, double y) {
  p.x = x;
  p.y = y;
  p.isl = -1;
}

(World, Player, Boat) afloat() {
  final (w, p) = start();
  var x = 0.0, y = 0.0;
  for (var a = 0.0; w.nearestShore(x, y).$2 < 900 || !w.isWater(x, y); a += .1) {
    x = math.cos(a) * (4500 + a * 200);
    y = math.sin(a) * (4500 + a * 200);
  }
  final b = Boat(800, DropKind.boat, x, y, 0);
  w.boats.add(b);
  b.riders.add(p.id);
  p.boat = b;
  return (w, p, b);
}

void main() {
  test('outer islands fill with their own animals when someone comes, and empty again', () {
    final seen = <MobKind>{};
    for (final code in ['ABCD', 'WXYZ', 'QRST']) {
      final (w, p) = start('forester', code);
      for (final b in ['s', 'd', 'l', 'm']) {
        final i = w.islands.lastIndexWhere((s) => s.b == b);
        if (i < 1) continue;
        final s = w.islands[i];
        put(p, s.x, s.y);
        p.hp = 1e9;
        run(w, 2);
        seen.addAll(w.mobs.where((m) => m.isl == i).map((m) => m.kind));
        run(w, 20);
        for (final m in w.mobs.where((m) => m.isl == i && !m.kind.night && !m.kind.raider)) {
          expect(inIsland(s, m.x, m.y), isTrue, reason: '${m.kind}');
          if (m.kind != MobKind.vulture) expect(biomeAt(s, m.x, m.y), m.kind.biome, reason: '${m.kind}');
        }
      }
      put(p, 0, 100);
      run(w, 2);
      expect(w.mobs.where((m) => hypot(w.islands[m.isl].x, w.islands[m.isl].y) > 14000 && m.kind.animal), isEmpty);
    }
    expect(seen, containsAll([MobKind.rabbit, MobKind.penguin, MobKind.scorpion, MobKind.salamander, MobKind.vulture, MobKind.boar, MobKind.golem, MobKind.imp, MobKind.alpha]));
  });
  test('you stay on the island you are on', () {
    final (w, p) = start();
    final s = w.islands[1];
    put(p, s.x, s.y);
    clear(w);
    p.hp = 1e9;
    p.input.dx = 1;
    run(w, 60);
    expect(p.isl, 1);
    expect(inIsland(s, p.x, p.y, 25), isTrue);
    expect(inIsland(s, p.x, p.y, 60), isFalse);
  });
  test('a boat: made, put in the water, sailed to another island, left', () {
    final (w, p) = start();
    clear(w);
    w.scrapFound = true;
    w.structs.add(Struct(900, StructKind.bench, -100, 0));
    p.bag[DropKind.wood] = 30;
    p.bag[DropKind.scrap] = 4;
    expect(w.craft(p, recipes.firstWhere((r) => r.id == 'boat')).ok, isTrue);
    expect(p.slots, [DropKind.boat]);
    expect(w.useSlot(p, 0).ok, isFalse); // not on land
    final s = w.islands[1], a = math.atan2(s.y, s.x);
    put(p, math.cos(a) * (homeR - 32), math.sin(a) * (homeR - 32));
    p.facing = a;
    expect(w.useSlot(p, 0).ok, isTrue);
    expect([p.slots.length, w.boats.length], [0, 1]);
    run(w, .1);
    expect(w.actLabel(p), 'BOARD');
    p.input.act = true;
    run(w, .1);
    expect(p.boat, w.boats.single);
    p.input.act = false;
    run(w, .1);
    p.input
      ..dx = math.cos(a)
      ..dy = math.sin(a);
    for (var i = 0; i < 30 * 60 && (w.nearestShore(p.x, p.y).$1 != s || w.nearestShore(p.x, p.y).$2 > 60); i++) {
      w.tick(1 / 30);
      w.sharks.clear();
    }
    p.input
      ..dx = 0
      ..dy = 0
      ..act = true;
    run(w, .1);
    expect(p.boat, isNull);
    expect(p.isl, 1);
    expect(w.boats.single.life, lessThan(900));
  });
  test('a shark bites the boat; a worn out boat sinks', () {
    final (w, p, b) = afloat();
    run(w, .1);
    w.sharks.add(Shark(801, b.x + 100, b.y, 0, b));
    run(w, 8);
    expect(w.events.whereType<BiteEv>(), isNotEmpty);
    expect(b.life, lessThan(700));
    b.life = .01;
    run(w, .2);
    expect([p.down, w.over, w.boats.length], [true, true, 0]);
  });
  test('a shark is 30% slower for a second after it bites', () {
    final (w, _, b) = afloat();
    run(w, .1);
    final s = Shark(801, b.x + 60, b.y, 0, b)..cd = 0;
    w.sharks.add(s);
    run(w, .04);
    expect(w.events.whereType<BiteEv>(), isNotEmpty);
    double swim(double t) {
      s.x = b.x + 400;
      s.y = b.y;
      run(w, t);
      return 400 - (s.x - b.x);
    }

    final hurt = swim(.5);
    run(w, .6);
    expect(hurt / swim(.5), closeTo(.7, .05));
  });
  test('at sea no land creature comes after you, and a night storm wears the boat', () {
    final (w, p, b) = afloat();
    w.clock = 121;
    for (var i = 0; i < 300; i++) {
      w.tick(1 / 30);
      w.sharks.clear();
    }
    expect(b.storm, isTrue);
    expect(b.life, lessThan(900 - 70));
    expect(p.hp, p.maxHp);
  });
  test('a campfire on another island protects, feeds and lets you build', () {
    final (w, p) = start();
    final s = w.islands[1];
    p.slots.add(DropKind.campfire);
    expect(w.useSlot(p, 0).ok, isFalse); // not at home
    var ok = false;
    for (var k = 0; k < 400 && !ok; k++) {
      put(p, s.x + (k % 20 - 10) * 60, s.y + (k ~/ 20 - 10) * 60);
      ok = w.useSlot(p, 0).ok;
    }
    expect(ok, isTrue);
    clear(w);
    final f = w.fires.last;
    expect([f.isl, f.fuel, w.fires.length], [1, 120, 2]);
    p.bag[DropKind.wood] = 60;
    p.bag[DropKind.stone] = 60;
    p.facing = 0;
    p.x = f.x + 80;
    expect(w.craft(p, recipes.firstWhere((r) => r.id == 'bench')).ok, isTrue);
    p.x = f.x - 60;
    f.fuel = 50;
    expect(w.actLabel(p), 'REFUEL');
    p.input.act = true;
    w.tick(1 / 30);
    expect(f.fuel, closeTo(125, 1));
    p.input.act = false;
    w.clock = 121;
    p.hp = 60;
    run(w, 40);
    final aliens = w.mobs.where((m) => m.kind.night && m.isl == 1);
    expect(aliens, isNotEmpty);
    for (final m in aliens) {
      expect(hypot(m.x - f.x, m.y - f.y), greaterThanOrEqualTo(f.ring - 1));
    }
    expect(p.hp, greaterThan(95)); // rests and heals
  });
  test('chests, traders and their twins', () {
    final (w, p) = start();
    expect(w.loot.where((l) => l.trader > 0).length, 10);
    final c = w.loot.firstWhere((l) => l.tier == 3);
    clear(w);
    put(p, c.cx + 20, c.cy);
    run(w, .1);
    expect(w.actLabel(p), 'OPEN');
    p.input.act = true;
    w.tick(1 / 30);
    expect(c.open, isTrue);
    expect(p.bag[DropKind.scrap]!, inInclusiveRange(9, 14));
    expect(p.bag[DropKind.gold]!, inInclusiveRange(3, 5));
    p.input.act = false;
    p.bag[DropKind.ammoP] = p.bag[DropKind.ammoR] = 0; // (the chest may have held some)
    final l = w.loot.firstWhere((l) => l.trader == 3);
    put(p, l.tx + 20, l.ty);
    run(w, 1);
    expect(w.loot.where((l) => l.trader == 3).length, 1);
    p.bag[DropKind.scrap] = 12;
    Offer o(String id) => w.offers(p, l).firstWhere((o) => o.id == id);
    expect(w.trade(p, l, o('pistol')).ok, isTrue);
    expect([p.bag[DropKind.scrap], p.mag[Gun.pistol], p.bag[DropKind.ammoP], p.gun], [2, 6, 18, Gun.pistol]);
    expect(w.trade(p, l, o('pistol')).ok, isFalse);
    expect(w.trade(p, l, o('rifle')).ok, isFalse);
    p.x += 500;
    expect(w.trade(p, l, o('ammoP')).ok, isFalse);
  });
  test("Rabbit Boots: two lucky rabbit's feet, and you run faster", () {
    final (w, p) = start();
    clear(w);
    put(p, 1500, 0);
    double ran() {
      final x = p.x;
      p.input
        ..dx = 1
        ..run = 1;
      p.sta = p.staMost;
      p.y = 0;
      run(w, 1);
      p.input.dx = p.input.run = 0;
      return p.x - x;
    }

    w.res.clear();
    final before = ran();
    final l = w.loot.firstWhere((l) => l.trader == 1), o = w.offers(p, l).firstWhere((o) => o.id == 'boots');
    put(p, l.tx + 20, l.ty);
    p.bag
      ..[DropKind.foot] = 2
      ..[DropKind.pelt] = 2
      ..[DropKind.scrap] = 2;
    expect(w.trade(p, l, o).ok, isTrue);
    expect([p.bag[DropKind.foot], w.hasOffer(p, o)], [0, true]);
    put(p, 1500, 0);
    expect(ran() / before, closeTo(1.25, .03));
  });
  test('a tap on AIM fires the rifle after two seconds; changing weapon calls it off', () {
    final (w, p) = start();
    clear(w);
    put(p, 1500, 0);
    run(w, .1);
    w.mobs.clear();
    p.gear.add('rifle');
    w.nextWeapon(p);
    p.mag[Gun.rifle] = 1;
    p.facing = 0;
    void tap() {
      p.input.hit = true;
      run(w, .08);
      p.input.hit = false;
    }

    tap();
    run(w, 1.8);
    expect(p.mag[Gun.rifle], 1);
    run(w, .3);
    expect(p.mag[Gun.rifle], 0);
    expect(w.bullets.single.dmg, 50);
    p.mag[Gun.rifle] = 1;
    run(w, 2);
    tap();
    w.nextWeapon(p);
    w.nextWeapon(p);
    run(w, 3);
    expect([p.gun, p.mag[Gun.rifle]], [Gun.rifle, 1]);
  });
  test('a pistol: six rounds, then it reloads', () {
    final (w, p) = start();
    clear(w);
    put(p, 1500, 0);
    run(w, .1);
    w.mobs.clear();
    p.gear.add('pistol');
    w.nextWeapon(p);
    expect(p.gun, Gun.pistol);
    p.mag[Gun.pistol] = 6;
    p.bag[DropKind.ammoP] = 4;
    p.facing = 0;
    final m = Mob(5000, MobKind.alien, 1800, 0, 100);
    w.mobs.add(m);
    w.clock = 125;
    p.hp = 1e9;
    p.input.hit = true;
    run(w, 1.9);
    expect([m.hp, p.mag[Gun.pistol]], [100, 6]); // it is aimed for two seconds first
    run(w, .55);
    expect(m.hp, 82);
    run(w, 3);
    expect(p.mag[Gun.pistol], 0);
    expect(p.reload, greaterThan(0));
    run(w, 1.7);
    expect(p.bag[DropKind.ammoP], 0);
    p.input.hit = false;
    w.nextWeapon(p);
    expect(p.gun, isNull);
  });
  test('armor, golden sashimi and lava', () {
    final (w, p) = start('forester', ['ABCD', 'WXYZ', 'QRST', 'MNPL'].firstWhere((c) => World(c).lava.isNotEmpty));
    p.gear.addAll(['ah', 'al', 'ab']);
    w.hurt(p, 20);
    expect(p.hp, closeTo(89, .01));
    p.buffs.safe = 5;
    w.hurt(p, 50);
    expect(p.hp, closeTo(89, .01));
    final l = w.lava.first;
    clear(w);
    p.buffs.safe = 0;
    put(p, l.x, l.y);
    run(w, 1);
    expect(p.hp, lessThan(83));
  });
  test('fish: a pool needs a rod; the catch is cooked into a dish', () {
    final (w, p) = start();
    put(p, homeR - 40, 0);
    run(w, .1);
    w.pools.add(Pool(700, 0, homeR + 60, 0, 2, 2, 99));
    p.input.act = true;
    w.tick(1 / 30);
    expect(w.events.whereType<FishEv>(), isEmpty);
    p.input.act = false;
    p.gear.add('rod');
    run(w, 1);
    p.input.act = true;
    w.tick(1 / 30);
    expect(w.events.whereType<FishEv>(), isNotEmpty);
    p.input.act = false;
    run(w, 3);
    expect(w.fishDone(p, true).ok, isTrue);
    expect([p.bag[DropKind.fish2], w.pools.firstWhere((q) => q.id == 700).left], [1, 1]);
    final pot = Struct(901, StructKind.pot, p.x - 60, p.y);
    w.structs.add(pot);
    expect(w.cook(p, pot, DropKind.fishr).ok, isTrue);
    p.slots.add(DropKind.fishr);
    p.hp = 10;
    expect(w.useSlot(p, 0).ok, isTrue);
    expect(p.hp, p.maxHp);
  });
  test('every class ability works once it is unlocked, then recharges', () {
    for (final c in classes) {
      final (w, p) = start(c.id);
      final t = w.res.firstWhere((r) => r.isl == 0 && r.kind == (c.id == 'miner' ? ResKind.rock : ResKind.tree) && hypot(r.x, r.y) > 900 && hypot(r.x, r.y) < 3000);
      put(p, t.x + 40, t.y);
      run(w, .1);
      w.mobs.clear();
      w.mobs.add(Mob(5000, MobKind.alien, p.x + 20, p.y, 200));
      expect(w.useAbility(p).ok, isFalse);
      p.ability = true;
      if (c.id == 'tech') put(p, 100, 0);
      final res = w.useAbility(p);
      expect(res.ok, isTrue, reason: '${c.id}: ${res.msg}');
      expect(w.useAbility(p).ok, isFalse);
      p.hp = 1e9;
      run(w, 2);
      expect(p.abilityCd, closeTo(c.ability.cd - 2, .1), reason: c.id);
    }
  });
  test('the Ability Unlocker sells the ability of the class being played', () {
    final (w, p) = start('warden');
    final l = w.loot.firstWhere((l) => l.trader == 5);
    put(p, l.tx, l.ty);
    final o = w.offers(p, l).single;
    expect(o.name, 'Rally Cry');
    for (final k in o.cost.keys) {
      p.bag[k] = 40;
    }
    expect(w.trade(p, l, o).ok, isTrue);
    expect(p.ability, isTrue);
  });
  test('twenty minutes spread over the islands stay cheap', () {
    final (w, p) = start();
    final rnd = math.Random(1), s = Stopwatch()..start();
    for (var i = 0; i < 36000; i++) {
      if (i % 900 == 0) {
        final q = w.islands[rnd.nextInt(w.islands.length)];
        put(p, q.x, q.y);
      }
      p.hp = p.maxHp;
      w.tick(1 / 30);
      w.events.clear();
    }
    // ignore: avoid_print
    print('average tick ${(s.elapsedMicroseconds / 36000).toStringAsFixed(1)} microseconds');
    expect(s.elapsedMicroseconds / 36000, lessThan(3000));
  });
}

import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:islandnight/sim/shapes.dart';
import 'package:islandnight/sim/world.dart';

void run(World w, double sec) {
  for (var i = 0; i < (sec * 30).round(); i++) {
    w.tick(1 / 30);
  }
}

(World, Player) start([String code = 'ABCD']) {
  final w = World(code), p = w.addPlayer();
  w.clock = 20;
  return (w, p);
}

void put(Player p, double x, double y, [int isl = 0]) => p
  ..x = x
  ..y = y
  ..isl = isl;

/// A spot just outside (or inside) the middle of a door.
(double, double) at(Struct g, double out) => (g.x + (g.side == 1 ? out : g.side == 3 ? -out : 0), g.y + (g.side == 2 ? out : g.side == 0 ? -out : 0));

void main() {
  test('the map: few islands, none small, harder land farther out; an older save keeps its islands', () {
    final near = <String, int>{}, edge = <String, int>{};
    for (var q = 0; q < 200; q++) {
      final l = genBigIslands('T$q');
      expect(l.length, inInclusiveRange(7, 13));
      expect(l.every((i) => i.r >= homeR), isTrue);
      for (final b in ['l', 'dm', 'sm']) {
        expect(l.any((i) => b.contains(i.b)), isTrue, reason: 'T$q $b');
      }
      final far = l.skip(1).toList()..sort((a, b) => (hypot(a.x, a.y) - a.r).compareTo(hypot(b.x, b.y) - b.r));
      near[far.first.b] = (near[far.first.b] ?? 0) + 1;
      edge[far.last.b] = (edge[far.last.b] ?? 0) + 1;
    }
    expect((near['l'] ?? 0) + (near['d'] ?? 0), lessThan(25));
    expect(near['f']!, greaterThan(90));
    expect(edge['l']! + edge['d']!, greaterThan(100));
    final w = World('ABCD'), m = w.save();
    expect(m['map'], 3);
    expect(w.loot.where((l) => l.trader > 0).map((l) => l.trader).toSet(), {1, 2, 3, 4, 5});
    expect(World('ABCD', map: 2).islands.length, genIslands('ABCD').length);
  });
  test('cabins: nothing grows in them, walls stop you, ACT opens the door', () {
    final (w, p) = start();
    expect(w.cabins.where((c) => c.isl == 0).length, greaterThan(2));
    for (final c in w.cabins) {
      expect(w.res.any((r) => r.isl == c.isl && c.inside(r.x, r.y, 100)), isFalse);
      expect(w.loot.where((l) => l.cab == c.id && l.kind == 'chest'), isNotEmpty);
    }
    final c = w.cabins.first, g = c.gates.first;
    final (x, y) = at(g, 40);
    put(p, x, y);
    void walkIn() {
      final (ix, iy) = at(g, -60);
      final d = hypot(ix - p.x, iy - p.y);
      p.input.dx = (ix - p.x) / d;
      p.input.dy = (iy - p.y) / d;
      run(w, 1.2);
      p.input.dx = p.input.dy = 0;
    }

    walkIn();
    expect(c.inside(p.x, p.y, -15), isFalse);
    put(p, x, y);
    p.input.act = true;
    run(w, .1);
    p.input.act = false;
    expect(g.open, isTrue);
    walkIn();
    expect(c.inside(p.x, p.y, -15), isTrue);
    expect(w.fires.length, 1);
    expect(w.problem(p, recipes.firstWhere((r) => r.id == 'bench')), isNotNull); // no building in here
  });
  test('cabin furniture can be opened', () {
    final (w, p) = start();
    var n = 0, empty = 0;
    for (var round = 0; round < 12; round++) {
      for (final l in w.loot.where((l) => l.cab > 0)) {
        l.open = false;
        p.bag.updateAll((k, _) => 0);
        w
          ..mobs.clear()
          ..clock = 20;
        p
          ..hp = p.maxHp
          ..input.act = false;
        put(p, l.cx + 20, l.cy, l.isl);
        for (final o in w.loot) {
          o.open = o != l; // only this one
        }
        w.tick(1 / 30);
        p.input.act = true;
        w.tick(1 / 30);
        if (!l.open) continue; // a wall is in the way of that spot
        n++;
        if (p.bag[DropKind.scrap] == 0) empty++;
        for (final k in const [DropKind.foot, DropKind.pelt, DropKind.apelt, DropKind.meat]) {
          expect(p.bag[k], 0); // only hunting gives these
        }
      }
    }
    expect(n, greaterThan(400));
    expect(empty / n, closeTo(.35, .08));
  });
  test('shut in a cabin: they come round to the door, smash it, and it is mended by morning', () {
    final (w, p) = start();
    final c = w.cabins.firstWhere((c) => c.isl == 0), g = c.gates.first;
    put(p, c.x, c.y);
    final l = w.loot.firstWhere((l) => l.cab == c.id);
    put(p, l.cx, l.cy + 30); // (a spot that is certainly free)
    w.clock = 121;
    w.fuel = 0;
    final (sx, sy) = switch (g.side) { 0 => (c.x, c.y + c.h / 2 + 260), 2 => (c.x, c.y - c.h / 2 - 260), 1 => (c.x - c.w / 2 - 260, c.y), _ => (c.x + c.w / 2 + 260, c.y) };
    final a = Mob(5000, MobKind.alien, sx, sy, 1e6, speed: 120, dmg: 30, reach: 28);
    w.mobs
      ..clear()
      ..add(a);
    var t = 0.0;
    while (!c.gates.any((g) => g.broken) && t < 60) {
      run(w, .25);
      w.mobs.removeWhere((m) => m != a);
      expect(c.gates.every((g) => g.broken || g.hp > 0), isTrue);
      t += .25;
    }
    expect(c.gates.any((g) => g.broken && g.open), isTrue, reason: 'after $t s: ${a.x - c.x} ${a.y - c.y} of ${c.w} ${c.h} doors ${c.doors}');
    while (p.hp > 60 && t < 120) {
      run(w, .25);
      w.mobs.removeWhere((m) => m != a);
      t += .25;
    }
    expect(p.hp, lessThan(p.maxHp)); // and then it comes in
    p.hp = p.maxHp;
    w.mobs.clear();
    w.clock = cycleSec - .1;
    run(w, .3);
    expect(c.gates.every((g) => !g.broken && g.hp == g.maxHp), isTrue);
  });
  test('villages fill up when you come near and empty when you leave', () {
    for (final cult in [false, true]) {
      World? w;
      for (final code in ['ABCD', 'WXYZ', 'QRST', 'MNPL']) {
        final q = World(code);
        if (q.villages.any((v) => v.cult == cult)) {
          w = q;
          break;
        }
      }
      final p = w!.addPlayer(), v = w.villages.firstWhere((v) => v.cult == cult);
      w.clock = 20;
      put(p, v.x + 1500, v.y, v.isl);
      for (var i = 0; i < 100; i++) {
        put(p, v.x + 1500, v.y, v.isl);
        w.clock = 20;
        p.hp = p.maxHp;
        run(w, .5);
      }
      final band = w.mobs.where((m) => m.village == v).toList();
      expect(band.length, inInclusiveRange(3, 6));
      expect(band.every((m) => cult ? m.kind == MobKind.mage || m.kind == MobKind.zealot : m.kind == MobKind.villager || m.kind == MobKind.archer), isTrue);
      expect(band.every((m) => hypot(m.x - v.x, m.y - v.y) < 250), isTrue); // they stay at home
      put(p, v.x + 300, v.y, v.isl);
      for (var i = 0; i < 30 && p.hp == p.maxHp; i++) {
        run(w, .5);
        w.clock = 20;
      }
      expect(p.hp, lessThan(p.maxHp)); // come close and they attack
      put(p, 0, 0);
      p.hp = p.maxHp;
      run(w, 1);
      expect(w.mobs.any((m) => m.village == v), isFalse);
    }
  });
  test('a zealot stops bullets from the front, not from behind; a mage throws fire', () {
    final (w, p) = start();
    put(p, 1500, 0);
    final z = Mob(5000, MobKind.zealot, 1650, 0, 220, speed: 0)
      ..facing = math.pi
      ..stunT = 99;
    w.mobs
      ..clear()
      ..add(z);
    p
      ..gear.add('pistol')
      ..gun = Gun.pistol
      ..mag[Gun.pistol] = 8
      ..input.hit = true
      ..input.aiming = true
      ..input.aim = 0;
    var blocked = 0;
    for (var i = 0; i < 120; i++) {
      z.facing = math.pi;
      run(w, 1 / 30);
      blocked += w.events.whereType<BlockEv>().length;
      w.events.clear();
    }
    expect(blocked, greaterThan(0));
    expect(z.hp, 220);
    for (var i = 0; i < 60; i++) {
      z.facing = 0;
      run(w, 1 / 30);
    }
    expect(z.hp, lessThan(220));
    p.input.hit = false;
    w.mobs
      ..clear()
      ..add(Mob(5001, MobKind.mage, p.x + 200, p.y, 60, speed: 70, dmg: 24, stop: 300));
    var fire = false;
    for (var i = 0; i < 150; i++) {
      run(w, 1 / 30);
      fire |= w.shots.any((s) => s.fire);
    }
    expect(fire, isTrue);
    expect(p.hp, lessThan(p.maxHp));
  });
  test('every third day a vendor sails in, trades at the camp and goes home', () {
    final (w, p) = start();
    w.night = 3;
    w.clock = 11;
    put(p, 0, 120);
    final seen = <VendorState>{};
    for (var i = 0; i < 125; i++) {
      p.hp = p.maxHp;
      w.mobs.clear();
      put(p, 0, 120);
      run(w, 1);
      final v = w.vendor;
      if (v == null) continue;
      seen.add(v.st);
      if (v.st == VendorState.trade && seen.length == 3) {
        expect(hypot(v.x, v.y), closeTo(115, 8));
        put(p, v.x + 40, v.y);
        expect(w.actLabel(p), isNot('ACT'));
        expect(w.nearTrader(p, v.stall), isTrue);
      }
    }
    expect(seen.containsAll([VendorState.sailIn, VendorState.walkIn, VendorState.trade, VendorState.walkBack]), isTrue, reason: '$seen');
    run(w, 60);
    expect(w.vendor, isNull); // out of sight: gone
    // follow him and he gets home
    w.night = 6;
    w.clock = 11;
    final boat = Boat(900, DropKind.boat, 0, 0, 0);
    w.boats.add(boat);
    var home = false, near = false;
    for (var i = 0; i < 900 * 3 && !(home && w.vendor == null); i++) {
      p
        ..hp = p.maxHp
        ..down = false;
      w
        ..mobs.clear()
        ..sharks.clear();
      final v = w.vendor;
      boat.life = 1800;
      if (v != null && !v.sailing) {
        boat.riders.clear();
        p.boat = null;
        put(p, v.x + 20, v.y, w.landAt(v.x, v.y, 0));
      }
      if (v != null && v.sailing && v.st == VendorState.sailHome) {
        boat
          ..x = v.bx - math.cos(v.ba) * 150
          ..y = v.by - math.sin(v.ba) * 150;
        if (boat.riders.isEmpty) boat.riders.add(p.id);
        p.boat = boat;
        put(p, boat.x, boat.y, -1);
      }
      w.over = false;
      if (w.clock > 115) w.clock = 112;
      run(w, .5);
      final last = w.vendor;
      if (last == null && near) home = true;
      near = last != null && last.st == VendorState.sailHome && hypot(last.bx - last.hx, last.by - last.hy) < 260; // last seen just off his own shore
    }
    expect(home, isTrue);
  });
  test('merchants walk round the cabins, not through them', () {
    var walks = 0, round = 0;
    for (final code in ['ABCD', 'QRST', 'WXYZ', 'LMNP', 'CABN']) {
      final (w, p) = start(code);
      for (final l in w.loot.where((l) => l.trader > 0)) {
        expect(w.cabinAt(l.tx, l.ty), isNull, reason: 'a stall in a cabin');
      }
      for (final c in w.cabins) {
        // straight at every cabin from eight sides
        for (var k = 0; k < 8; k++) {
          final a = k * math.pi / 4 + .1, d = c.w + c.h, x = c.x + math.cos(a) * d, y = c.y + math.sin(a) * d, tx = c.x * 2 - x, ty = c.y * 2 - y;
          if (w.isWater(x, y) || w.isWater(tx, ty) || w.cabinAt(x, y, 40) != null || w.cabinAt(tx, ty, 40) != null) continue;
          final v = Vendor(1, 1, c.isl, w.fires.first, w.loot.first, tx, ty, 0, x, y)..st = VendorState.walkBack;
          w
            ..vendor = v

            ..clock = 1;
          p
            ..hp = p.maxHp
            ..x = x
            ..y = y;
          var len = 0.0;
          for (var i = 0; i < 6000 && v.st == VendorState.walkBack; i++) {
            final ox = v.x, oy = v.y;
            w.stepVendor(1 / 30);
            if (v.st == VendorState.walkBack) len += hypot(v.x - ox, v.y - oy);
            if (v.st == VendorState.walkBack && w.cabinAt(v.x, v.y, 15) != null) fail('in a cabin: $code ${c.id} from side $k');
          }
          expect(v.st, VendorState.sailHome, reason: '$code ${c.id} side $k did not arrive');
          expect(len, lessThan(d * 2 * 1.9));
          walks++;
          if (len > d * 2 + 20) round++;
        }
      }
    }
    // ignore: avoid_print
    print('$walks walks, $round of them round a cabin');
    expect(round, greaterThan(50));
  });
  test('the same vendor never comes twice in a row', () {
    final (w, p) = start();
    var last = 0;
    for (var n = 1; n <= 15; n++) {
      w
        ..vendor = null
        ..night = n * 3
        ..clock = 11;
      for (var i = 0; i < 20 && w.vendor == null; i++) {
        p.hp = p.maxHp;
        w.mobs.clear();
        put(p, 0, 120);
        run(w, .1);
      }
      expect(w.vendor, isNotNull);
      expect(w.vendor!.type, isNot(last));
      last = w.vendor!.type;
    }
  });
  test('stamina comes back in a boat', () {
    final (w, p) = start();
    final b = Boat(901, DropKind.boat, homeR + 600, 0, 0)..riders.add(p.id);
    w.boats.add(b);
    put(p, b.x, b.y, -1);
    p
      ..boat = b
      ..sta = 0
      ..tired = true;
    run(w, 3);
    expect(p.sta, greaterThan(0));
  });
  test('a saved game comes back as it was', () {
    final (w, p) = start('WXYZ');
    final c = w.cabins.first, b = Boat(700, DropKind.sloop, homeR + 300, 0, 1);
    w
      ..night = 4
      ..scrapFound = true
      ..structs.addAll([Struct(701, StructKind.chest, 100, 0)..items[DropKind.wood] = 7, Struct(702, StructKind.gate, 200, 0, mat: 'm', rot: 3, hp: 80)..open = true])
      ..boats.add(b)
      ..drops.add(Drop(703, DropKind.gold, 50, 50));
    w.res[3].hp = 0;
    w.res[3].regrow = 44;
    w.loot.last.open = true;
    c.gates.first
      ..hp = 0
      ..broken = true
      ..open = true;
    w.kills[MobKind.wolf] = 3;
    w.mobs.add(Mob(704, MobKind.alien, 900, 0, 60)..hp = 30);
    p
      ..bag[DropKind.wood] = 12
      ..slots.addAll([DropKind.steak, DropKind.trap])
      ..gear.addAll(['axe', 'pistol'])
      ..gun = Gun.pistol
      ..mag[Gun.pistol] = 3
      ..ability = true
      ..gems['kills'] = 5
      ..hp = 61
      ..boat = b
      ..isl = -1;
    b.riders.add(p.id);
    put(p, b.x, b.y, -1);
    final text = jsonEncode(w.save()), q = World('WXYZ')..restore(jsonDecode(text) as Map<String, dynamic>), me = q.players.single;
    Map<String, dynamic> plain(World w) {
      final m = jsonDecode(jsonEncode(w.save())) as Map<String, dynamic>;
      (m['players'] as List).first['id'] = 0;
      (m['boats'] as List).first[5] = 0;
      return m;
    }

    expect(plain(q), plain(w));
    expect([q.night, me.hp, me.slots, me.gun, me.boat!.kind, q.cabins.first.gates.first.broken, q.loot.last.open], [4, 61, [DropKind.steak, DropKind.trap], Gun.pistol, DropKind.sloop, true, true]);
    expect(q.boats.single.riders, [me.id]);
    run(q, 20);
    expect(q.over, isFalse);
    expect(() => World('ABCD').restore(jsonDecode(text) as Map<String, dynamic>), throwsFormatException);
    // ten minutes of play later it can still be saved and loaded
    for (var i = 0; i < 600; i++) {
      me.hp = me.maxHp;
      run(q, 1);
    }
    World('WXYZ').restore(jsonDecode(jsonEncode(q.save())) as Map<String, dynamic>);
  });
}

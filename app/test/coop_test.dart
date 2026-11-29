// Two phones in one game, joined by a stand-in for the server. With SERVER_TEST=http://localhost:... and TOKENS=host,guest it goes through the real one.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:islandnight/coop.dart';
import 'package:islandnight/sim/shapes.dart';
import 'package:islandnight/sim/world.dart';

class End extends Wire {
  End(this.relay);
  final Relay relay;
  bool up = true;
  int n = -1;
  String uid = '';
  @override
  void send(String s) => scheduleMicrotask(() => relay.got(this, s));
  @override
  void close() => relay.gone(this);
  void give(String s) => scheduleMicrotask(() {
        if (up) onText?.call(s);
      });
}

/// Does what /coop in server.js does.
class Relay {
  End? host;
  final Map<int, End> guests = {};
  int next = 1, bytes = 0;
  bool room = false;
  Future<Wire> open() async => End(this);
  void ctl(End? e, Map<String, dynamic> m) => e?.give('!${jsonEncode(m)}');
  void got(End e, String s) {
    if (e.n < 0) {
      final m = jsonDecode(s.substring(1)) as Map<String, dynamic>;
      e.uid = '${m['token']}';
      if (m['t'] == 'host') {
        e.n = 0;
        host = e;
        final back = room;
        room = true;
        ctl(e, {'t': 'room', 'code': 'WXYZ', 'secret': 's', if (back) 'back': [...guests.keys]});
      } else if (!room || m['code'] != 'WXYZ') {
        ctl(e, {'t': 'err', 'm': 'There is no game with that code.'});
      } else {
        e.n = next++;
        guests[e.n] = e;
        ctl(host, {'t': 'joined', 'n': e.n, 'uid': e.uid, 'inf': false});
        ctl(e, {'t': 'in', 'code': 'WXYZ'});
      }
    } else if (e.n > 0) {
      host?.give('${e.n}|$s');
    } else if (!s.startsWith('!')) {
      final i = s.indexOf('|');
      bytes += s.length;
      guests[int.parse(s.substring(0, i))]?.give(s.substring(i + 1));
    }
  }

  void gone(End e) {
    if (!e.up) return;
    e.up = false;
    scheduleMicrotask(() => e.onDone?.call());
    if (e == host) {
      host = null;
    } else if (guests.remove(e.n) != null) {
      ctl(host, {'t': 'left', 'n': e.n});
    }
  }
}

/// A guest's phone.
class Phone {
  Phone(this.c);
  final CoopGuest c;
  final List<Ev> seen = [];
  void frame() {
    c.step(1 / 30);
    c.tick(1 / 30);
    seen.addAll(c.world.events);
    c.world.events.clear();
  }
}

class Table {
  Table({this.connect, this.hostToken = 'h'});
  final Relay relay = Relay();
  final Connect? connect;
  final String hostToken;
  final World w = World('ABCD');
  late final Player me = w.addPlayer();
  late final CoopHost host = CoopHost(w, me, hostToken, connect: connect ?? relay.open, retry: const Duration(milliseconds: 20), say: said.add);
  final List<String> said = [];
  final List<Phone> phones = [];
  bool calm = true;

  Future<void> start() async {
    host.start();
    for (var i = 0; i < 300 && !host.open; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(host.open, isTrue, reason: '$said');
  }

  Future<Phone> sit(String token, {String name = 'Ann', Map<String, int> xp = const {}}) async {
    final c = CoopGuest(host.code.isEmpty ? 'WXYZ' : host.code, token, name: name, cls: classes.first, xp: xp, best: 7, connect: connect ?? relay.open, retry: const Duration(milliseconds: 20));
    var why = '?';
    c.join().then((s) => why = s);
    for (var i = 0; i < 400 && why == '?'; i++) {
      await run(1);
    }
    expect(why, '');
    final p = Phone(c);
    phones.add(p);
    return p;
  }

  Future<void> run(int frames, [void Function()? each]) async {
    for (var i = 0; i < frames; i++) {
      if (calm) w.mobs.clear();
      each?.call();
      w.tick(1 / 30);
      host.tell(w.events);
      w.events.clear();
      host.step(1 / 30);
      for (final p in phones) {
        p.frame();
      }
      await Future<void>.delayed(connect == null ? Duration.zero : const Duration(milliseconds: 5));
    }
  }

  Player of(Phone p) => w.players.firstWhere((q) => q.id == p.c.me.id);
}

void main() {
  final server = Platform.environment['SERVER_TEST'], tokens = (Platform.environment['TOKENS'] ?? '').split(',');
  Table table() => server == null ? Table() : Table(connect: () => SocketWire.to(server), hostToken: tokens[0]);
  final ann = server == null ? 'a' : tokens.last;

  test('a friend joins, walks, chops and sees what happens', () async {
    final t = table();
    await t.start();
    t.w.night = 3;
    final p = await t.sit(ann, xp: {'nobody': 900, classes.first.id: 500}), q = t.of(p), g = p.c;
    expect([q.name, q.best, q.xp, q.since, q.remote], ['Ann', 7, 500, 3, true]);
    expect(g.me.name, 'Ann');
    expect(g.world.night, 3);
    expect(g.world.players.length, 2);
    expect(hypot(q.x - g.me.x, q.y - g.me.y), lessThan(20));
    // walking: at once on their own phone, a moment later here
    final tree = t.w.res.where((r) => r.kind.woody && r.hp > 0).reduce((a, b) => hypot(a.x, a.y) < hypot(b.x, b.y) ? a : b);
    var at = 0;
    for (; at < 900 && hypot(g.me.x - tree.x, g.me.y - tree.y) > 45; at++) {
      final a = math.atan2(tree.y - g.me.y, tree.x - g.me.x);
      g.me.input
        ..dx = math.cos(a)
        ..dy = math.sin(a);
      await t.run(1);
    }
    g.me.input
      ..dx = 0
      ..dy = 0;
    await t.run(20);
    expect(at, lessThan(900));
    expect(hypot(q.x - g.me.x, q.y - g.me.y), lessThan(3));
    expect(q.warps, lessThan(3)); // nobody was pulled back while walking
    // chopping
    g.me.input.act = true;
    for (var i = 0; i < 900 && tree.hp > 0; i++) {
      q.sta = q.staMost;
      q.tired = false;
      await t.run(1);
    }
    g.me.input.act = false;
    await t.run(10);
    expect(tree.hp, lessThanOrEqualTo(0));
    expect(g.world.res[t.w.res.indexOf(tree)].hp, lessThanOrEqualTo(0));
    expect(p.seen.whereType<BreakEv>(), isNotEmpty);
    expect(g.me.xp, q.xp);
    g.me.input.dx = 1;
    await t.run(3);
    g.me.input.dx = 0;
    q.bag[DropKind.wood] = 40;
    q.bag[DropKind.stone] = 40;
    await t.run(6);
    expect([g.me.bag[DropKind.wood], g.me.bag[DropKind.stone]], [40, 40]);
    t.host.close();
    g.leave();
  });

  test('orders: building, using, a menu, and what is refused', () async {
    final t = table();
    await t.start();
    final p = await t.sit(ann), q = t.of(p), g = p.c;
    Result? r;
    Future<Result> ask(String what, List<dynamic> a) async {
      r = null;
      g.order(what, a, (v) => r = v);
      for (var i = 0; i < 90 && r == null; i++) {
        await t.run(1);
      }
      return r!;
    }

    for (final k in DropKind.values) {
      q.bag[k] = 200;
    }
    final bench = recipes.firstWhere((r) => r.id == 'bench');
    g.me.facing = q.facing = math.atan2(q.y, q.x);
    var ok = false;
    for (var i = 0; i < 8 && !ok; i++) {
      q.facing = i * tau / 8;
      ok = (await ask('craft', [bench.id, 0])).ok;
    }
    expect(ok, isTrue, reason: r!.msg);
    await t.run(6);
    expect(g.world.structs.where((s) => s.kind == StructKind.bench).length, 1);
    final s = t.w.structs.firstWhere((s) => s.kind == StructKind.bench);
    expect(g.world.structs.first.id, s.id);
    expect((await ask('craft', ['spear', 0])).ok, isTrue);
    await t.run(3);
    expect(g.me.gear, contains('spear'));
    expect((await ask('craft', ['nonsense', 0])).ok, isFalse);
    expect((await ask('use', [0, 3])).ok, isFalse);
    expect((await ask('deposit', [s.id, 'x', -5])).ok, isFalse);
    expect((await ask('dismantle', [12345])).ok, isFalse);
    q.slots.add(DropKind.tea);
    expect((await ask('use', [0, DropKind.tea.index])).ok, isTrue);
    await t.run(3);
    expect(g.me.tea, greaterThan(5));
    expect((await ask('dismantle', [s.id])).ok, isTrue);
    await t.run(6);
    expect(g.world.structs, isEmpty);
    t.host.close();
    g.leave();
  });

  test('a wild night looks the same on both phones', () async {
    final t = table()..calm = false;
    await t.start();
    final p = await t.sit(ann), q = t.of(p), g = p.c;
    t.w
      ..night = 8
      ..clock = daySec + duskSec + 1;
    for (final k in StructKind.values) {
      t.w.structs.add(Struct(5000 + k.index, k, 60.0 + k.index * 34, -80, mat: 'w', hp: 200));
    }
    for (final (i, k) in MobKind.values.indexed) {
      t.w.mobs.add(Mob(6000 + i, k, 300 + i * 12.0, 150, 60));
    }
    t.w.boats.add(Boat(7000, DropKind.boat, 1500, 0, 0));
    t.w.sharks.add(Shark(7001, 1540, 0, 0, t.w.boats.last));
    await t.run(900, () {
      for (final a in t.w.players) {
        a
          ..hp = a.maxHp
          ..down = false;
      }
    });
    t.w.mobs.removeWhere((m) => hypot(m.x - q.x, m.y - q.y) > 1500);
    t.host.step(1 / 15);
    await t.run(12);
    expect(g.world.mobs.map((m) => m.id).toSet(), t.w.mobs.where((m) => (m.x - q.x).abs() < 1600 && (m.y - q.y).abs() < 1600).map((m) => m.id).toSet());
    expect(g.world.mobs, isNotEmpty);
    for (final s in t.w.structs) {
      expect(g.world.structs.where((x) => x.id == s.id).length, 1, reason: '${s.kind}');
    }
    expect((g.world.clock - t.w.clock).abs(), lessThan(.5));
    expect(g.world.fires.first.fuel, closeTo(t.w.fires.first.fuel, 2));
    expect(g.world.boats.length, t.w.boats.length);
    expect(g.world.drops.map((d) => d.id).toSet(), t.w.drops.map((d) => d.id).toSet());
    expect(p.seen.whereType<HurtEv>().every((e) => e.player == q.id), isTrue);
    if (server == null) printOnFailure('${t.relay.bytes ~/ 30} bytes a second');
    t.host.close();
    g.leave();
  });

  test('a boat carries both; getting out puts the guest ashore', () async {
    final t = table();
    await t.start();
    final p = await t.sit(ann), q = t.of(p), g = p.c;
    final b = Boat(7000, DropKind.boat, 0, 0, 0);
    for (var d = 200.0; !t.w.isWater(b.x, b.y); d += 10) {
      b.x = d;
    }
    t.w.boats.add(b);
    b.riders.add(q.id);
    q
      ..boat = b
      ..isl = -1;
    await t.run(10);
    expect(g.me.boat?.id, b.id);
    final x = b.x;
    g.me.input.dx = 1;
    await t.run(40);
    expect(b.x, greaterThan(x + 20));
    expect(g.me.x, closeTo(q.x, 40));
    g.me.input.dx = -1;
    await t.run(70);
    g.me.input.dx = 0;
    g.me.input.act = true;
    await t.run(10);
    g.me.input.act = false;
    await t.run(20);
    expect([q.boat, g.me.boat], [null, null]);
    expect(hypot(g.me.x - q.x, g.me.y - q.y), lessThan(3));
    expect(g.world.landAt(g.me.x, g.me.y), 0);
    t.host.close();
    g.leave();
  });

  test('down, helped up, and the end only when all are down', () async {
    final t = table();
    await t.start();
    final p = await t.sit(ann), q = t.of(p), g = p.c;
    t.w.night = 4;
    t.me
      ..hp = 0
      ..down = true
      ..x = q.x + 30
      ..y = q.y;
    await t.run(10);
    expect(t.w.over, isFalse);
    expect(g.world.actLabel(g.me), 'REVIVE');
    g.me.input.act = true;
    await t.run(150);
    expect([t.me.down, t.me.revive > 3], [true, true]);
    expect(g.world.players.firstWhere((x) => x != g.me).revive, greaterThan(3));
    await t.run(200);
    g.me.input.act = false;
    await t.run(5);
    expect([t.me.down, t.me.hp > t.me.maxHp * .45], [false, true]);
    expect(p.seen.whereType<ReviveEv>().length, 1);
    q
      ..hp = 0
      ..down = true;
    await t.run(6);
    expect([g.me.down, g.world.over], [true, false]);
    t.me
      ..hp = 0
      ..down = true;
    await t.run(8);
    expect([t.w.over, g.world.over], [true, true]);
    expect(g.me.gems, q.gems);
    t.host.close();
    g.leave();
  });

  test('coming back: what they had is kept, also in the saved game', () async {
    final t = table();
    await t.start();
    var p = await t.sit(ann);
    var q = t.of(p);
    final id = q.id;
    q.bag[DropKind.wood] = 33;
    q.gear.add('sword');
    await t.run(5);
    p.c.leave();
    t.phones.clear();
    for (var i = 0; i < 100 && t.w.players.length > 1; i++) {
      await t.run(1);
    }
    expect(t.w.players.length, 1);
    final save = jsonDecode(jsonEncode(t.w.save())) as Map<String, dynamic>;
    expect((save['players'] as List).length, 1);
    final again = World('ABCD')..restore(save);
    expect(again.players.length, 1);
    expect(again.away.values.single['bag']['wood'], 33);
    final back = again.join(again.away.keys.single, classes.last, {}, 'Ann');
    expect([back.bag[DropKind.wood], back.gear.contains('sword'), back.cls], [33, true, classes.first]);
    p = await t.sit(ann);
    q = t.of(p);
    expect([q.id, q.bag[DropKind.wood]], [id, 33]);
    await t.run(6);
    expect(p.c.me.bag[DropKind.wood], 33);
    t.host.close();
    p.c.leave();
  });

  test('a wrong code says so', () async {
    final t = table();
    await t.start();
    final c = CoopGuest('QQQQ', ann, name: 'Ann', cls: classes.first, xp: {}, best: 0, connect: t.connect ?? t.relay.open);
    expect(await c.join(), 'There is no game with that code.');
    t.host.close();
  });

  if (server != null) {
    test('the host goes: the guest is told', () async {
      final t = table();
      await t.start();
      final p = await t.sit(ann);
      t.host.close();
      for (var i = 0; i < 200 && p.c.ended.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(p.c.ended, 'The host has left the game.');
    });
    return;
  }

  test('lost connections come back with everything', () async {
    final t = table();
    await t.start();
    final p = await t.sit(ann), q = t.of(p), g = p.c;
    Future<void> settle() async {
      for (var i = 0; i < 12; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await t.run(4);
      }
    }

    t.relay.gone(t.relay.guests.values.first);
    t.w.drops.add(Drop(9001, DropKind.wood, q.x + 300, q.y));
    await settle();
    expect(g.ended, '');
    expect([t.w.players.length, t.of(p) == q], [2, true]);
    expect(g.world.drops.any((d) => d.id == 9001), isTrue);
    t.relay.gone(t.relay.host!);
    t.w.drops.add(Drop(9002, DropKind.wood, q.x + 300, q.y));
    t.w.drops.removeWhere((d) => d.id == 9001);
    await settle();
    expect(t.host.open, isTrue);
    expect(g.world.drops.map((d) => d.id).where((i) => i > 9000), [9002]);
    final x = q.x;
    g.me.input.dx = 1;
    await t.run(20);
    expect((q.x - x).abs() + (q.y).abs(), isNot(0));
    expect(hypot(q.x - g.me.x, q.y - g.me.y), lessThan(40));
    t.host.close();
    g.leave();
  });

  test('four play, a fifth does not get in', () async {
    final t = table();
    await t.start();
    for (final n in ['b', 'c', 'd']) {
      await t.sit(n, name: n);
    }
    expect(t.w.players.length, 4);
    await t.run(6);
    expect(t.phones.map((p) => p.c.world.players.length), [4, 4, 4]);
    expect(t.phones.first.c.world.players.map((p) => p.name).toSet(), containsAll(['b', 'c', 'd']));
    t.phones.removeLast().c.leave();
    await t.run(10);
    expect(t.phones.first.c.world.players.length, 3);
    t.host.close();
  });
}

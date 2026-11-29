// The villages of the desert, the cult camps of the lava islands, and the travelling vendor
// (genVillages, the villager part of stepWolves and stepVendor in server.js).
part of 'world.dart';

/// Where a band of villagers (or cultists) lives.
class Village {
  Village(this.id, this.isl, this.x, this.y, this.seed, this.cult);
  final int id, isl, seed;
  final double x, y;
  final bool cult;
  bool spawned = false;
  double wait = 0;
}

const double _vilAct = 3000;

List<Village> genVillages(List<Island> islands, String code, List<Loot> loot, List<Lava> lava) {
  final out = <Village>[];
  void fill(String name, bool cult, int tries, bool Function(Island) on, String ground) {
    final rnd = seeded('$code@$name');
    for (var i = 1; i < islands.length; i++) {
      final s = islands[i];
      if (!on(s)) continue;
      for (var t = 0, made = 0; t < tries && made < (s.big ? jsRound(1 + islandFull(s)) : 2); t++) {
        final a = rnd() * 6.283, d = 400 + math.sqrt(rnd()) * math.max(100, edgeR(s, a) - 1000), x = s.x + math.cos(a) * d, y = s.y + math.sin(a) * d;
        if (biomeAt(s, x, y) != ground || !inIsland(s, x, y, 500) || out.any((v) => v.isl == i && hypot(v.x - x, v.y - y) < 1300)) continue;
        if (loot.any((l) => hypot(l.x - x, l.y - y) < 500 || hypot(l.cx - x, l.cy - y) < 400 || hypot(l.tx - x, l.ty - y) < 400)) continue;
        if (cult && lava.any((q) => q.isl == i && hypot(q.x - x, q.y - y) < q.r + 280)) continue;
        out.add(Village(out.length + 1, i, _r0(x), _r0(y), (rnd() * 1e6).floor(), cult));
        made++;
      }
    }
  }

  fill('villages', false, 200, (s) => s.b == 'd' || s.b == 'm', 'd');
  fill('cults', true, 300, (s) => s.b == 'l', 'l');
  return out;
}

enum VendorState { sailIn, walkIn, trade, walkBack, sailHome, walkHome, home }

/// The vendor who sails to your camp every third day.
class Vendor {
  Vendor(this.id, this.type, this.isl, this.fire, this.home, this.sx, this.sy, this.sa, this.bx, this.by)
      : x = bx,
        y = by,
        ba = sa + math.pi,
        facing = sa + math.pi,
        stall = Loot(-1, -1, bx, by, 'f', 7, 0, 0, 0, bx, by);
  final int id, type, isl;
  final Fire fire;
  final Loot home, stall; // where he lives; what you trade with while he is here
  final double sx, sy, sa; // the spot on the shore where he lands, and which way the sea is there
  double bx, by, ba, x, y, facing, t = 0, stuck = 0, best = 1e9, open = 0, hx = 0, hy = 0, ha = 0;
  int turn = 0; // which way he goes round a coast
  (double, double)? goal; // where he is walking, and the corners of cabins he still has to pass on the way
  List<(double, double)> way = const [];
  VendorState st = VendorState.sailIn;
  bool get walking => st == VendorState.walkIn || st == VendorState.walkBack || st == VendorState.walkHome;
  bool get sailing => st == VendorState.sailIn || st == VendorState.sailHome;
  String get name => traders[type]!.name;
}

const double _vendBoat = 150, _vendWalk = 70, _vendSight = 1100, _vendLeave = daySec + duskSec - 10;
const int vendEvery = 3;

extension Villages on World {
  void _leaveVillages() {
    for (final v in villages) {
      if (!v.spawned || _someoneNear(v.x, v.y, _vilAct + 600)) continue;
      mobs.removeWhere((m) => m.village == v);
      v.spawned = false;
      v.wait = 0;
    }
  }

  bool _someoneNear(double x, double y, double d) => players.any((p) => hypot(p.x - x, p.y - y) < d);

  /// Bands settle at their camps where nobody can see it, and only while someone is within a few screens.
  void _fillVillages() {
    final st = 1 + .04 * math.max(0, night - 1);
    for (final v in villages) {
      if (mobs.any((m) => m.village == v)) {
        v.wait = 0;
        continue;
      }
      if (v.spawned && v.wait == 0) v.wait = 120;
      if (v.wait > 0 && (v.wait -= 40) > 0) continue;
      if (_up.any((p) => hypot(p.x - v.x, p.y - v.y) < 1300) || !_someoneNear(v.x, v.y, _vilAct)) continue;
      v.spawned = true;
      v.wait = 0;
      for (var k = 0, n = 3 + _rnd.nextInt(4); k < n; k++) {
        final a = _rnd.nextDouble() * tau, d = 60 + _rnd.nextDouble() * 90, x = v.x + math.cos(a) * d, y = v.y + math.sin(a) * d;
        double hp(double h) => (h * st).roundToDouble();
        final m = v.cult
            ? k % 3 == 0
                ? _add(MobKind.zealot, x, y, hp(220), speed: 62, dmg: 46 * st, reach: 38, stop: 24, atkCd: 2, isl: v.isl)
                : _add(MobKind.mage, x, y, hp(60), speed: 70, dmg: 24 * st, reach: 0, stop: 300, atkCd: 1.5, isl: v.isl)
            : k % 3 == 2
                ? _add(MobKind.archer, x, y, hp(30), speed: 70, dmg: 22 * st, reach: 0, stop: 250, atkCd: 1.5, isl: v.isl)
                : _add(MobKind.villager, x, y, hp(45), speed: 80, dmg: 18 * st, reach: 30, stop: 22, atkCd: 1.5, isl: v.isl);
        if (m.kind == MobKind.mage) m.shotCd = _rnd.nextDouble() * 2;
        m
          ..village = v
          ..hx = v.x
          ..hy = v.y
          ..facing = a;
      }
    }
  }

  // ---- the travelling vendor ----
  (double, double, double) _shoreNear(Island s, double x, double y, [double? prefer]) {
    var best = (s.x + edgeR(s, 0), s.y, 0.0), bd = 1e9;
    for (var k = 0; k < 120; k++) {
      final a = k / 120 * tau, e = edgeR(s, a), px = s.x + math.cos(a) * e, py = s.y + math.sin(a) * e;
      final d = hypot(px - x, py - y) + (prefer == null ? 0 : 20 * angDiff(a, prefer).abs());
      if (d >= bd) continue;
      bd = d;
      best = (px, py, a);
    }
    return best;
  }

  /// His boat heads for a place, steering round islands. The distance left.
  double _vendSail(Vendor v, double tx, double ty, double dt) {
    final d = hypot(tx - v.bx, ty - v.by);
    if (d < 6) return d;
    final h = math.atan2(ty - v.by, tx - v.bx), step = math.min(d, _vendBoat * dt);
    bool free(double a) => isWater(v.bx + math.cos(a) * 90, v.by + math.sin(a) * 90) && isWater(v.bx + math.cos(a) * 40, v.by + math.sin(a) * 40);
    // along a coast he keeps turning the same way until the sea ahead is open for a while
    var off = 0.0, found = false;
    v.open = free(h) && isWater(v.bx + math.cos(h) * 260, v.by + math.sin(h) * 260) ? v.open + dt : 0;
    if (v.open > 1.5 || v.turn == 0 && free(h)) {
      v.turn = 0;
      found = true;
    } else {
      search:
      for (final side in v.turn == 0 ? const [1, -1] : [v.turn, -v.turn]) {
        // from the way he is going, hugging the land
        for (var k = v.turn == 0 ? 1 : 0; k <= 12; k++) {
          if (!free(h + side * k * .25)) continue;
          off = side * k * .25;
          v.turn = side;
          found = true;
          break search;
        }
      }
    }
    if (found) {
      v.bx += math.cos(h + off) * step;
      v.by += math.sin(h + off) * step;
      v.ba += angDiff(h + off, v.ba) * math.min(1, dt * 4);
    }
    return hypot(tx - v.bx, ty - v.by);
  }

  double _vendWalkTo(Vendor v, double tx, double ty, double speed, double dt) {
    if (v.goal != (tx, ty)) {
      v.goal = (tx, ty);
      v.way = _wayRound(v.x, v.y, tx, ty);
    }
    var left = speed * dt;
    while (left > 0) {
      final (gx, gy) = v.way.isEmpty ? (tx, ty) : v.way.first;
      final d = hypot(gx - v.x, gy - v.y);
      if (d > 1) {
        final m = math.min(d, left);
        v.facing = math.atan2(gy - v.y, gx - v.x);
        v.x += (gx - v.x) / d * m;
        v.y += (gy - v.y) / d * m;
      }
      left -= math.max(d, 1);
      if (v.way.isEmpty) break;
      if (left >= 0 || d <= 1) v.way.removeAt(0);
    }
    return hypot(tx - v.x, ty - v.y);
  }

  /// The shortest way over land that goes round the cabins: the corners to pass, before the place itself.
  List<(double, double)> _wayRound(double x, double y, double tx, double ty) {
    const room = 36.0;
    double off(Cabin c, (double, double) p) => math.max((p.$1 - c.x).abs() - c.w / 2, (p.$2 - c.y).abs() - c.h / 2);
    final from = (x, y), to = (tx, ty), mx = (x + tx) / 2, my = (y + ty) / 2, reach = hypot(tx - x, ty - y) / 2 + 900;
    final near = [for (final c in cabins) if (hypot(c.x - mx, c.y - my) < reach + c.w / 2 + c.h / 2) c];
    // whether the straight line between two places stays clear of the cabins
    bool clear((double, double) a, (double, double) b) {
      for (final c in near) {
        final m = math.min(room, math.min(off(c, a), off(c, b))) - 1; // a place close to a wall may be reached, but not through the cabin
        if (m < -cabWall) continue; // one of them is inside
        var t0 = 0.0, t1 = 1.0;
        for (final (o, d, h) in [(a.$1 - c.x, b.$1 - a.$1, c.w / 2 + m), (a.$2 - c.y, b.$2 - a.$2, c.h / 2 + m)]) {
          if (d.abs() < 1e-9) {
            if (o.abs() >= h) t1 = -1;
            continue;
          }
          final p = (-h - o) / d, q = (h - o) / d;
          t0 = math.max(t0, math.min(p, q));
          t1 = math.min(t1, math.max(p, q));
        }
        if (t0 < t1) return false;
      }
      return true;
    }

    if (clear(from, to)) return [];
    final at = [from, to];
    for (final c in near) {
      for (final (sx, sy) in const [(-1, -1), (1, -1), (1, 1), (-1, 1)]) {
        final p = (c.x + sx * (c.w / 2 + room), c.y + sy * (c.h / 2 + room));
        if (!isWater(p.$1, p.$2) && !near.any((o) => o != c && off(o, p) < room / 2)) at.add(p);
      }
    }
    // the shortest way from corner to corner
    final far = List.filled(at.length, double.infinity)..[0] = 0, back = List.filled(at.length, -1), done = List.filled(at.length, false);
    for (;;) {
      var i = -1;
      for (var k = 0; k < at.length; k++) {
        if (!done[k] && far[k] < double.infinity && (i < 0 || far[k] < far[i])) i = k;
      }
      if (i < 0) return []; // no way round
      if (i == 1) break;
      done[i] = true;
      for (var k = 1; k < at.length; k++) {
        final d = far[i] + hypot(at[k].$1 - at[i].$1, at[k].$2 - at[i].$2);
        if (done[k] || d >= far[k] || !clear(at[i], at[k])) continue;
        far[k] = d;
        back[k] = i;
      }
    }
    final way = <(double, double)>[];
    for (var i = back[1]; i > 0; i = back[i]) {
      way.insert(0, at[i]);
    }
    return way;
  }

  void _tellIsland(int isl, String s) {
    for (final p in players) {
      if (p.isl == isl) events.add(ToastEv(s, p.id));
    }
  }

  bool _spawnVendor() {
    final at = <Fire>[];
    for (final p in _up) {
      if (p.boat != null || p.isl < 0) continue;
      final f = fires.where((f) => f.isl == p.isl).firstOrNull;
      if (f != null) at.add(f);
    }
    if (at.isEmpty) return false;
    final f = at[_rnd.nextInt(at.length)], s = islands[f.isl], types = [for (var t = 1; t <= 5; t++) if (t != _lastVendor && loot.any((l) => l.trader == t)) t]; // never the same one twice in a row
    if (types.isEmpty) return false;
    final type = types[_rnd.nextInt(types.length)], home = loot.firstWhere((l) => l.trader == type), his = islands[home.isl];
    final (x, y, a) = _shoreNear(s, f.x, f.y, math.atan2(his.y - s.y, his.x - s.x));
    for (final d in const [1500.0, 1300.0, 1700.0, 1900.0, 1100.0, 2100.0]) {
      final bx = x + math.cos(a) * d, by = y + math.sin(a) * d;
      if (!isWater(bx, by) || !isWater(x + math.cos(a) * d * .5, y + math.sin(a) * d * .5)) continue;
      _lastVendor = type;
      vendor = Vendor(_nextId++, type, f.isl, f, home, x, y, a, bx, by);
      _tellIsland(f.isl, '⛵ A travelling merchant (${vendor!.name}) is sailing in...');
      return true;
    }
    return false;
  }

  void stepVendor(double dt) {
    final v = vendor;
    if (v == null) {
      if (night % vendEvery == 0 && _vendNight != night && phase == 0 && clock > 10 && (_spawnVendor() || clock > 70)) _vendNight = night;
      return;
    }
    v.t += dt;
    void gone() => vendor = null;
    if (v.t > 900) return gone();
    final lx = v.sx + math.cos(v.sa) * 70, ly = v.sy + math.sin(v.sa) * 70;
    switch (v.st) {
      case VendorState.sailIn:
        v.x = v.bx;
        v.y = v.by;
        v.facing = v.ba;
        if (_vendSail(v, lx, ly, dt) < 10) {
          v.st = VendorState.walkIn;
          v.x = v.sx - math.cos(v.sa) * 25;
          v.y = v.sy - math.sin(v.sa) * 25;
          _tellIsland(v.isl, '🧳 The ${v.name} has landed and is walking to your camp.');
        }
      case VendorState.walkIn:
        final dx = v.sx - v.fire.x, dy = v.sy - v.fire.y, d = math.max(1, hypot(dx, dy));
        if (_vendWalkTo(v, v.fire.x + dx / d * 115, v.fire.y + dy / d * 115, _vendWalk, dt) < 6) v.st = VendorState.trade;
      case VendorState.trade:
        v.facing = math.atan2(v.fire.y - v.y, v.fire.x - v.x);
        if (clock >= _vendLeave || phase == 2) {
          v.st = VendorState.walkBack;
          _tellIsland(v.isl, '🧳 The ${v.name} is heading back to the boat.');
        }
      case VendorState.walkBack:
        if (_vendWalkTo(v, v.sx, v.sy, _vendWalk * 1.15, dt) < 8) {
          v.st = VendorState.sailHome;
          v.x = v.bx;
          v.y = v.by;
          final (x, y, a) = _shoreNear(islands[v.home.isl], v.home.tx, v.home.ty);
          v
            ..hx = x
            ..hy = y
            ..ha = a
            ..best = 1e9
            ..stuck = 0;
        }
      case VendorState.sailHome:
        v.x = v.bx;
        v.y = v.by;
        v.facing = v.ba;
        final left = _vendSail(v, v.hx + math.cos(v.ha) * 70, v.hy + math.sin(v.ha) * 70, dt);
        if (left < 12) {
          v.st = VendorState.walkHome;
          v.x = v.hx - math.cos(v.ha) * 25;
          v.y = v.hy - math.sin(v.ha) * 25;
        } else if (left < v.best - 30) {
          v.best = left;
          v.stuck = 0;
        } else if ((v.stuck += dt) > 60) {
          return gone();
        }
      case VendorState.walkHome:
        if (_vendWalkTo(v, v.home.tx, v.home.ty, _vendWalk * 1.4, dt) < 8) {
          v.st = VendorState.home;
          v.t = 0;
          for (final p in _up) {
            if (hypot(p.x - v.x, p.y - v.y) < _vendSight) events.add(VendorHomeEv(p.id, v));
          }
        }
      case VendorState.home:
        v.facing = math.atan2(v.home.y - v.y, v.home.x - v.x);
        if (v.t > 6) return gone();
    }
    v.stall
      ..tx = v.x
      ..ty = v.y
      ..trader = v.st == VendorState.trade ? v.type : 0;
    // on the way back he is gone once nobody can see him; keep him in sight and he leads you home
    if ((v.st == VendorState.walkBack || v.st == VendorState.sailHome) && !_up.any((p) => hypot(p.x - v.x, p.y - v.y) < _vendSight || hypot(p.x - v.bx, p.y - v.by) < _vendSight)) gone();
  }
}

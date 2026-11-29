// Boats, storms, sharks, fish, and the campfires you carry to other islands (tickBoats, stepSharks, stepPools, placeCampfire in server.js).
part of 'world.dart';

class BoatDef {
  const BoatDef(this.speed, this.riders, this.slots, this.life);
  final double speed, life; // life: seconds of sailing until it falls apart
  final int riders, slots;
}

const Map<DropKind, BoatDef> boatDefs = {DropKind.boat: BoatDef(190, 2, 0, 900), DropKind.sloop: BoatDef(250, 3, 2, 2700), DropKind.galleon: BoatDef(320, 4, 4, 6300)};
const double boatAhead = 100, sharkLeave = 1.5;

class Boat {
  Boat(this.id, this.kind, this.x, this.y, this.angle) : life = boatDefs[kind]!.life;
  final int id;
  final DropKind kind;
  double x, y, angle, life, yaw = 0, _yawTo = 0, _yawT = 0;
  final List<int> riders = []; // player numbers; the first one steers
  bool storm = false, _warned = false;
  int _stormNight = 0;
  BoatDef get def => boatDefs[kind]!;
}

class Shark {
  Shark(this.id, this.x, this.y, this.facing, this.target);
  final int id;
  final Boat target;
  double x, y, facing, cd = 2, bite = 0, slow = 0, ttl = 100, out = -1; // slow: just after a bite; out: diving away
}

class Pool {
  Pool(this.id, this.isl, this.x, this.y, this.kind, this.left, this.ttl);
  final int id, isl, kind; // kind: 1 common, 2 rare, 3 legendary fish
  final double x, y;
  int left;
  double ttl;
}

int slotCap(Player p) => slotMax + (p.boat?.def.slots ?? 0);

extension Sea on World {
  Player? _player(int id) => players.where((p) => p.id == id).firstOrNull;
  void _tellRiders(Boat b, String s) {
    for (final id in b.riders) {
      events.add(ToastEv(s, id));
    }
  }

  void _stepBoats(double dt) {
    for (final b in boats) {
      b.storm = phase == 2 && b.riders.isNotEmpty;
      if (b.storm && b._stormNight != night) {
        b._stormNight = night;
        _tellRiders(b, 'A storm! The boat is taking a beating - get to shore!');
      }
      if (b.riders.isNotEmpty) b.life -= dt * (b.storm ? 8 : 1); // a parked boat does not wear
      if (b.life < b.def.life * .2 && !b._warned) {
        b._warned = true;
        _tellRiders(b, 'The boat is falling apart! Get to shore!');
      }
      if (b.life <= 0) {
        for (final id in [...b.riders]) {
          final q = _player(id);
          if (q == null) continue;
          q.boat = null;
          q.hp = 0;
          q.down = true;
          events.add(DownEv(id));
        }
        _tellRiders(b, 'The boat fell apart!');
        b.riders.clear();
        events.add(SplashEv(b.x, b.y, true));
        continue;
      }
      final d = b.riders.isEmpty ? null : _player(b.riders.first);
      if (d != null && !d.down) _steer(b, d, dt);
      for (final (k, id) in b.riders.indexed) {
        final p = _player(id), o = k == 0 ? 12 : -14;
        if (p == null) continue;
        p.x = b.x + math.cos(b.angle) * o;
        p.y = b.y + math.sin(b.angle) * o;
        p.facing = b.angle;
      }
    }
    boats.removeWhere((b) => b.life <= 0);
  }

  void _steer(Boat b, Player d, double dt) {
    var dx = d.input.dx, dy = d.input.dy;
    final m = hypot(dx, dy);
    if (b.storm) {
      // rough seas: the waves keep turning the bow
      if ((b._yawT -= dt) <= 0) {
        b._yawT = 1.2 + _rnd.nextDouble() * 2.5;
        b._yawTo = (_rnd.nextDouble() - .5) * 2.2;
      }
      b.yaw += (b._yawTo - b.yaw) * math.min(1, dt * 1.6);
      final c = math.cos(b.yaw), s = math.sin(b.yaw), x = dx * c - dy * s;
      dy = dx * s + dy * c;
      dx = x;
    } else {
      b.yaw = 0;
    }
    if (m <= .1) return;
    final sp = b.def.speed * (b.storm ? .8 : 1) * math.min(1, m), k = sp * dt / m, nx = b.x + dx * k, ny = b.y + dy * k;
    if (isWater(nx, ny)) {
      b.x = nx;
      b.y = ny;
    } else if (isWater(nx, b.y)) {
      b.x = nx;
    } else if (isWater(b.x, ny)) {
      b.y = ny;
    }
    b.angle += angDiff(math.atan2(dy, dx), b.angle) * math.min(1, dt * (b.storm ? 1.8 : 5));
  }

  Boat? _boatNear(Player p) {
    Boat? best;
    var bd = 125.0;
    for (final b in boats) {
      final d = hypot(p.x - b.x, p.y - b.y);
      if (d < bd) {
        bd = d;
        best = b;
      }
    }
    return best;
  }

  void _enterBoat(Player p, Boat b) {
    if (b.riders.length >= b.def.riders) {
      events.add(ToastEv('The boat is full.', p.id));
      return;
    }
    b.riders.add(p.id);
    p.boat = b;
    p.x = b.x;
    p.y = b.y;
    events.add(SplashEv(b.x, b.y));
  }

  void _exitBoat(Player p) {
    final b = p.boat!;
    final (s, d) = nearestShore(b.x, b.y);
    if (d > 120) {
      events.add(ToastEv('Sail closer to land to get out.', p.id));
      return;
    }
    b.riders.remove(p.id);
    p.boat = null;
    final dx = b.x - s.x, dy = b.y - s.y, k = (edgeRat(s, b.x, b.y) - 50) / math.max(.01, hypot(dx, dy));
    p.x = s.x + dx * k;
    p.y = s.y + dy * k;
  }

  (double, double) boatSpot(Player p) => (p.x + math.cos(p.facing) * boatAhead, p.y + math.sin(p.facing) * boatAhead);

  /// Why a boat cannot be put down here, or null.
  String? boatProblem(Player p) {
    if (p.boat != null) return 'You are already in a boat.';
    final (x, y) = boatSpot(p);
    if (!isWater(x, y)) return 'Boats only go in the water: stand at the shore and face the sea.';
    return boats.any((b) => hypot(b.x - x, b.y - y) < 90) ? 'Too close to another boat.' : null;
  }

  Result _placeBoat(Player p, int i) {
    final why = boatProblem(p);
    if (why != null) return _no(why);
    final (x, y) = boatSpot(p);
    boats.add(Boat(_nextId++, p.slots.removeAt(i), x, y, p.facing));
    events.add(SplashEv(x, y));
    return _yes('Walk up to the boat and press ACT to get in.');
  }

  Result _placeCampfire(Player p, int i) {
    if (p.boat != null) return _no('Not from a boat.');
    final n = landAt(p.x, p.y);
    if (n < 0) return _no('Not here.');
    if (fires.any((f) => f.isl == n)) return _no('You already have a campfire on this island.');
    if (!inIsland(islands[n], p.x, p.y, 250)) return _no('Too close to the shore.');
    if (fires.any((f) => hypot(f.x - p.x, f.y - p.y) < 260)) return _no('Too close to another campfire.');
    if (cabinAt(p.x, p.y, 120) != null) return _no('Too close to a cabin.');
    if (resNear(p.x, p.y).any((r) => hypot(r.x - p.x, r.y - p.y) < 140)) return _no('Too close to a tree, rock, bush or ore. Find a clearer spot.');
    p.slots.removeAt(i);
    fires.add(Fire(p.x, p.y, n, fuel: 120));
    if (n > 0) events.add(DidEv(p.id, 'camp'));
    events.add(BuildEv(p.x, p.y));
    return _yes('Campfire lit! Feed it wood to keep it burning.');
  }

  void _stepSharks(double dt) {
    for (final b in boats) {
      if (b.riders.isEmpty || sharks.any((s) => s.target == b) || _rnd.nextDouble() > dt / 45 || nearestShore(b.x, b.y).$2 < 700) continue;
      final a = _rnd.nextDouble() * tau, d = 650 + _rnd.nextDouble() * 250, x = b.x + math.cos(a) * d, y = b.y + math.sin(a) * d;
      if (!isWater(x, y)) continue;
      sharks.add(Shark(_nextId++, x, y, a + math.pi, b));
      _tellRiders(b, '🦈 A shark fin! Keep moving, or get to shore.');
    }
    for (final s in sharks) {
      if (s.out >= 0) {
        s.out += dt;
        continue;
      }
      s.ttl -= dt;
      s.cd -= dt;
      s.bite -= dt;
      s.slow -= dt;
      final b = s.target;
      if (!boats.contains(b) || b.riders.isEmpty || s.ttl <= 0 || nearestShore(b.x, b.y).$2 < 450) {
        s.out = 0;
        continue;
      }
      final dx = b.x - s.x, dy = b.y - s.y, d = math.max(.01, hypot(dx, dy));
      s.facing = math.atan2(dy, dx);
      if (d > 70) {
        final v = s.slow > 0 ? 205 * .7 : 205.0, nx = s.x + dx / d * v * dt, ny = s.y + dy / d * v * dt;
        if (isWater(nx, ny)) {
          s.x = nx;
          s.y = ny;
        }
      } else if (s.cd <= 0) {
        s.cd = 4;
        s.bite = .4;
        s.slow = 1;
        b.life -= b.def.life * .25;
        events.add(BiteEv(b));
      }
    }
    sharks.removeWhere((s) => s.out > sharkLeave);
  }

  // ---- fish ----
  void _stepPools(double dt) {
    pools.removeWhere((q) => q.left <= 0 || (q.ttl -= dt) <= 0);
    if ((_poolT -= dt) > 0) return;
    _poolT = 2 + _rnd.nextDouble() * 3;
    final k0 = _rnd.nextDouble(), kind = k0 < .06 ? 3 : k0 < .32 ? 2 : 1, fish = kind == 3 ? 1 + _rnd.nextInt(2) : kind == 2 ? 2 + _rnd.nextInt(2) : 3 + _rnd.nextInt(3);
    if (_rnd.nextDouble() < .6) {
      final i = _rnd.nextInt(islands.length), s = islands[i];
      if (pools.where((q) => q.isl == i).length >= 4) return;
      final a = _rnd.nextDouble() * tau, d = edgeR(s, a) + 40 + _rnd.nextDouble() * 60, x = s.x + math.cos(a) * d, y = s.y + math.sin(a) * d;
      if (!isWater(x, y) || pools.any((q) => hypot(q.x - x, q.y - y) < 250)) return;
      pools.add(Pool(_nextId++, i, x, y, kind, fish, 200 + _rnd.nextDouble() * 200));
    } else {
      final up = _up.toList();
      if (up.isEmpty || pools.where((q) => q.isl < 0).length >= 8) return;
      final p = up[_rnd.nextInt(up.length)], a = _rnd.nextDouble() * tau, d = 700 + _rnd.nextDouble() * 2200, x = p.x + math.cos(a) * d, y = p.y + math.sin(a) * d;
      if (hypot(x, y) > worldR || nearestShore(x, y).$2 < 250 || pools.any((q) => hypot(q.x - x, q.y - y) < 400)) return;
      pools.add(Pool(_nextId++, -1, x, y, kind, fish, 300 + _rnd.nextDouble() * 200));
    }
  }

  Pool? _poolNear(Player p) {
    Pool? best;
    var bd = 150.0;
    for (final q in pools) {
      final d = hypot(p.x - q.x, p.y - q.y);
      if (d < bd) {
        bd = d;
        best = q;
      }
    }
    return best;
  }

  void _castAt(Player p, Pool q) {
    p.fishing = q;
    p._fishAt = time;
    events.add(FishEv(p.id, q));
  }

  bool tooFarToFish(Player p, Pool q) => hypot(p.x - q.x, p.y - q.y) > 260;

  /// The reeling-in game is over.
  Result fishDone(Player p, bool caught) {
    final q = p.fishing;
    p.fishing = null;
    if (q == null) return _no('');
    if (!pools.contains(q) || q.left <= 0) return _no('The fish swam away.');
    if (!caught || time - p._fishAt < 2.5 || tooFarToFish(p, q)) return _no('It got away!');
    q.left--;
    final k = [DropKind.fish1, DropKind.fish2, DropKind.fish3][q.kind - 1];
    p.lastFish = k;
    p.bag[k] = math.min(bagMax, p.bag[k]! + 1);
    events.add(DidEv(p.id, 'fish'));
    return _yes('You caught a ${k.title.toLowerCase()}! ${q.left > 0 ? '${q.left} more in this pool.' : 'That was the last fish here.'} Cook it in a pot.');
  }
}

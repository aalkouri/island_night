// Everything that moves and is not a player: the night's aliens, raiders, wolves, boars, and the animals that run away.
// Ported from nightSpawns, stepWolves, stepRabbits and the alien part of tick in server.js (home island only so far).
part of 'world.dart';

enum MobKind {
  alien('Aliens', '👾', 3), spitter('Spitters', '🤢', 6), brute('Brutes', '👹', 10), charger('Chargers', '🐕', 12),
  villager('Villagers', '🗡️', 5), archer('Villager archers', '🏹', 5),
  wolf('Wolves', '🐺', 4), boar('Boars', '🐗', 6), rabbit('Rabbits', '🐇', 1), penguin('Penguins', '🐧', 1);

  const MobKind(this.title, this.emoji, this.xp);
  final String title, emoji;
  final int xp;
  bool get night => index <= charger.index; // born of the night: kept out by firelight, gone at dawn
  bool get raider => this == villager || this == archer;
  bool get beast => this == wolf || this == boar; // hunts anyone who comes close
  bool get prey => this == rabbit || this == penguin;
}

class _Beast {
  const _Beast(this.hp, this.dmg, this.run, this.reach, this.cd, this.see, this.walk, this.count);
  final double hp, dmg, run, reach, cd, see, walk;
  final int count;
}

const _beasts = {MobKind.wolf: _Beast(45, 9, 132, 30, 1, 300, 30, 10), MobKind.boar: _Beast(70, 12, 125, 34, 1.1, 340, 28, 8)};

class _Prey {
  const _Prey(this.run, this.walk, this.see, this.count);
  final double run, walk, see;
  final int count;
}

const _preys = {MobKind.rabbit: _Prey(95, 28, 260, 20), MobKind.penguin: _Prey(70, 22, 200, 8)};

class Mob {
  Mob(this.id, this.kind, this.x, this.y, this.hp, {this.speed = 0, this.dmg = 0, this.reach = 28, this.stop = 20, this.atkCd = 1}) : maxHp = hp, hx = x, hy = y;
  final int id;
  final MobKind kind;
  double x, y, hp, facing = 0, cd = 0, bite = 0, aim = 0, shotCd = 0, spikeT = 0, trapT = 0, blockT = 0, wallT = 0;
  Struct? wall; // the one it is breaking
  double get rad => kind == MobKind.charger ? 36 : 12;
  final double maxHp, hx, hy, speed, dmg, reach, stop, atkCd;
  int state = 0; // beasts: 0 roaming, 1 chasing, 2 running home
  int target = 0, side = 0;
  double wait = 0, wander = 0, homeT = 0;
  bool sit = true, running = false, gone = false;
}

class Shot {
  Shot(this.x, this.y, this.vx, this.vy, this.dmg, this.ttl, {this.glob = false});
  double x, y, vx, vy, ttl, lastD = 0;
  final double dmg;
  final bool glob; // a spitter's slow ball of acid: bends toward you once when it gets close
  int homing = 0;
}

const double _comeAshore = 950, _leash = 1100, _giveUp = 520, _knock = 900, _stun = .6;

extension Creatures on World {
  Mob _add(MobKind k, double x, double y, double hp, {double speed = 0, double dmg = 0, double reach = 28, double stop = 20, double atkCd = 1}) {
    final m = Mob(_nextId++, k, x, y, hp, speed: speed, dmg: dmg, reach: reach, stop: stop, atkCd: atkCd);
    mobs.add(m);
    return m;
  }

  Iterable<Player> get _up => players.where((p) => !p.down);

  (Player?, double) _nearestPlayer(double x, double y, [double within = 1e9]) {
    Player? best;
    for (final p in _up) {
      final d = hypot(p.x - x, p.y - y);
      if (d < within) {
        within = d;
        best = p;
      }
    }
    return (best, within);
  }

  bool _someoneWithin(double x, double y, double r) => players.any((p) => hypot(p.x - x, p.y - y) < r);

  void _stepMobs(double dt) {
    if (phase == 2) _nightSpawns(dt);
    if ((_preyT -= dt) <= 0) {
      final first = !_stocked;
      _preyT = 6;
      for (final e in _preys.entries) {
        _stock(e.key, e.value.count, first, 500);
      }
    }
    if ((_beastT -= dt) <= 0) {
      final first = !_stocked;
      _beastT = 40;
      for (final e in _beasts.entries) {
        _stock(e.key, e.value.count, first, 600);
      }
    }
    _stocked = true;
    for (final m in mobs) {
      if (m.hp <= 0) continue;
      m.cd -= dt;
      m.bite -= dt;
      if (m.kind.prey) {
        _stepPrey(m, dt);
      } else if (m.kind.beast) {
        _stepBeast(m, dt);
      } else {
        _stepHunter(m, dt);
      }
    }
    _stepShots(dt);
    for (final m in mobs) {
      if (m.hp > 0 || m.gone) continue;
      m.gone = true;
      _loot(m);
      events.add(DeadEv(m));
    }
    mobs.removeWhere((m) => m.gone);
  }

  // ---- the night ----
  void _nightSpawns(double dt) {
    (double, double) at(double a, [double out = 0]) {
      final r = math.max(_comeAshore + out, fireRange + 30);
      return (math.cos(a) * r, math.sin(a) * r);
    }

    double any() => _rnd.nextDouble() * tau;
    var want = math.min(40, 2 + night * 2);
    if (night % 5 == 0) want = (want * 1.5).floor();
    if (night >= 4 && _chargerNight != night) {
      _chargerNight = night;
      final (x, y) = at(any());
      final m = _add(MobKind.charger, x, y, 1, speed: math.min(185, 115 + 5.0 * (night - 4)), dmg: 25, reach: 62, stop: 44);
      events.add(ChargerEv(m));
    }
    if (night % 5 == 0 && _raidNight != night) {
      _raidNight = night;
      final n = 3 + (night ~/ 5 - 1), s = 1 + .04 * (night - 1), a0 = any();
      for (var k = 0; k < n; k++) {
        final (x, y) = at(a0 + (k - (n - 1) / 2) * .22, 40);
        if (k < n ~/ 2) {
          _add(MobKind.archer, x, y, (30 * s).roundToDouble(), speed: 70, dmg: 22 * s, reach: 0, stop: 250, atkCd: 1.5);
        } else {
          _add(MobKind.villager, x, y, (45 * s).roundToDouble(), speed: 80, dmg: 18 * s, reach: 30, stop: 22, atkCd: 1.5);
        }
      }
      events.add(RaidEv());
    }
    if (mobs.where((m) => m.kind.index < MobKind.charger.index).length >= want || _rnd.nextDouble() >= dt * 2) return;
    final (x, y) = at(any());
    if (night % 5 == 0 && _rnd.nextDouble() < .2) {
      _add(MobKind.brute, x, y, 120, speed: 55, dmg: 20);
    } else if (night > 15 && _rnd.nextDouble() < math.min(.45, .2 + .02 * (night - 16))) {
      _add(MobKind.spitter, x, y, 40.0 + math.min(40, night), speed: 55, reach: 0, stop: 230).shotCd = 2 + _rnd.nextDouble() * 3;
    } else {
      _add(MobKind.alien, x, y, 30, speed: 70.0 + math.min(30, night * 2), dmg: 10);
    }
  }

  void _stepHunter(Mob a, double dt) {
    if (phase != 2 && a.kind.night) a.hp = a.kind == MobKind.charger ? 0 : a.hp - 25 * dt; // sunlight burns them
    if (a.kind == MobKind.charger && a.trapT <= 0) {
      for (final s in structs) {
        if (s.kind != StructKind.trap || s.dead || hypot(a.x - s.x, a.y - s.y) >= 34) continue;
        s.dead = true;
        a.trapT = trapSec;
        events.add(TrappedEv());
      }
    }
    if (a.trapT > 0) {
      a.trapT -= dt;
      a.cd = math.max(a.cd, .3);
      return;
    }
    // someone it can walk to; failing that, the wall round someone who has shut themselves in
    Player? tgt;
    Struct? wall;
    var bd = 1e9, sealedD = 1e9;
    List<Struct>? sealed;
    for (final p in _up) {
      final d = hypot(p.x - a.x, p.y - a.y), e = _enclosure(p);
      if (e != null) {
        if (d < sealedD) {
          sealedD = d;
          sealed = e;
        }
      } else if (d < bd) {
        bd = d;
        tgt = p;
      }
    }
    if (tgt == null && sealed != null) wall = _nearWall(sealed, a.x, a.y);
    if (tgt != null) wall = _busyWall(a, dt);
    final (wx, wy, wr) = wall?.solidAt(a.x, a.y) ?? (0.0, 0.0, 0.0);
    final has = tgt != null || wall != null;
    var slow = 0.0;
    for (final p in _up) {
      if (p.cls.slow > slow && hypot(p.x - a.x, p.y - a.y) < 110) slow = p.cls.slow;
    }
    final sp = a.speed * (1 - slow), tx = wall != null ? wx : tgt?.x ?? 0, ty = wall != null ? wy : tgt?.y ?? 0, d = math.max(1.0, hypot(tx - a.x, ty - a.y));
    if (has) a.facing = math.atan2(ty - a.y, tx - a.x);
    var mx = (tx - a.x) / d, my = (ty - a.y) / d;
    final ring = fireRange, fd = math.max(1.0, hypot(a.x, a.y));
    if (a.kind.night && ring > 0 && fd < ring + 70) {
      // the firelight is a wall to them: slide round it the short way
      final ux = a.x / fd, uy = a.y / fd;
      if (mx * ux + my * uy < .15) {
        final cr = ux * my - uy * mx;
        if (cr.abs() > .25) {
          a.side = cr >= 0 ? 1 : -1;
        } else if (a.side == 0) {
          a.side = _rnd.nextBool() ? 1 : -1;
        }
        mx = -uy * a.side;
        my = ux * a.side;
      }
    }
    var blocked = false;
    if (tgt != null && wall == null) {
      final (b, px, py) = _pathStep(tgt, a.x, a.y);
      blocked = b;
      if (px != 0 || py != 0) {
        mx = px;
        my = py;
      }
      _stuckBehind(a, b, dt);
    }
    if (a.kind == MobKind.spitter && has && !blocked && d < 440 && (a.shotCd -= dt) <= 0) {
      a.shotCd = 4 + _rnd.nextDouble() * 3;
      shots.add(Shot(a.x, a.y, math.cos(a.facing) * 150, math.sin(a.facing) * 150, 12 + math.min(12, (night - 16) * .5), 4.5, glob: true));
    }
    var stay = false;
    if (a.kind == MobKind.archer) {
      if (a.shotCd > 0) a.shotCd -= dt;
      if (has && !blocked && d <= 290 && a.shotCd <= 0) {
        stay = true;
        if ((a.aim += dt) >= 1.5) {
          shots.add(Shot(a.x, a.y, math.cos(a.facing) * 520, math.sin(a.facing) * 520, a.dmg, 1.3));
          a.aim = 0;
          a.shotCd = 2.6;
        }
      } else {
        a.aim = 0;
      }
    }
    if (!stay && (blocked || d > a.stop)) {
      a.x += mx * sp * dt;
      a.y += my * sp * dt;
    }
    final (outX, outY) = _outOfStructs(a.x, a.y, a.rad);
    a.x = outX;
    a.y = outY;
    if (a.kind.night && ring > 0) {
      final q = math.max(1.0, hypot(a.x, a.y));
      if (q < ring) {
        a.x *= ring / q;
        a.y *= ring / q;
      }
    }
    if (wall != null) {
      if (a.kind != MobKind.archer && hypot(wx - a.x, wy - a.y) - wr < a.reach + a.rad && a.cd <= 0) {
        a.cd = a.atkCd;
        a.bite = .25;
        _hitWall(wall, a.dmg);
      }
      return;
    }
    if (tgt == null || hypot(tx - a.x, ty - a.y) >= a.reach || a.cd > 0 || (a.kind.night && hypot(tgt.x, tgt.y) < ring)) return;
    a.cd = a.atkCd;
    a.bite = .25;
    hurt(tgt, a.dmg);
    if (a.kind == MobKind.charger) {
      final kx = tgt.x - a.x, ky = tgt.y - a.y, kl = math.max(1.0, hypot(kx, ky));
      tgt.kx = kx / kl;
      tgt.ky = ky / kl;
      tgt.kt = 0; // sent flying
      a.cd = 1.3;
      events.add(SlamEv());
    }
  }

  void _stepShots(double dt) {
    shots.removeWhere((w) {
      if (w.glob && w.homing != 2) {
        final (tp, td) = _nearestPlayer(w.x, w.y, 150);
        if (tp != null) {
          final cur = math.atan2(w.vy, w.vx), df = angDiff(math.atan2(tp.y - w.y, tp.x - w.x), cur);
          if (w.homing == 0 && df.abs() < 1.2) {
            w.homing = 1;
            w.lastD = td;
          }
          if (w.homing == 1) {
            if (td > w.lastD + .3) {
              w.homing = 2; // going away again: that was its one try
            } else {
              final na = cur + df.clamp(-dt, dt), sp = hypot(w.vx, w.vy);
              w.vx = math.cos(na) * sp;
              w.vy = math.sin(na) * sp;
              w.lastD = td;
            }
          }
        } else if (w.homing == 1) {
          w.homing = 2;
        }
      }
      w.x += w.vx * dt;
      w.y += w.vy * dt;
      if ((w.ttl -= dt) <= 0) return true;
      for (final s in structs) {
        if (!s.solid || s.far(w.x, w.y)) continue;
        final (qx, qy, qr) = s.solidAt(w.x, w.y);
        if (hypot(w.x - qx, w.y - qy) >= qr) continue;
        _hitWall(s, w.dmg);
        return true;
      }
      for (final p in _up) {
        if (hypot(p.x - w.x, p.y - w.y) < 18) {
          hurt(p, w.dmg);
          return true;
        }
      }
      return false;
    });
  }

  // ---- animals ----
  bool _belongs(MobKind k, double x, double y) => switch (k) { MobKind.wolf || MobKind.penguin => inSnow(x, y), MobKind.boar => !inSnow(x, y), _ => true };

  void _stock(MobKind k, int want, bool fill, double clear) {
    var have = mobs.where((m) => m.kind == k).length;
    for (var n = 0; n < (fill ? want : 1) && have < want; n++) {
      for (var t = 0; t < 40; t++) {
        double x, y;
        if (k == MobKind.wolf || k == MobKind.penguin) {
          final a = snowA + (_rnd.nextDouble() - .5) * 1.3, d = k == MobKind.wolf ? 1300 + _rnd.nextDouble() * (homeR - 1500) : math.sqrt(_rnd.nextDouble()) * (homeR - 70);
          x = math.cos(a) * d;
          y = math.sin(a) * d;
        } else {
          final min = k == MobKind.boar ? campR(3) + 700 : campR(3) + 60, a = _rnd.nextDouble() * tau, d = min + math.sqrt(_rnd.nextDouble()) * (homeR - min - (k == MobKind.boar ? 400 : 70));
          x = math.cos(a) * d;
          y = math.sin(a) * d;
        }
        if (!_belongs(k, x, y) || _someoneWithin(x, y, clear) || hypot(x, y) < fireRange + 80) continue;
        final b = _beasts[k], m = _add(k, x, y, b?.hp ?? 1, dmg: b?.dmg ?? 0, reach: b?.reach ?? 0, atkCd: b?.cd ?? 1);
        m.facing = _rnd.nextDouble() * tau;
        have++;
        break;
      }
    }
  }

  void _stepPrey(Mob b, double dt) {
    final c = _preys[b.kind]!;
    Mob? foe;
    var fd = 190.0;
    for (final m in mobs) {
      if (m.hp <= 0 || !(m.kind.beast || m.kind.night)) continue;
      final d = hypot(m.x - b.x, m.y - b.y);
      if (d < fd) {
        fd = d;
        foe = m;
      }
    }
    final (near, nd) = foe == null ? _nearestPlayer(b.x, b.y, c.see) : (null, 0.0);
    double dx, dy, spd;
    b.running = foe != null || near != null;
    if (foe != null || near != null) {
      final fx = foe?.x ?? near!.x, fy = foe?.y ?? near!.y, d = math.max(.01, foe != null ? fd : nd);
      dx = (b.x - fx) / d;
      dy = (b.y - fy) / d;
      spd = c.run * (foe != null ? 1.1 : 1);
      b.sit = false;
      b.wait = 0;
    } else {
      if ((b.wait -= dt) <= 0) {
        b.wait = 1 + _rnd.nextDouble() * 2.5;
        b.sit = _rnd.nextDouble() < .45;
        b.wander = !_belongs(b.kind, b.x, b.y) || hypot(b.x - b.hx, b.y - b.hy) > 350 ? math.atan2(b.hy - b.y, b.hx - b.x) + _rnd.nextDouble() - .5 : _rnd.nextDouble() * tau;
      }
      if (b.sit) return;
      dx = math.cos(b.wander);
      dy = math.sin(b.wander);
      spd = c.walk;
    }
    var nx = b.x + dx * spd * dt, ny = b.y + dy * spd * dt;
    final d = hypot(nx, ny);
    const lim = homeR - 45;
    if (d > lim) {
      // at the shore: run along the coast, whichever way leads away
      final ux = nx / d, uy = ny / d;
      var tx = -uy, ty = ux;
      final dot = tx * dx + ty * dy;
      if (dot < -.05 || (dot.abs() <= .05 && b.side < 0)) {
        tx = -tx;
        ty = -ty;
      }
      b.side = tx == -uy ? 1 : -1;
      nx = b.x + tx * spd * dt;
      ny = b.y + ty * spd * dt;
      final e = hypot(nx, ny);
      if (e > lim) {
        nx *= lim / e;
        ny *= lim / e;
      }
      dx = tx;
      dy = ty;
      if (!b.running) b.wander = math.atan2(ty, tx);
    }
    if (hypot(nx, ny) < 75) return; // not into the fire
    if (!_belongs(b.kind, nx, ny) && _belongs(b.kind, b.x, b.y)) {
      b.wander = math.atan2(b.hy - b.y, b.hx - b.x);
      return;
    }
    b.x = nx;
    b.y = ny;
    b.facing = math.atan2(dy, dx);
  }

  /// Different kinds of animal hunt each other while no player is about. True = it spent this step on that.
  bool _animalFight(Mob w, _Beast b, double dt) {
    if (w.state != 0 || _nearestPlayer(w.x, w.y, 380).$1 != null) return false;
    Mob? t;
    var bd = 280.0;
    for (final m in mobs) {
      if (m.hp <= 0 || m.kind == w.kind || !(m.kind.beast || m.kind.prey)) continue;
      final d = hypot(m.x - w.x, m.y - w.y);
      if (d < bd) {
        bd = d;
        t = m;
      }
    }
    if (t == null) return false;
    final d = math.max(1.0, bd), ux = (t.x - w.x) / d, uy = (t.y - w.y) / d;
    w.facing = math.atan2(uy, ux);
    if (d > b.reach + (t.kind.prey ? 8 : 12)) {
      final nx = w.x + ux * b.run * dt, ny = w.y + uy * b.run * dt;
      if (_belongs(w.kind, nx, ny) && hypot(nx, ny) < homeR - 45) {
        w.x = nx;
        w.y = ny;
      }
    } else if (w.cd <= 0) {
      w.cd = b.cd;
      w.bite = .25;
      t.hp -= b.dmg;
    }
    return true;
  }

  void _stepBeast(Mob w, double dt) {
    final b = _beasts[w.kind]!;
    if (_animalFight(w, b, dt)) return;
    var dx = 0.0, dy = 0.0, spd = 0.0;
    final home = hypot(w.x - w.hx, w.y - w.hy);
    if (w.state == 2) {
      w.homeT += dt;
      final re = w.homeT >= 3 ? _nearestPlayer(w.x, w.y, b.see).$1 : null;
      if (re != null) {
        w.state = 1;
        w.target = re.id;
        w.homeT = 0;
      } else if (home < 40) {
        w.state = 0;
        w.wait = w.homeT = 0;
      } else {
        dx = (w.hx - w.x) / home;
        dy = (w.hy - w.y) / home;
        spd = b.run;
      }
    }
    if (w.state != 2) {
      Player? tg;
      if (w.state == 1) {
        for (final p in _up) {
          if (p.id == w.target && hypot(p.x - w.x, p.y - w.y) <= _giveUp) tg = p;
        }
      }
      tg ??= _nearestPlayer(w.x, w.y, b.see).$1;
      if (tg != null) {
        if (w.state != 1) events.add(GrowlEv(w.x, w.y));
        w.state = 1;
        w.target = tg.id;
        final enc = _enclosure(tg), wall = enc != null ? _nearWall(enc, w.x, w.y) : _busyWall(w, dt); // walled in: go for the nearest wall
        final (tx, ty, tr) = wall?.solidAt(w.x, w.y) ?? (tg.x, tg.y, 0.0);
        final d = math.max(1.0, hypot(tx - w.x, ty - w.y));
        dx = (tx - w.x) / d;
        dy = (ty - w.y) / d;
        if (wall == null) {
          final (blocked, px, py) = _pathStep(tg, w.x, w.y);
          if (px != 0 || py != 0) {
            dx = px;
            dy = py;
          }
          _stuckBehind(w, blocked, dt);
        }
        if (d - tr > b.reach) {
          spd = b.run;
        } else if (w.cd <= 0) {
          w.cd = b.cd;
          w.bite = .25;
          if (wall != null) {
            _hitWall(wall, b.dmg);
          } else {
            hurt(tg, b.dmg);
          }
        }
      } else if (w.state == 1) {
        w.state = 2;
        w.homeT = 0;
        return;
      } else {
        if ((w.wait -= dt) <= 0) {
          w.wait = 1.5 + _rnd.nextDouble() * 3;
          w.sit = _rnd.nextBool();
          w.wander = home > 260 ? math.atan2(w.hy - w.y, w.hx - w.x) : _rnd.nextDouble() * tau;
        }
        if (!w.sit) {
          dx = math.cos(w.wander);
          dy = math.sin(w.wander);
          spd = b.walk;
        }
      }
    }
    if (dx != 0 || dy != 0) w.facing = math.atan2(dy, dx);
    if (spd == 0) return;
    var nx = w.x + dx * spd * dt, ny = w.y + dy * spd * dt;
    if (w.state != 2 && !_belongs(w.kind, nx, ny)) {
      // a chase ends at the edge of its own ground
      if (w.state == 1) {
        w.state = 2;
        w.homeT = 0;
      } else {
        w.sit = true;
      }
      return;
    }
    if (w.state != 2 && hypot(nx - w.hx, ny - w.hy) > _leash) {
      w.state = 2;
      w.homeT = 0;
      return;
    }
    final q = hypot(nx, ny);
    if (q > homeR - 45) {
      nx *= (homeR - 45) / q;
      ny *= (homeR - 45) / q;
    }
    final (outX, outY) = _outOfStructs(nx, ny, 12);
    w.x = outX;
    w.y = outY;
  }

  // ---- fighting ----
  void hurt(Player p, double dmg) {
    if (p.down) return;
    p.hp -= dmg;
    events.add(HurtEv(p.id));
    if (p.hp > 0) return;
    p.hp = 0;
    p.down = true;
    events.add(DownEv(p.id));
  }

  void _attack(Player p) {
    final c = p.cls;
    p.hitWait = c.cd;
    final spear = p.gear.contains('spear');
    Mob? best;
    var bd = 1e9;
    for (final m in mobs) {
      if (m.hp <= 0 || m.kind == MobKind.charger) continue; // the Charger cannot be hurt
      final d = hypot(m.x - p.x, m.y - p.y), off = angDiff(math.atan2(m.y - p.y, m.x - p.x), p.facing).abs();
      // in reach; or with the spear, a bit further straight ahead
      final ok = d < c.range ? !p.input.aiming || off < 1.15 : spear && d <= c.range + 30 && off < .6;
      if (!ok || d >= bd) continue;
      bd = d;
      best = m;
    }
    final a = best == null ? p.facing : math.atan2(best.y - p.y, best.x - p.x);
    events.add(SwingEv(p.id, a, spear ? 'spear' : 'sword'));
    if (best == null) return;
    if (best.kind.prey) {
      best.hp = 0;
    } else {
      best.hp -= (c.dmg + (spear ? 6 : 0)) * (_rnd.nextDouble() < c.crit ? 2 : 1);
      final d = math.max(1.0, bd);
      best.x += (best.x - p.x) / d * c.knock;
      best.y += (best.y - p.y) / d * c.knock;
      if (best.kind.beast) {
        best.state = 1;
        best.target = p.id;
      }
      if (best.hp > 0) events.add(MobHitEv(best));
    }
    if (best.hp > 0) return;
    kills[best.kind] = (kills[best.kind] ?? 0) + 1;
    _gainXp(p, best.kind.xp);
    if (!best.kind.prey && ++p.kills % 10 == 0) _award(p, 1, 'kills');
  }

  void _loot(Mob m) {
    void drop(DropKind k, double spread) {
      final a = _rnd.nextDouble() * tau, d = 8 + _rnd.nextDouble() * spread;
      _pending.add(_Pending(k, m.x + math.cos(a) * d, m.y + math.sin(a) * d, .2));
    }

    switch (m.kind) {
      case MobKind.rabbit || MobKind.penguin:
        drop(DropKind.meat, 18);
        if (m.kind == MobKind.rabbit && _rnd.nextDouble() < .1) drop(DropKind.foot, 18);
      case MobKind.wolf:
        for (var i = _rnd.nextBool() ? 2 : 1; i > 0; i--) {
          drop(DropKind.meat, 18);
        }
        if (_rnd.nextDouble() < .15) drop(DropKind.pelt, 18);
      case MobKind.boar:
        for (var i = 2 + _rnd.nextInt(3); i > 0; i--) {
          drop(DropKind.meat, 18);
        }
      default:
        if (m.kind != MobKind.charger && _rnd.nextDouble() < .03) drop(DropKind.diamond, 4);
    }
  }
}

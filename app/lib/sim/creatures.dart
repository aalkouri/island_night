// Everything that moves and is not a player: the night's aliens, raiders, wolves, boars, and the animals that run away.
// Ported from nightSpawns, stepWolves, stepVulture, stepRabbits and the alien part of tick in server.js.
part of 'world.dart';

enum MobKind {
  alien('Aliens', '👾', 3), spitter('Spitters', '🤢', 6), brute('Brutes', '👽', 10), charger('Chargers', '🛸', 12),
  villager('Villagers', '🗡️', 5), archer('Villager archers', '🏹', 5), mage('Cult mages', '🔥', 12), zealot('Zealots', '🛡️', 22),
  wolf('Wolves', '🐺', 4), boar('Boars', '🐗', 6), rabbit('Rabbits', '🐇', 1), penguin('Penguins', '🐧', 1),
  alpha('Alpha wolves', '🐺', 14), bear('Bears', '🐻', 40), mammoth('Mammoths', '🦣', 80), golem('Lava golems', '🗿', 25), imp('Lava imps', '😈', 5), vulture('Vultures', '🦅', 8),
  scorpion('Scorpions', '🦂', 1), salamander('Salamanders', '🦎', 1);

  const MobKind(this.title, this.emoji, this.xp);
  final String title, emoji;
  final int xp;
  bool get night => index <= charger.index; // born of the night: kept out by firelight, gone at dawn
  bool get raider => this == villager || this == archer || this == mage || this == zealot; // people: they do not burn at dawn
  bool get shoots => this == archer || this == mage;
  bool get beast => _beasts.containsKey(this); // hunts anyone who comes close
  bool get animal => beast || this == vulture;
  bool get prey => _preys.containsKey(this);
  bool get big => this == bear || this == mammoth;
  bool get heavy => big || this == golem; // hard to knock back
  /// The ground it lives on.
  String get biome => switch (this) { wolf || alpha || bear || mammoth || penguin => 's', golem || imp || salamander => 'l', scorpion || vulture => 'd', _ => 'f' };
}

class _Beast {
  const _Beast(this.hp, this.dmg, this.run, this.reach, this.cd, this.see, this.walk, [this.count = 0, this.outer = 0]);
  final double hp, dmg, run, reach, cd, see, walk;
  final int count, outer; // how many on home, and on another island as big as home that has its ground (0: comes with the wolves)
}

const _beasts = {
  MobKind.wolf: _Beast(45, 9, 132, 30, 1, 300, 30, 10, 14), MobKind.boar: _Beast(70, 12, 125, 34, 1.1, 340, 28, 8, 5),
  MobKind.golem: _Beast(360, 30, 70, 54, 1.9, 420, 18, 0, 3), MobKind.imp: _Beast(45, 10, 150, 30, .9, 460, 55, 0, 7),
  MobKind.alpha: _Beast(100, 16, 150, 37.5, 1, 300, 30), MobKind.bear: _Beast(500, 35, 105, 46, 1.3, 330, 26), MobKind.mammoth: _Beast(2000, 50, 80, 64, 2, 280, 20),
};

class _Prey {
  const _Prey(this.run, this.walk, this.see, this.count, this.outer);
  final double run, walk, see;
  final int count, outer;
}

const _preys = {MobKind.rabbit: _Prey(95, 28, 260, 20, 8), MobKind.penguin: _Prey(70, 22, 200, 8, 10), MobKind.scorpion: _Prey(85, 26, 220, 0, 14), MobKind.salamander: _Prey(105, 32, 250, 0, 10)};

class Mob {
  Mob(this.id, this.kind, this.x, this.y, this.hp, {this.speed = 0, this.dmg = 0, this.reach = 28, this.stop = 20, this.atkCd = 1, this.isl = 0}) : maxHp = hp, hx = x, hy = y;
  final int id, isl;
  final MobKind kind;
  double stunT = 0, slowT = 0, oa = 0, t = 0; // oa, t: a vulture's circling angle and timer
  bool air = false; // flying: cannot be hit
  double x, y, hp, facing = 0, cd = 0, bite = 0, aim = 0, shotCd = 0, spikeT = 0, trapT = 0, blockT = 0, wallT = 0;
  Struct? wall; // the one it is breaking
  Village? village; // where it lives (none: raiders)
  bool chase = false;
  double get rad => kind == MobKind.charger ? 36 : kind.heavy ? 26 : kind == MobKind.zealot ? 15 : 12;
  double hx, hy;
  final double maxHp, speed, dmg, reach, stop, atkCd;
  int state = 0; // beasts: 0 roaming, 1 chasing, 2 running home
  int target = 0, side = 0;
  double wait = 0, wander = 0, homeT = 0;
  bool sit = true, running = false, gone = false;
}

class Shot {
  Shot(this.x, this.y, this.vx, this.vy, this.dmg, this.ttl, {this.glob = false, this.fire = false});
  double x, y, vx, vy, ttl, lastD = 0;
  final double dmg;
  final bool fire; // a mage's fireball
  final bool glob; // a spitter's slow ball of acid: bends toward you once when it gets close
  int homing = 0;
}

const double _comeAshore = 950, _leash = 1100, _giveUp = 520, _knock = 900, _stun = .6;

extension Creatures on World {
  Mob _add(MobKind k, double x, double y, double hp, {double speed = 0, double dmg = 0, double reach = 28, double stop = 20, double atkCd = 1, int isl = 0}) {
    final m = Mob(_nextId++, k, x, y, hp, speed: speed, dmg: dmg, reach: reach, stop: stop, atkCd: atkCd, isl: isl);
    mobs.add(m);
    return m;
  }

  Iterable<Player> get _up => players.where((p) => !p.down);

  /// The nearest player a creature of this island can go after (not one at sea).
  (Player?, double) _nearestPlayer(int isl, double x, double y, [double within = 1e9]) {
    Player? best;
    for (final p in _up) {
      if (p.isl != isl || p.boat != null) continue;
      final d = hypot(p.x - x, p.y - y);
      if (d < within) {
        within = d;
        best = p;
      }
    }
    return (best, within);
  }

  (Player?, double) _nearestTo(double x, double y, double within) {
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

  bool _has(int i, String biome) {
    final b = islands[i].b;
    return i == 0 ? biome == 'f' || biome == 's' : biome == 'f' || b == biome || (b == 'm' && (biome == 's' || biome == 'd'));
  }

  /// How many an island holds: the number in the table is for one as big as home.
  int _scale(int i, int n) => n == 0 ? 0 : math.max(1, jsRound(n * islandFull(islands[i])));

  void _findActive(double dt) {
    if ((_activeT -= dt) > 0) return;
    _activeT = 1;
    _active = {
      for (final (i, s) in islands.indexed)
        if (players.any((p) => hypot(p.x - s.x, p.y - s.y) < s.r * shapeMax + 2600 && hypot(p.x - s.x, p.y - s.y) - edgeRat(s, p.x, p.y) < 2600)) i
    };
    final gone = _stocked.difference(_active);
    _leaveVillages();
    if (gone.isNotEmpty) {
      mobs.removeWhere((m) => gone.contains(m.isl) && (m.kind.animal || m.kind.prey));
      _stocked.removeAll(gone);
    }
    if (_active.difference(_stocked).isNotEmpty) _preyT = _beastT = 0; // somewhere new: fill it now
  }

  void _stepMobs(double dt) {
    _findActive(dt);
    if (phase == 2) {
      for (final i in _active) {
        if (i == 0 || _up.any((p) => p.isl == i)) _nightSpawns(i, dt);
      }
    }
    final prey = (_preyT -= dt) <= 0, beast = (_beastT -= dt) <= 0;
    if (prey) _preyT = 6;
    if (beast) _beastT = 40;
    for (final i in _active) {
      final first = !_stocked.contains(i);
      if (prey) {
        for (final e in _preys.entries) {
          if (_has(i, e.key.biome)) _stock(i, e.key, i == 0 ? e.value.count : _scale(i, e.value.outer * (islands[i].b == 'f' ? 2 : 1)), first, 500);
        }
      }
      if (beast) {
        for (final e in _beasts.entries) {
          if (_has(i, e.key.biome)) _stock(i, e.key, i == 0 ? e.value.count : _scale(i, e.value.outer * (islands[i].b == 'f' ? 2 : 1)), first, 600);
        }
        if (i > 0 && _has(i, 'd')) _stock(i, MobKind.vulture, _scale(i, 4), first, 900);
      }
    }
    if (beast) _fillVillages();
    if (prey && beast) _stocked.addAll(_active);
    for (final m in mobs) {
      if (m.hp <= 0) continue;
      m.cd -= dt;
      m.bite -= dt;
      if (m.kind.prey) {
        _stepPrey(m, dt);
      } else if (m.kind.beast) {
        _stepBeast(m, dt);
      } else if (m.kind == MobKind.vulture) {
        _stepVulture(m, dt);
      } else if (m.stunT > 0) {
        m.stunT -= dt;
        m.cd = math.max(m.cd, .3);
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
  void _nightSpawns(int i, double dt) {
    final s = islands[i], home = i == 0;
    /// Just outside the light at home; at the shore of another island; never inside a campfire's ring.
    (double, double) at(double a, [double out = 0]) {
      final r = home ? math.max(_comeAshore + out, fireRange + 30) : edgeR(s, a) - 40;
      var x = s.x + math.cos(a) * r, y = s.y + math.sin(a) * r;
      for (final f in fires) {
        final r0 = f.ring + 30, dx = x - f.x, dy = y - f.y, d = math.max(.01, hypot(dx, dy));
        if (home || f.isl != i || d >= r0) continue;
        x = f.x + dx / d * r0;
        y = f.y + dy / d * r0;
      }
      return home ? (x, y) : _ashore(s, x, y, 40);
    }

    double any() => _rnd.nextDouble() * tau;
    var want = math.min(40, 2 + night * 2);
    if (night % 5 == 0) want = (want * 1.5).floor();
    if (!home) want = math.max(2, jsRound(want * (s.r / homeR).clamp(.15, 1)));
    if (night >= 4 && _chargerNight[i] != night) {
      _chargerNight[i] = night;
      final (x, y) = at(any());
      final m = _add(MobKind.charger, x, y, 1, speed: math.min(185, 115 + 5.0 * (night - 4)), dmg: 25, reach: 62, stop: 44, isl: i);
      events.add(ChargerEv(m));
    }
    if (night % 5 == 0 && _raidNight[i] != night) {
      _raidNight[i] = night;
      final n = 3 + (night ~/ 5 - 1), st = 1 + .04 * (night - 1), a0 = any();
      for (var k = 0; k < n; k++) {
        final (x, y) = at(a0 + (k - (n - 1) / 2) * (home ? .22 : .5), 40);
        if (k < n ~/ 2) {
          _add(MobKind.archer, x, y, (30 * st).roundToDouble(), speed: 70, dmg: 22 * st, reach: 0, stop: 250, atkCd: 1.5, isl: i);
        } else {
          _add(MobKind.villager, x, y, (45 * st).roundToDouble(), speed: 80, dmg: 18 * st, reach: 30, stop: 22, atkCd: 1.5, isl: i);
        }
      }
      events.add(RaidEv(i));
    }
    if (mobs.where((m) => m.isl == i && m.kind.index < MobKind.charger.index).length >= want || _rnd.nextDouble() >= dt * 2) return;
    final (x, y) = at(any());
    if (night % 5 == 0 && _rnd.nextDouble() < .2) {
      _add(MobKind.brute, x, y, 120, speed: 55, dmg: 20, isl: i);
    } else if (night > 15 && _rnd.nextDouble() < math.min(.45, .2 + .02 * (night - 16))) {
      _add(MobKind.spitter, x, y, 40.0 + math.min(40, night), speed: 55, reach: 0, stop: 230, isl: i).shotCd = 2 + _rnd.nextDouble() * 3;
    } else {
      _add(MobKind.alien, x, y, 30, speed: 70.0 + math.min(30, night * 2), dmg: 10, isl: i);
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
      if (p.isl != a.isl || p.boat != null) continue;
      final d = hypot(p.x - a.x, p.y - a.y), e = _enclosure(p);
      if (a.village != null && d > (a.chase ? 800 : 420)) continue; // at home they only notice you up close, and give up a long chase
      if (e != null && !(p._encCab?.inside(a.x, a.y, 10) ?? false)) {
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
    var (wx, wy, wr) = wall?.solidAt(a.x, a.y) ?? (0.0, 0.0, 0.0);
    final round = wall == null || tgt != null ? null : _round(wall, a.x, a.y); // shut in a cabin: round its walls to the door first
    if (round != null) (wx, wy) = round;
    final has = tgt != null || wall != null, home = a.village;
    if (home != null) a.chase = has;
    var slow = 0.0;
    for (final p in _up) {
      if (p.cls.slow > slow && hypot(p.x - a.x, p.y - a.y) < 110) slow = p.cls.slow;
    }
    a.slowT = math.max(0, a.slowT - dt);
    final sp = a.speed * (1 - slow) * (a.slowT > 0 ? .45 : 1) * (home != null && !has ? .6 : 1);
    final tx = wall != null ? wx : tgt?.x ?? home?.x ?? islands[a.isl].x, ty = wall != null ? wy : tgt?.y ?? home?.y ?? islands[a.isl].y, d = math.max(1.0, hypot(tx - a.x, ty - a.y));
    if (has) a.facing = math.atan2(ty - a.y, tx - a.x);
    var mx = (tx - a.x) / d, my = (ty - a.y) / d;
    final lit = a.kind.night ? litAt(a.x, a.y, 70) : null;
    if (lit != null) {
      // the firelight is a wall to them: slide round it the short way
      final fd = math.max(1.0, hypot(a.x - lit.x, a.y - lit.y)), ux = (a.x - lit.x) / fd, uy = (a.y - lit.y) / fd;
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
    if (a.kind.shoots) {
      final mage = a.kind == MobKind.mage, v = mage ? 230 : 520;
      if (a.shotCd > 0) a.shotCd -= dt;
      if (has && !blocked && d <= (mage ? 380 : 290) && a.shotCd <= 0) {
        stay = true;
        if ((a.aim += dt) >= (mage ? 1 : 1.5)) {
          shots.add(Shot(a.x, a.y, math.cos(a.facing) * v, math.sin(a.facing) * v, a.dmg, mage ? 2.6 : 1.3, fire: mage));
          a.aim = 0;
          a.shotCd = mage ? 2.4 : 2.6;
        }
      } else {
        a.aim = 0;
      }
    }
    if (!stay && (blocked || d > (home != null && !has ? 90 : a.stop))) {
      a.x += mx * sp * dt;
      a.y += my * sp * dt;
    }
    final (outX, outY) = _outOfStructs(a.x, a.y, a.rad);
    final (inX, inY) = _ashore(islands[a.isl], outX, outY, 30);
    a.x = inX;
    a.y = inY;
    if (lit != null) {
      final q = math.max(1.0, hypot(a.x - lit.x, a.y - lit.y)), ring = lit.range;
      if (q < ring) {
        a.x = lit.x + (a.x - lit.x) * ring / q;
        a.y = lit.y + (a.y - lit.y) * ring / q;
      }
    }
    if (wall != null) {
      if (a.kind != MobKind.archer && round == null && hypot(wx - a.x, wy - a.y) - wr < a.reach + a.rad && a.cd <= 0) {
        a.cd = a.atkCd;
        a.bite = .25;
        _hitWall(wall, a.dmg);
      }
      return;
    }
    if (tgt == null || hypot(tx - a.x, ty - a.y) >= a.reach || a.cd > 0 || (a.kind.night && litAt(tgt.x, tgt.y) != null)) return;
    a.cd = a.atkCd;
    a.bite = .25;
    hurt(tgt, a.dmg);
    if (a.kind == MobKind.charger) {
      final kx = tgt.x - a.x, ky = tgt.y - a.y, kl = math.max(1.0, hypot(kx, ky));
      tgt.kx = kx / kl;
      tgt.ky = ky / kl;
      tgt.kt = 0; // sent flying
      tgt.knocks++;
      a.cd = 1.3;
      events.add(SlamEv());
    }
  }

  void _stepShots(double dt) {
    shots.removeWhere((w) {
      if (w.glob && w.homing != 2) {
        final (tp, td) = _nearestTo(w.x, w.y, 150);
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
      for (final s in _solidsNear(w.x, w.y)) {
        if (!s.solid || s.far(w.x, w.y)) continue;
        final (qx, qy, qr) = s.solidAt(w.x, w.y);
        if (hypot(w.x - qx, w.y - qy) >= qr) continue;
        _hitWall(s, w.dmg);
        return true;
      }
      for (final p in _up) {
        if (p.boat == null && hypot(p.x - w.x, p.y - w.y) < 18) {
          hurt(p, w.dmg);
          return true;
        }
      }
      return false;
    });
  }

  // ---- animals ----
  bool _belongs(Mob m, double x, double y) {
    final b = m.kind.biome;
    return m.isl > 0 ? biomeAt(islands[m.isl], x, y) == b : m.kind == MobKind.rabbit || inSnow(x, y) == (b == 's');
  }

  void _stock(int i, MobKind k, int want, bool fill, double clear) {
    if (want == 0) return;
    final s = islands[i], snow = k == MobKind.wolf;
    var have = 0, bears = 0, mammoths = 0;
    for (final m in mobs) {
      if (m.isl != i) continue;
      if (m.kind == MobKind.bear) bears++;
      if (m.kind == MobKind.mammoth) mammoths++;
      if (m.kind == k || (snow && (m.kind == MobKind.alpha || m.kind.big))) have++; // (alphas, bears and mammoths take a wolf's place)
    }
    for (var n = 0; n < (fill ? want : 1) && have < want; n++) {
      for (var t = 0; t < 40; t++) {
        double x, y;
        if (i > 0) {
          final a = _rnd.nextDouble() * tau, d = math.sqrt(_rnd.nextDouble()) * (edgeR(s, a) - (k == MobKind.vulture ? 300 : k.prey ? 65 : 220));
          x = s.x + math.cos(a) * d;
          y = s.y + math.sin(a) * d;
          if (biomeAt(s, x, y) != k.biome) continue;
        } else {
          final wide = k.biome == 's', min = wide ? 0 : k == MobKind.boar ? campR(3) + 700 : campR(3) + 60, a = wide ? snowA + (_rnd.nextDouble() - .5) * 1.3 : _rnd.nextDouble() * tau;
          final d = k == MobKind.wolf ? 1300 + _rnd.nextDouble() * (homeR - 1500) : min + math.sqrt(_rnd.nextDouble()) * (homeR - min - (k == MobKind.boar ? 400 : 70));
          x = math.cos(a) * d;
          y = math.sin(a) * d;
          if (k != MobKind.rabbit && inSnow(x, y) != wide) continue;
        }
        if (_someoneWithin(x, y, clear) || litAt(x, y, 80) != null || lava.any((l) => l.isl == i && hypot(l.x - x, l.y - y) < l.r + 40)) continue;
        var kind = k;
        if (snow && i > 0) {
          // the further from home, the more alphas and bears, and the odd mammoth
          final f = ((hypot(x, y) - homeR) / (worldR - homeR)).clamp(0.0, 1.0), q = _rnd.nextDouble();
          if (mammoths < 1 && q < .07 * f) {
            kind = MobKind.mammoth;
            mammoths++;
          } else if (bears < 2 && q < .35 * f) {
            kind = MobKind.bear;
            bears++;
          } else if (_rnd.nextDouble() < .08 + .55 * f) {
            kind = MobKind.alpha;
          }
        }
        final b = _beasts[kind], vul = k == MobKind.vulture, m = _add(kind, x, y, vul ? 40 : b?.hp ?? 1, dmg: vul ? 8 : b?.dmg ?? 0, reach: b?.reach ?? 0, atkCd: b?.cd ?? 1, isl: i);
        m.facing = m.oa = _rnd.nextDouble() * tau;
        m.air = vul;
        have++;
        break;
      }
    }
  }

  /// Vultures circle high up, pick someone and circle above them, then land next to them and fight for a while.
  void _stepVulture(Mob w, double dt) {
    w.t -= dt;
    double go(double tx, double ty, double sp) {
      final dx = tx - w.x, dy = ty - w.y, d = math.max(.01, hypot(dx, dy));
      if (d > 4) {
        final m = math.min(d, sp * dt);
        w.x += dx / d * m;
        w.y += dy / d * m;
        w.facing = math.atan2(dy, dx);
      }
      return d;
    }

    void fly() {
      w.state = 0;
      w.air = true;
    }

    final p = _up.where((p) => p.id == w.target && p.boat == null && p.isl == w.isl).firstOrNull;
    switch (w.state) {
      case 0:
        w.oa += dt * .35;
        go(w.hx + math.cos(w.oa) * 260, w.hy + math.sin(w.oa) * 260, 100);
        final (best, _) = _nearestPlayer(w.isl, w.x, w.y, 650);
        if (best != null) {
          w.state = 1;
          w.target = best.id;
          w.t = 8 + _rnd.nextDouble() * 7;
          w.oa = math.atan2(w.y - best.y, w.x - best.x);
        }
      case 1:
        if (p == null || hypot(p.x - w.x, p.y - w.y) > 1000) return fly();
        w.oa += dt * .9;
        go(p.x + math.cos(w.oa) * 210, p.y + math.sin(w.oa) * 210, 135);
        if (w.t <= 0) {
          w.state = 2;
          w.oa = _rnd.nextDouble() * tau;
        }
      case 2:
        if (p == null) return fly();
        if (go(p.x + math.cos(w.oa) * 55, p.y + math.sin(w.oa) * 55, 230) < 22) {
          w.state = 3;
          w.air = false;
          w.t = 22;
          w.cd = .7;
          w.homeT = 0;
        }
      default:
        final (tg, _) = _nearestPlayer(w.isl, w.x, w.y, 520);
        if (tg != null) {
          final (_, px, py) = _pathStep(tg, w.x, w.y);
          px != 0 || py != 0 ? go(w.x + px * 60, w.y + py * 60, 115) : go(tg.x, tg.y, 115);
          if (hypot(tg.x - w.x, tg.y - w.y) < 36 && w.cd <= 0) {
            w.cd = 1.4;
            w.bite = .25;
            hurt(tg, w.dmg);
          }
          w.homeT = 0;
        } else {
          w.homeT += dt;
        }
        if (w.t <= 0 || w.homeT > 4) {
          w.hx = w.x;
          w.hy = w.y;
          w.homeT = 0;
          fly();
        }
    }
    final (x, y) = _ashore(islands[w.isl], w.x, w.y, 45);
    final (ox, oy) = w.air ? (x, y) : _outOfStructs(x, y, 12);
    w.x = ox;
    w.y = oy;
  }

  void _stepPrey(Mob b, double dt) {
    final c = _preys[b.kind]!;
    Mob? foe;
    var fd = 190.0;
    for (final m in mobs) {
      if (m.hp <= 0 || m.isl != b.isl || !(m.kind.beast || m.kind.night)) continue;
      final d = hypot(m.x - b.x, m.y - b.y);
      if (d < fd) {
        fd = d;
        foe = m;
      }
    }
    final (near, nd) = foe == null ? _nearestPlayer(b.isl, b.x, b.y, c.see) : (null, 0.0);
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
        b.wander = !_belongs(b, b.x, b.y) || hypot(b.x - b.hx, b.y - b.hy) > 350 ? math.atan2(b.hy - b.y, b.hx - b.x) + _rnd.nextDouble() - .5 : _rnd.nextDouble() * tau;
      }
      if (b.sit) return;
      dx = math.cos(b.wander);
      dy = math.sin(b.wander);
      spd = c.walk;
    }
    var nx = b.x + dx * spd * dt, ny = b.y + dy * spd * dt;
    final s = islands[b.isl];
    if (!inIsland(s, nx, ny, 45)) {
      // at the shore: run along the coast, whichever way leads away
      final d = math.max(.01, hypot(nx - s.x, ny - s.y)), ux = (nx - s.x) / d, uy = (ny - s.y) / d;
      var tx = -uy, ty = ux;
      final dot = tx * dx + ty * dy;
      if (dot < -.05 || (dot.abs() <= .05 && b.side < 0)) {
        tx = -tx;
        ty = -ty;
      }
      b.side = tx == -uy ? 1 : -1;
      final (cx, cy) = _ashore(s, b.x + tx * spd * dt, b.y + ty * spd * dt, 45);
      nx = cx;
      ny = cy;
      dx = tx;
      dy = ty;
      if (!b.running) b.wander = math.atan2(ty, tx);
    }
    if (fireNear(nx, ny, 75) != null) return; // not into the fire
    if (!_belongs(b, nx, ny) && _belongs(b, b.x, b.y)) {
      b.wander = math.atan2(b.hy - b.y, b.hx - b.x);
      return;
    }
    b.x = nx;
    b.y = ny;
    b.facing = math.atan2(dy, dx);
  }

  MobKind _species(MobKind k) => k == MobKind.alpha ? MobKind.wolf : k;

  /// Different kinds of animal hunt each other while no player is about, but only on someone's screen. True = it spent this step on that.
  bool _animalFight(Mob w, _Beast b, double dt) {
    if (w.state != 0 || _nearestPlayer(w.isl, w.x, w.y, 380).$1 != null) return false;
    if (!players.any((p) => (p.x - w.x).abs() < 800 && (p.y - w.y).abs() < 520)) return false; // only where a player could see it: no brawls heard off screen
    Mob? t;
    var bd = 280.0;
    for (final m in mobs) {
      if (m.hp <= 0 || m.isl != w.isl || m.kind == MobKind.scorpion || _species(m.kind) == _species(w.kind) || !(m.kind.beast || m.kind.prey)) continue;
      final d = hypot(m.x - w.x, m.y - w.y);
      if (d < bd) {
        bd = d;
        t = m;
      }
    }
    if (t == null) return false;
    final d = math.max(1.0, bd), ux = (t.x - w.x) / d, uy = (t.y - w.y) / d;
    w.facing = math.atan2(uy, ux);
    if (d > b.reach + (t.kind.prey ? 8 : t.rad)) {
      final nx = w.x + ux * b.run * dt, ny = w.y + uy * b.run * dt;
      if (_belongs(w, nx, ny) && inIsland(islands[w.isl], nx, ny, 45)) {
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
      final re = w.homeT >= 3 ? _nearestPlayer(w.isl, w.x, w.y, b.see).$1 : null;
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
          if (p.id == w.target && p.isl == w.isl && p.boat == null && hypot(p.x - w.x, p.y - w.y) <= _giveUp) tg = p;
        }
      }
      tg ??= _nearestPlayer(w.isl, w.x, w.y, b.see).$1;
      if (tg != null) {
        if (w.state != 1) events.add(GrowlEv(w.x, w.y));
        w.state = 1;
        w.target = tg.id;
        final e = _enclosure(tg), enc = e != null && (tg._encCab?.inside(w.x, w.y, 10) ?? false) ? null : e;
        final wall = enc != null ? _nearWall(enc, w.x, w.y) : _busyWall(w, dt); // walled in: go for the nearest wall
        var (tx, ty, tr) = wall?.solidAt(w.x, w.y) ?? (tg.x, tg.y, 0.0);
        final round = enc == null || wall == null ? null : _round(wall, w.x, w.y);
        if (round != null) (tx, ty) = round;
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
        if (round != null || d - tr > b.reach) {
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
    final nx = w.x + dx * spd * dt, ny = w.y + dy * spd * dt;
    if (w.state != 2 && !_belongs(w, nx, ny)) {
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
    final (sx, sy) = _ashore(islands[w.isl], nx, ny, 45);
    final (outX, outY) = _outOfStructs(sx, sy, w.rad);
    w.x = outX;
    w.y = outY;
  }

  // ---- fighting ----
  void hurt(Player p, double dmg, {bool quiet = false}) {
    final b = p.buffs;
    if (p.down || b.safe > 0) return;
    p.hp -= dmg * (1 - p.armor) * (b.shield > 0 ? .3 : 1) * (b.rage > 0 ? 1.5 : 1);
    if (!quiet) events.add(HurtEv(p.id));
    if (p.hp > 0) return;
    p.hp = 0;
    p.down = true;
    p.raised = 0;
    events.add(DownEv(p.id));
  }

  void _attack(Player p) {
    final c = p.cls, b = p.buffs;
    p.hitWait = c.cd * (b.flurry > 0 ? .5 : 1);
    final spear = p.gear.contains('spear');
    Mob? best;
    var bd = 1e9;
    for (final m in mobs) {
      if (m.hp <= 0 || m.kind == MobKind.charger || m.air) continue; // the Charger cannot be hurt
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
      var mul = (b.strong ? 2.0 : 1.0) * (b.flurry > 0 ? 1.5 : 1);
      if (b.crit3 > 0) {
        mul *= 3;
        b.crit3 = 0;
      }
      best.hp -= (c.dmg + (spear ? 6 : 0) + (p.gear.contains('sword') ? 8 : 0)) * (_rnd.nextDouble() < c.crit ? 2 : 1) * mul;
      final d = math.max(1.0, bd);
      final k = c.knock * (best.kind == MobKind.mammoth ? .05 : best.kind.heavy ? .12 : 1);
      final o = _shove(best.x, best.y, (best.x - p.x) / d * k, (best.y - p.y) / d * k, best.air ? -1 : best.rad); // in small steps, so it cannot be knocked through a cabin wall
      best.x = o.$1;
      best.y = o.$2;
      if (best.kind.beast) {
        best.state = 1;
        best.target = p.id;
      }
      if (best.hp > 0) events.add(MobHitEv(best));
    }
    if (best.hp <= 0) _credit(p, best);
  }

  void _loot(Mob m) {
    void drop(DropKind k, double spread) {
      final a = _rnd.nextDouble() * tau, d = 8 + _rnd.nextDouble() * spread;
      final (x, y) = _ashore(islands[m.isl], m.x + math.cos(a) * d, m.y + math.sin(a) * d, 40);
      _pending.add(_Pending(k, x, y, .2));
    }

    void many(DropKind k, int n, double spread) {
      for (var i = 0; i < n; i++) {
        drop(k, spread);
      }
    }

    switch (m.kind) {
      case MobKind.rabbit || MobKind.penguin || MobKind.scorpion || MobKind.salamander:
        drop(DropKind.meat, 18);
        if (m.kind == MobKind.salamander && _rnd.nextDouble() < .25) drop(DropKind.gold, 18);
        if (m.kind == MobKind.rabbit && _rnd.nextDouble() < .1) drop(DropKind.foot, 18);
      case MobKind.wolf || MobKind.alpha || MobKind.vulture:
        many(DropKind.meat, 1 + _rnd.nextInt(2), 18);
        if (m.kind != MobKind.vulture && _rnd.nextDouble() < .15) drop(DropKind.pelt, 18);
        if (m.kind == MobKind.alpha && _rnd.nextDouble() < .3) drop(DropKind.apelt, 18);
      case MobKind.boar:
        many(DropKind.meat, 2 + _rnd.nextInt(3), 18);
      case MobKind.bear:
        many(DropKind.meat, 3 + _rnd.nextInt(4), 40);
        if (_rnd.nextDouble() < .7) drop(DropKind.pelt, 30);
      case MobKind.mammoth:
        many(DropKind.meat, 6 + _rnd.nextInt(5), 40);
        many(DropKind.pelt, 3, 40);
        drop(DropKind.apelt, 40);
      case MobKind.golem:
        many(DropKind.gold, 1 + _rnd.nextInt(2), 34);
      case MobKind.imp:
        many(DropKind.meat, _rnd.nextInt(2), 18);
      default:
        if (m.kind != MobKind.charger && _rnd.nextDouble() < .03) drop(DropKind.diamond, 4);
    }
  }
}

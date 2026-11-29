// Guns, and each class's own ability (public/classes.js ABIL; useAbility, stepBattle and the gun code in server.js).
part of 'world.dart';

class Ability {
  const Ability(this.id, this.name, this.emoji, this.cd, this.about);
  final String id, name, emoji, about;
  final double cd;
}

const Map<String, Ability> _abilities = {
  'forester': Ability('timber', 'Timber', '🌲', 60, 'Fells every tree within 260, dropping all their wood.'),
  'marine': Ability('grenade', 'Grenade', '💣', 40, 'Lobs a grenade ahead: 60 damage and a stun to everything in a wide blast.'),
  'tech': Ability('signal', 'Signal Boost', '📡', 90, 'Refuels the nearest campfire to full, and it burns half as fast for a minute.'),
  'medic': Ability('massrevive', 'Mass Revive', '✨', 120, 'Revives every downed player anywhere on the map and heals everyone 30%.'),
  'scout': Ability('sprint', 'Pathfinder Sprint', '💨', 30, 'Doubles your speed for 6 seconds.'),
  'miner': Ability('quake', 'Seismic Slam', '🪨', 60, 'Shatters every rock within 260, dropping all their stone.'),
  'forager': Ability('harvest', 'Bountiful Harvest', '🧺', 60, 'Regrows every bush near you and hands you 8 berries.'),
  'pyro': Ability('inferno', 'Inferno', '🔥', 50, 'A ring of flame: 50 damage and a 2 second stun to everything within 220.'),
  'guard': Ability('bulwark', 'Bulwark', '🛡️', 60, 'You and allies within 220 take 70% less damage for 8 seconds.'),
  'hunter': Ability('volley', 'Arrow Storm', '🏹', 45, 'Looses 16 arrows in every direction, each hitting for 25.'),
  'duelist': Ability('flurry', 'Flurry', '⚔️', 40, 'Attack twice as fast with 50% more damage for 6 seconds.'),
  'engineer': Ability('turret', 'Deploy Turret', '🗼', 60, 'Builds a turret where you stand that shoots the nearest alien for 20 seconds.'),
  'shaman': Ability('totem', 'Spirit Totem', '🪘', 70, 'Plants a totem: allies nearby heal 8 HP/s and aliens are slowed for 8 seconds.'),
  'berserker': Ability('rage', 'Blood Rage', '😡', 50, 'Double damage and +40% speed for 8 seconds, but you take 50% more damage.'),
  'sentinel': Ability('beacon', 'Beacon', '🏮', 80, 'A blinding light that pushes aliens out of a 260 circle for 10 seconds.'),
  'lucky': Ability('jackpot', 'Jackpot', '🎰', 120, 'Pays out a big random haul of wood, stone, berries and scrap, with a chance of diamonds.'),
  'pyromancer': Ability('meteor', 'Meteor Strike', '☄️', 60, 'Calls a meteor down ahead: 120 damage in a big blast.'),
  'warden': Ability('rally', 'Rally Cry', '📯', 90, 'Heals all allies on your island 40% and speeds them up for 8 seconds.'),
  'phantom': Ability('shadowstep', 'Shadowstep', '🌑', 25, 'Vanish and reappear 380 ahead; your next hit is a triple-damage crit.'),
  'legend': Ability('legendary', 'Legendary', '👑', 120, 'Full heal, plus 8 seconds of double damage and +40% speed.'),
};

extension ClassAbility on ClassDef {
  Ability get ability => _abilities[id]!;
}

/// What the Ability Unlocker charges, by what the class costs.
Map<DropKind, int> abilityCost(ClassDef c) => switch (c.price) {
      0 => const {DropKind.scrap: 6, DropKind.gold: 1},
      50 => const {DropKind.scrap: 10, DropKind.gold: 2},
      120 => const {DropKind.scrap: 16, DropKind.gold: 3, DropKind.pelt: 2},
      250 => const {DropKind.scrap: 24, DropKind.gold: 5, DropKind.pelt: 4},
      _ => const {DropKind.scrap: 32, DropKind.gold: 8, DropKind.pelt: 6, DropKind.apelt: 1},
    };

const double aimSec = 2; // how long a gun is aimed before it fires

enum Gun {
  pistol('🔫', DropKind.ammoP, 18, .6, 900, .55, 6, 1.5), rifle('🎯', DropKind.ammoR, 50, 1.1, 1200, .9, 1, 3.2);

  const Gun(this.emoji, this.ammo, this.dmg, this.cd, this.speed, this.ttl, this.size, this.reloadSec);
  final String emoji;
  final DropKind ammo;
  final double dmg, cd, speed, ttl, reloadSec;
  final int size; // rounds in it
}

class Bullet {
  Bullet(this.x, this.y, this.vx, this.vy, this.dmg, this.ttl, this.owner, this.kind);
  double x, y, ttl;
  final double vx, vy, dmg;
  final int owner, kind; // kind: 1 arrow, 2 turret, 3 gun
}

class Turret {
  Turret(this.x, this.y, this.owner);
  final double x, y;
  final int owner;
  double ttl = 20, cd = 0, angle = 0;
}

class Zone {
  Zone(this.totem, this.x, this.y, this.r, this.ttl);
  final bool totem; // else a beacon
  final double x, y, r;
  double ttl;
}

/// Effects that wear off, in seconds left.
class Buffs {
  double regen = 0, regen2 = 0, safe = 0, haste = 0, shield = 0, flurry = 0, rage = 0, crit3 = 0, power = 0;
  bool get strong => rage > 0 || power > 0;
  void step(double dt) {
    double f(double v) => v > 0 ? math.max(0, v - dt) : 0;
    regen = f(regen);
    regen2 = f(regen2);
    safe = f(safe);
    haste = f(haste);
    shield = f(shield);
    flurry = f(flurry);
    rage = f(rage);
    crit3 = f(crit3);
    power = f(power);
  }
}

extension Battle on World {
  // ---- guns ----
  /// The next weapon in the hand: melee, pistol, rifle, round again.
  void nextWeapon(Player p) {
    final have = <Gun?>[null, for (final g in Gun.values) if (p.gear.contains(g.name)) g];
    p.gun = have[(have.indexOf(p.gun) + 1) % have.length];
    p.reload = p.raised = 0;
    p._toFire = false;
  }

  void reload(Player p) => _startReload(p);

  bool _startReload(Player p) {
    final g = p.gun;
    if (g == null || p.reload > 0 || p.mag[g]! >= g.size || p.bag[g.ammo]! <= 0) return false;
    p.reload = g.reloadSec;
    return true;
  }

  void _stepReload(Player p, double dt) {
    final g = p.gun;
    if (g == null || p.reload <= 0 || (p.reload -= dt) > 0) return;
    p.reload = 0;
    final n = math.min(g.size - p.mag[g]!, p.bag[g.ammo]!);
    p.mag[g] = p.mag[g]! + n;
    p.bag[g.ammo] = p.bag[g.ammo]! - n;
    p.hitWait = math.max(p.hitWait, .15);
  }

  /// AIM raises the gun, and it fires after [aimSec]. A tap is enough; held, it keeps firing until it has to reload.
  void _stepAim(Player p, double dt) {
    final inp = p.input;
    if (p.reload > 0 || p.fishing != null) {
      p.raised = 0; // lowered: aiming starts again
      p._toFire = false;
      return;
    }
    if (inp.hit) {
      if (p.mag[p.gun!]! <= 0) {
        if (p.hitWait <= 0) _gunReady(p);
        return;
      }
      if (p.raised <= 0) p._toFire = true;
      p._dragDir = inp.aiming ? inp.aim : null;
    } else if (!p._toFire) {
      p.raised = 0;
      return;
    }
    p.raised += dt;
    p.gunDir = _gunAim(p);
    if (p.raised < aimSec || p.hitWait > 0) return;
    p._toFire = false;
    if (_gunReady(p)) _fireGun(p);
  }

  /// Where the gun points: where AIM was dragged, else at the nearest enemy ahead.
  double _gunAim(Player p) {
    if (p._dragDir != null) return p._dragDir!;
    var a = p.facing, bd = 700.0;
    for (final m in mobs) {
      if (m.hp <= 0 || m.kind == MobKind.charger || m.air) continue;
      final d = hypot(m.x - p.x, m.y - p.y), to = math.atan2(m.y - p.y, m.x - p.x);
      if (d >= bd || angDiff(to, p.facing).abs() >= 1) continue;
      bd = d;
      a = to;
    }
    return a;
  }

  bool _gunReady(Player p) {
    final g = p.gun!;
    if (p.reload > 0) return false;
    if (p.mag[g]! > 0) return true;
    if (!_startReload(p) && time - _windedAt > 1.5) {
      _windedAt = time;
      events.add(ToastEv('Out of ${g.name} rounds! Switch weapon or find more.', p.id));
    }
    p.hitWait = .3;
    return false;
  }

  void _fireGun(Player p) {
    final g = p.gun!;
    p.hitWait = g.cd;
    final a = p.gunDir;
    events.add(SwingEv(p.id, a, g.name));
    _shoot(p, a, g.dmg * (p.buffs.strong ? 2 : 1), g.speed, g.ttl, 3);
    p.mag[g] = p.mag[g]! - 1;
    if (p.mag[g]! <= 0) _startReload(p);
  }

  void _shoot(Player p, double a, double dmg, double speed, double ttl, int kind) => bullets.add(Bullet(p.x, p.y, math.cos(a) * speed, math.sin(a) * speed, dmg, ttl, p.id, kind));

  // ---- abilities ----
  Result useAbility(Player p) {
    final ab = p.cls.ability, b = p.buffs;
    if (p.down || p.boat != null) return _no('Not now.');
    if (!p.ability) return _no('Locked: find the Ability Unlocker trader on the outer islands.');
    if (p.abilityCd > 0) return _no('${ab.name} is recharging (${p.abilityCd.ceil()} s).');
    (double, double) ahead(double d) => (p.x + math.cos(p.facing) * d, p.y + math.sin(p.facing) * d);
    int r2(int a, int c) => a + _rnd.nextInt(c - a + 1);
    void give(DropKind k, int n) => p.bag[k] = math.min(bagMax, p.bag[k]! + n);
    switch (ab.id) {
      case 'timber' || 'quake':
        var n = 0;
        for (final r in resNear(p.x, p.y, 2)) {
          if (r.hp <= 0 || !(ab.id == 'timber' ? r.kind.woody : r.kind.rocky) || hypot(r.x - p.x, r.y - p.y) >= 260) continue;
          n++;
          _break(r, p);
        }
        if (n == 0) return _no('Nothing in reach.');
      case 'harvest':
        for (final r in resNear(p.x, p.y, 3)) {
          if (r.kind == ResKind.bush && hypot(r.x - p.x, r.y - p.y) < 500 && campAt(r.x, r.y) == null) r.hp = r.kind.hp;
        }
        give(DropKind.food, jsRound(8 * p.cls.food));
      case 'grenade':
        final (x, y) = ahead(260);
        _blast(p, x, y, 130, 60, 2);
      case 'meteor':
        final (x, y) = ahead(350);
        _blast(p, x, y, 170, 120, 1);
      case 'inferno':
        _blast(p, p.x, p.y, 220, 50, 2);
      case 'signal':
        final f = fireNear(p.x, p.y, 600);
        if (f == null) return _no('No campfire close enough.');
        f.fuel = fuelMax(f.lvl);
        f.slow = 60;
      case 'massrevive':
        for (final q in players) {
          if (q.down) {
            q.hp = q.maxHp * .5;
            events.add(ReviveEv(q.id));
          }
          q.down = false;
          q.revive = 0;
          q.hp = math.min(q.maxHp, q.hp + q.maxHp * .3);
        }
      case 'sprint':
        b.haste = 6;
      case 'bulwark':
        for (final q in _up) {
          if (hypot(q.x - p.x, q.y - p.y) < 220) q.buffs.shield = 8;
        }
      case 'volley':
        for (var k = 0; k < 16; k++) {
          _shoot(p, k / 16 * tau, 25, 700, .6, 1);
        }
      case 'flurry':
        b.flurry = 6;
      case 'turret':
        turrets.add(Turret(p.x, p.y, p.id));
      case 'totem':
        zones.add(Zone(true, p.x, p.y, 300, 8));
      case 'beacon':
        zones.add(Zone(false, p.x, p.y, 260, 10));
      case 'rage':
        b.rage = 8;
      case 'jackpot':
        give(DropKind.wood, r2(20, 40));
        give(DropKind.stone, r2(20, 40));
        give(DropKind.food, r2(6, 12));
        give(DropKind.scrap, r2(3, 8));
        scrapFound = true;
        if (_rnd.nextDouble() < .25) _award(p, r2(1, 3), 'jackpot');
      case 'rally':
        for (final q in _up) {
          if (q.boat != null || q.isl != p.isl) continue;
          q.hp = math.min(q.maxHp, q.hp + q.maxHp * .4);
          q.tea = math.max(q.tea, 8);
        }
      case 'shadowstep':
        final (x, y) = ahead(380);
        final (lx, ly) = landAt(x, y) >= 0 ? (x, y) : landPoint(x, y);
        p.x = lx;
        p.y = ly;
        b.crit3 = 10;
      case 'legendary':
        p.hp = p.maxHp;
        b.power = 8;
    }
    p.abilityCd = ab.cd;
    events.add(AbilityEv(p.id));
    return _yes('${ab.emoji} ${ab.name}!');
  }

  void _blast(Player p, double x, double y, double r, double dmg, double stun) {
    for (final m in mobs) {
      if (m.hp <= 0 || m.kind == MobKind.charger || m.kind.prey || m.air || hypot(m.x - x, m.y - y) >= r) continue;
      m.hp -= dmg;
      if (m.kind.beast) {
        m.state = 1;
        m.target = p.id;
      } else {
        m.stunT = stun;
      }
      if (m.hp > 0) events.add(MobHitEv(m));
      if (m.hp <= 0) _credit(p, m);
    }
    events.add(BoomEv(x, y, r));
  }

  void _credit(Player p, Mob m) {
    kills[m.kind] = (kills[m.kind] ?? 0) + 1;
    _gainXp(p, m.kind.xp);
    final what = m.kind.night ? 'alien' : m.kind.raider ? 'raider' : m.kind.prey || m.kind == MobKind.boar ? 'prey' : m.kind == MobKind.wolf || m.kind == MobKind.alpha || m.kind == MobKind.bear ? 'beast' : '';
    if (what.isNotEmpty) events.add(DidEv(p.id, what));
    if (!m.kind.prey && ++p.kills % 10 == 0) _award(p, 1, 'kills');
  }

  void _stepBattle(double dt) {
    bullets.removeWhere((b) {
      b.x += b.vx * dt;
      b.y += b.vy * dt;
      if ((b.ttl -= dt) <= 0) return true;
      for (final m in mobs) {
        if (m.hp <= 0 || m.kind == MobKind.charger || m.air || hypot(m.x - b.x, m.y - b.y) >= (m.kind.prey ? 16 : m.kind.heavy ? 34 : 24)) continue;
        final o = _player(b.owner);
        if (m.kind == MobKind.zealot && angDiff(math.atan2(-b.vy, -b.vx), m.facing).abs() < 1.9) {
          events.add(BlockEv(m.x + math.cos(m.facing) * 20, m.y + math.sin(m.facing) * 20)); // its shield stops everything shot at it from the front
          return true;
        }
        m.hp = m.kind.prey ? 0 : m.hp - b.dmg;
        if (m.kind.beast) {
          m.state = 1;
          m.target = b.owner;
        }
        if (m.hp > 0) events.add(MobHitEv(m));
        if (m.hp <= 0 && o != null) _credit(o, m);
        return true;
      }
      return false;
    });
    turrets.removeWhere((u) {
      u.cd -= dt;
      if ((u.ttl -= dt) <= 0) return true;
      if (u.cd > 0) return false;
      Mob? best;
      var bd = 450.0;
      for (final m in mobs) {
        if (m.hp <= 0 || m.kind == MobKind.charger || !(m.kind.night || m.kind.raider)) continue;
        final d = hypot(m.x - u.x, m.y - u.y);
        if (d < bd) {
          bd = d;
          best = m;
        }
      }
      if (best == null) return false;
      u.cd = .8;
      u.angle = math.atan2(best.y - u.y, best.x - u.x);
      bullets.add(Bullet(u.x, u.y, math.cos(u.angle) * 800, math.sin(u.angle) * 800, 14, .7, u.owner, 2));
      return false;
    });
    zones.removeWhere((z) {
      if ((z.ttl -= dt) <= 0) return true;
      if (z.totem) {
        for (final q in _up) {
          if (hypot(q.x - z.x, q.y - z.y) < z.r) q.hp = math.min(q.maxHp, q.hp + 8 * dt);
        }
      }
      for (final m in mobs) {
        if (m.hp <= 0 || m.kind == MobKind.charger || !(m.kind.night || m.kind.raider)) continue;
        final dx = m.x - z.x, dy = m.y - z.y, d = hypot(dx, dy);
        if (d >= z.r) continue;
        if (z.totem) {
          m.slowT = .3;
        } else {
          final k = math.min(z.r - d, 220 * dt) / math.max(1, d);
          m.x += dx * k;
          m.y += dy * k;
        }
      }
      return false;
    });
  }
}

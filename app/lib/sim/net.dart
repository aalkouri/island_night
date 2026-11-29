// Playing together: one phone (the host) runs the rules; the others have a world made from the same code that is kept the same by what the host
// sends. This file turns the world into messages and back. How they travel is in lib/coop.dart.
part of 'world.dart';

/// What one guest has been sent already, so that only what has changed is sent again.
class Sent {
  final Map<String, String> whole = {};
  final Map<String, Map<int, String>> rows = {};
  List<int>? res;
}

int _resCode(Res r) => r.kind.index * 10000 + (math.max(0, r.hp) * 100).round();
int _flags(List<bool> l) {
  var n = 0;
  for (final (i, b) in l.indexed) {
    if (b) n |= 1 << i;
  }
  return n;
}

bool _bit(Object? v, int i) => (v as int) >> i & 1 == 1;
double _r2(double v) => v.isFinite ? (v * 100).round() / 100 : 0;
int _i(double v) => v.isFinite ? v.round() : 0;
T? _at<T>(List<T> l, Object? i) => i is int && i >= 0 && i < l.length ? l[i] : null;

extension Sharing on World {
  // ---- who plays ----
  /// Someone joins: as they were, if they have been in this game before.
  Player join(String uid, ClassDef cls, Map<String, int> xp, String name, {int best = 0, bool inf = false, Player? host}) {
    final old = away.remove(uid);
    Player? p;
    if (old != null) {
      try {
        p = _playerFrom(old, id: players.any((q) => q.id == old['id']) ? null : old['id'] as int);
        p.xp = math.max(p.xp, xp[p.cls.id] ?? 0);
        p.staMost = staMax(levelOf(p.xp));
        players.add(p);
      } catch (_) {
        p = null;
      }
    }
    if (p == null) {
      p = addPlayer(cls, xp[cls.id] ?? 0)..since = night;
      // at the campfire nearest to the host
      final h = host, f = h == null ? fires.first : fires.reduce((a, b) => hypot(a.x - h.x, a.y - h.y) <= hypot(b.x - h.x, b.y - h.y) ? a : b);
      p
        ..x += f.x
        ..y += f.y;
      p.isl = landAt(p.x, p.y, 0);
    }
    _warp(p); // where it stands is the first thing its own phone is told
    return p
      ..uid = uid
      ..name = name
      ..best = best
      ..inf = inf
      ..remote = true
      ..goal = null;
  }

  /// Someone leaves; they are kept in case they come back.
  void leave(Player p) {
    p.boat?.riders.remove(p.id);
    p.boat = null;
    if (!players.remove(p)) return;
    if (landAt(p.x, p.y, 0) < 0) {
      final (x, y) = landPoint(p.x, p.y, 50);
      p
        ..x = x
        ..y = y;
    }
    if (p.uid.isNotEmpty) away[p.uid] = _playerJson(p);
  }

  // ---- what a player asks for, by name ----
  Result order(Player p, String what, [List<dynamic> a = const []]) {
    try {
      Struct? st() => structs.where((s) => s.id == a[0] && s.id != 0).firstOrNull;
      switch (what) {
        case 'craft':
          return craft(p, recipes.firstWhere((r) => r.id == a[0]), a[1] as int);
        case 'use':
          final i = a[0] as int;
          return i < 0 || i >= p.slots.length || p.slots[i].index != a[1] ? _no('') : useSlot(p, i);
        case 'ability':
          return useAbility(p);
        case 'fish':
          return fishDone(p, a[0] as bool);
        case 'weapon':
          nextWeapon(p);
        case 'reload':
          reload(p);
        case 'trade':
          final l = a[0] == -1 ? vendor?.stall : loot.where((l) => l.id == a[0]).firstOrNull;
          if (l == null) return _no('He has left.');
          return trade(p, l, offers(p, l).firstWhere((o) => o.id == a[1]));
        case 'deposit':
          final s = st();
          if (s != null) deposit(p, s, DropKind.values[a[1] as int], math.max(0, a[2] as int));
        case 'cook':
          final s = st();
          return s == null || s.kind != StructKind.pot ? _no('') : cook(p, s, DropKind.values[a[1] as int]);
        case 'smelt':
          final s = st();
          return s == null || s.kind != StructKind.smelter ? _no('') : smelt(p, s, math.max(0, a[1] as int));
        case 'dismantle':
          final s = st();
          return s == null ? _no('') : dismantle(p, s);
      }
    } catch (_) {
      return _no('');
    }
    return _yes('');
  }

  // ---- the world, as one guest needs it ----
  /// Everything that moves; every few times ([all]) also everything else that has changed.
  Map<String, dynamic> snap(Player p, Sent s, {bool all = true}) {
    bool near(double x, double y, [double d = 1700]) => (x - p.x).abs() < d && (y - p.y).abs() < d;
    final v = vendor, out = <String, dynamic>{
      't': [_r2(clock), night, _flags([over, scrapFound])],
      'p': [
        for (final q in players)
          [
            q.id, _round1(q.x), _round1(q.y), _r2(q.facing), _round1(q.hp), q.boat?.id ?? 0, q.isl, q.gun?.index ?? -1, _r2(q.raised), _r2(q.gunDir), _round1(q.reload), _round1(q.revive), //
            _flags([q.down, q.buffs.safe > 0, q.buffs.shield > 0, q.buffs.strong, q.tired]),
          ]
      ],
      'm': [
        for (final m in mobs)
          if (near(m.x, m.y)) [m.id, m.kind.index, _i(m.x), _i(m.y), _round1(m.hp), m.maxHp, _r2(m.facing), _flags([m.air, m.sit, m.running, m.stunT > 0, m.bite > 0]), _r2(m.aim), _i(m.trapT), m.isl, m.state]
      ],
      'bo': [for (final b in boats) [b.id, b.kind.index, _round1(b.x), _round1(b.y), _r2(b.angle), _i(b.life), b.storm ? 1 : 0, ...b.riders]],
      'st': [_round1(p.sta), _round1(p.tea), _round1(p.abilityCd), _r2(p.actWait), for (final b in _buffs(p.buffs)) _round1(b)],
      if (shots.isNotEmpty) 's': [for (final q in shots) if (near(q.x, q.y)) [_i(q.x), _i(q.y), _i(q.vx), _i(q.vy), _flags([q.glob, q.fire])]],
      if (bullets.isNotEmpty) 'b': [for (final q in bullets) if (near(q.x, q.y)) [_i(q.x), _i(q.y), _i(q.vx), _i(q.vy), q.kind]],
      if (sharks.isNotEmpty) 'sh': [for (final q in sharks) [q.id, _i(q.x), _i(q.y), _r2(q.facing), q.target.id, _r2(q.bite), _r2(q.out), _r2(q.slow)]],
      if (turrets.isNotEmpty) 'tu': [for (final q in turrets) [_i(q.x), _i(q.y), _r2(q.angle)]],
      if (zones.isNotEmpty) 'z': [for (final q in zones) [q.totem ? 1 : 0, _i(q.x), _i(q.y), _i(q.r), _round1(q.ttl)]],
      if (v != null) 'v': [v.id, v.type, v.isl, v.home.id, v.st.index, _i(v.bx), _i(v.by), _r2(v.ba), _round1(v.x), _round1(v.y), _r2(v.facing), v.stall.trader],
    };
    final guns = [for (final q in structs) if (q.kind.turret && q.firing > 0) [q.id, _r2(q.angle), _r2(q.firing)]];
    if (guns.isNotEmpty) out['tg'] = guns;
    void whole(String k, Object o) {
      final j = jsonEncode(o);
      if (s.whole[k] == j) return;
      s.whole[k] = j;
      out[k] = o;
    }

    whole('w', [for (final q in players) [q.id, q.name, q.cls.id, q.best, [...q.gear]]]);
    whole('me', {
      'xp': p.xp, 'kills': p.kills, 'slots': [for (final k in p.slots) k.index], 'gems': p.gems, 'ability': p.ability, 'mag': [for (final g in Gun.values) p.mag[g]], //
      'bag': [for (final e in p.bag.entries) if (e.value > 0) ...[e.key.index, e.value]],
      'warp': [p.warps, _round1(p.warpX), _round1(p.warpY)], 'knock': [p.knocks, _r2(p.kx), _r2(p.ky)], 'fish': p.lastFish?.index ?? -1,
    });
    if (!all) return out;
    void rows(String k, Iterable<List<Object?>> l) {
      final had = s.rows[k] ??= {}, now = <int>{}, put = <List<Object?>>[];
      for (final r in l) {
        final id = r[0] as int, j = jsonEncode(r);
        now.add(id);
        if (had[id] == j) continue;
        had[id] = j;
        put.add(r);
      }
      final gone = [for (final id in had.keys) if (!now.contains(id)) id];
      gone.forEach(had.remove);
      if (put.isNotEmpty || gone.isNotEmpty) out[k] = [put, gone];
    }

    rows('f', [for (final (i, f) in fires.indexed) [i, f.x, f.y, f.isl, _i(f.fuel), f.lvl]]);
    rows('d', [for (final d in drops) [d.id, d.kind.index, _i(d.x), _i(d.y)]]);
    rows('q', [for (final q in pools) [q.id, q.isl, _i(q.x), _i(q.y), q.kind, q.left]]);
    rows('l', [for (final l in loot) if (l.open || l.trader > 0 || (s.rows['l']?.containsKey(l.id) ?? false)) [l.id, l.open ? 1 : 0, l.trader]]);
    rows('x', [
      for (final t in structs)
        [t.id, t.kind.index, _round1(t.x), _round1(t.y), t.mat, t.rot, _i(t.hp.ceilToDouble()), t.maxHp, t.open ? 1 : 0, t.queue, _i(t.progress), [for (final e in t.items.entries) if (e.value > 0) ...[e.key.index, e.value]]]
    ]);
    rows('o', [for (final (i, c) in cabins.indexed) if (c.gates.any((g) => g.open || g.broken) || (s.rows['o']?.containsKey(i) ?? false)) [i, for (final g in c.gates) g.broken ? 2 : g.open ? 1 : 0]]);
    if (over) whole('k', {for (final e in kills.entries) '${e.key.index}': e.value});
    final codes = s.res ??= [for (final r in res) r.was.index * 10000 + (r.was.hp * 100).round()], ch = <int>[];
    for (var i = 0; i < res.length; i++) {
      final c = _resCode(res[i]);
      if (codes[i] == c) continue;
      codes[i] = c;
      ch
        ..add(i)
        ..add(c);
    }
    if (ch.isNotEmpty) out['r'] = ch;
    return out;
  }

  static List<double> _buffs(Buffs b) => [b.regen, b.regen2, b.safe, b.haste, b.shield, b.flurry, b.rage, b.crit3, b.power];

  // ---- what happened ----
  int _resNo(Res r) {
    if (_resIds.length != res.length) {
      _resIds
        ..clear()
        ..addAll({for (final (i, r) in res.indexed) r: i});
    }
    return _resIds[r] ?? -1;
  }

  /// One event for one guest, or null if it is none of theirs.
  List<Object?>? tell(Ev e, Player p) {
    bool far(double x, double y) => (x - p.x).abs() > 2600 || (y - p.y).abs() > 2600;
    List<Object?> mob(String k, Mob m) => [k, m.id, m.kind.index, _i(m.x), _i(m.y), m.isl];
    final o = switch (e) {
      SwingEv() => ['sw', e.player, _r2(e.angle), e.tool],
      HitEv(:final res) => far(res.x, res.y) ? null : ['hi', _resNo(res)],
      BreakEv(:final res) => far(res.x, res.y) ? null : ['br', _resNo(res), _i(e.fromX)],
      PickupEv(:final drop) => ['pk', drop.id, drop.kind.index, _i(drop.x), _i(drop.y), e.player],
      MobHitEv(:final mob) when far(mob.x, mob.y) => null,
      MobHitEv() => mob('mh', e.mob),
      DeadEv(:final mob) when far(mob.x, mob.y) => null,
      DeadEv() => mob('md', e.mob),
      HurtEv() => e.player == p.id ? ['hu', e.player] : null,
      DownEv() => ['dn', e.player],
      ReviveEv() => ['rv', e.player],
      GrowlEv() => ['gr', _i(e.x), _i(e.y)],
      ChargerEv() => mob('ch', e.mob),
      RaidEv() => ['ra', e.isl],
      BuildEv() => ['bu', _i(e.x), _i(e.y)],
      WallHitEv(:final wall) => far(wall.x, wall.y) ? null : ['wh', wall.kind.index, _i(wall.x), _i(wall.y), wall.mat, _flags([wall.dead, wall.broken])],
      StationEv() => far(e.x, e.y) ? null : ['sn', e.sound, _i(e.x), _i(e.y)],
      OpenEv() => e.player == p.id ? ['op', e.player, e.station?.id ?? 0] : null,
      LevelEv() => e.player == p.id ? ['lv', e.player, e.level] : null,
      TrappedEv() => ['tr'],
      SlamEv() => ['sl'],
      FeedEv() => ['fe', fires.indexOf(e.fire), e.leveled],
      ToastEv() => e.player == 0 || e.player == p.id ? ['to', e.text, e.player] : null,
      SplashEv() => far(e.x, e.y) ? null : ['sp', _i(e.x), _i(e.y), e.big],
      BiteEv() => ['bi', e.boat.id],
      LootEv() => ['lo', e.loot.id, e.empty],
      FishEv() => e.player == p.id ? ['fi', e.player, e.pool.id] : null,
      TradeEv() => e.player == p.id ? ['td', e.player, e.loot.id] : null,
      BoomEv() => ['bo', _i(e.x), _i(e.y), _i(e.r)],
      BlockEv() => ['bl', _i(e.x), _i(e.y)],
      VendorHomeEv() => e.player == p.id ? ['vh', e.player, e.vendor.type, e.vendor.home.id] : null,
      DiaEv() => e.player == p.id ? ['di', e.player, e.n] : null,
      XpEv() => e.player == p.id ? ['xp', e.player, e.n] : null,
      FloatEv() => e.player == p.id ? ['fl', e.player, e.text, e.color, e.sound] : null,
      GoneEv() => ['go', _i(e.x), _i(e.y)],
      DishEv() => ['ds', _i(e.x), _i(e.y)],
      DidEv() => e.player == p.id ? ['dd', e.player, e.what, e.n] : null,
      AbilityEv() => ['ab', e.player],
    };
    return o;
  }
}

/// A guest's side: keeps its world the same as the host's.
class Mirror {
  Mirror(this.w, this.me) {
    w.mirror = true;
    reset();
  }
  final World w;
  final Player me;
  final Map<int, Mob> _mobs = {};
  final Map<int, Drop> _drops = {};
  final Map<int, Struct> _structs = {};
  final Map<int, Boat> _boats = {};
  final Map<int, Shark> _sharks = {};
  final Map<int, Pool> _pools = {};
  late final Map<int, Loot> _loot = {for (final l in w.loot) l.id: l};
  final Map<Object, (double, double)> _to = {}; // where things are heading
  int _knocks = -1;

  /// As if nothing had been received yet (the connection was lost: everything comes again).
  void reset() {
    for (final r in w.res) {
      r
        ..kind = r.was
        ..hp = r.was.hp;
    }
    for (final m in [_mobs, _drops, _structs, _boats, _sharks, _pools]) {
      m.clear();
    }
    w
      ..mobs.clear()
      ..drops.clear()
      ..structs.clear()
      ..boats.clear()
      ..sharks.clear()
      ..pools.clear()
      ..shots.clear()
      ..bullets.clear()
      ..vendor = null
      ..players.removeWhere((p) => p != me);
    if (!w.players.contains(me)) w.players.add(me);
    for (final l in w.loot) {
      l
        ..open = false
        ..trader = 0;
    }
    for (final c in w.cabins) {
      for (final g in c.gates) {
        g.open = g.broken = false;
      }
    }
    me.boat = null;
    _to.clear();
  }

  void _toward(Object o, double x, double y, double ox, double oy, void Function(double, double) set) {
    _to[o] = (x, y);
    if (hypot(x - ox, y - oy) > 260) set(x, y); // too far to slide there
  }

  List<List<dynamic>> _l(Object? v) => v == null ? const [] : (v as List).cast<List<dynamic>>();

  void apply(Map<String, dynamic> m) {
    final t = m['t'] as List;
    final clock = _d(t[0]);
    w.night = t[1] as int;
    if ((clock - w.clock).abs() > .3) w.clock = clock;
    w.over = _bit(t[2], 0);
    w.scrapFound = _bit(t[2], 1);
    if (m['w'] case final List l) _who(l.cast<List<dynamic>>());
    _world(m);
    // boats before those who sit in them
    final boats = <int>{};
    for (final r in _l(m['bo'])) {
      final id = r[0] as int, k = _at(DropKind.values, r[1]);
      if (k == null || !boatDefs.containsKey(k)) continue;
      boats.add(id);
      final b = _boats[id] ??= _add(w.boats, Boat(id, k, _d(r[2]), _d(r[3]), _d(r[4])));
      _toward(b, _d(r[2]), _d(r[3]), b.x, b.y, (x, y) {
        b.x = x;
        b.y = y;
      });
      b
        ..angle = _d(r[4])
        ..life = _d(r[5])
        ..storm = r[6] == 1
        ..riders.clear()
        ..riders.addAll(r.skip(7).cast<int>());
    }
    _boats.removeWhere((id, b) => !boats.contains(id) && w.boats.remove(b));
    final wasAboard = me.boat != null;
    for (final r in _l(m['p'])) {
      final p = w._player(r[0] as int);
      if (p == null) continue;
      final x = _d(r[1]), y = _d(r[2]);
      p
        ..hp = _d(r[4])
        ..boat = _boats[r[5]]
        ..gun = _at(Gun.values, r[7])
        ..raised = _d(r[8])
        ..gunDir = _d(r[9])
        ..reload = _d(r[10])
        ..revive = _d(r[11])
        ..down = _bit(r[12], 0)
        ..tired = _bit(r[12], 4);
      if (p != me || p.boat != null) {
        p.isl = r[6] as int;
        _toward(p, x, y, p.x, p.y, (x, y) {
          p.x = x;
          p.y = y;
        });
        p.facing = _d(r[3]);
      } else {
        _to.remove(p);
        if (hypot(p.input.dx, p.input.dy) <= .1 && !p.input.aiming) p.facing = _d(r[3]); // turned to what it works on
      }
      if (p == me) continue;
      p.buffs
        ..safe = _bit(r[12], 1) ? 1 : 0
        ..shield = _bit(r[12], 2) ? 1 : 0
        ..power = _bit(r[12], 3) ? 1 : 0;
    }
    if (m['st'] case final List s) {
      me
        ..sta = _d(s[0])
        ..tea = _d(s[1])
        ..abilityCd = _d(s[2])
        ..actWait = _d(s[3]);
      me.buffs
        ..regen = _d(s[4])
        ..regen2 = _d(s[5])
        ..safe = _d(s[6])
        ..haste = _d(s[7])
        ..shield = _d(s[8])
        ..flurry = _d(s[9])
        ..rage = _d(s[10])
        ..crit3 = _d(s[11])
        ..power = _d(s[12]);
    }
    if (m['me'] case final Map<String, dynamic> q) _self(q);
    if (wasAboard && me.boat == null) me.isl = w.landAt(me.x, me.y, 0);
    _things(m);
  }

  T _add<T>(List<T> l, T v) {
    l.add(v);
    return v;
  }

  void _who(List<List<dynamic>> l) {
    final ids = <int>{};
    for (final r in l) {
      final id = r[0] as int;
      ids.add(id);
      final p = w._player(id) ?? _add<Player>(w.players, id == me.id ? me : Player(id, classById('${r[2]}')));
      p
        ..name = '${r[1]}'
        ..best = r[3] as int;
      p.gear
        ..clear()
        ..addAll((r[4] as List).cast<String>());
    }
    w.players.removeWhere((p) => p != me && !ids.contains(p.id) && (_to.remove(p), true).$2);
  }

  void _self(Map<String, dynamic> q) {
    final xp = q['xp'] as int;
    me
      ..xp = xp
      ..staMost = staMax(levelOf(xp))
      ..kills = q['kills'] as int
      ..ability = q['ability'] as bool
      ..lastFish = _at(DropKind.values, q['fish']);
    me.slots
      ..clear()
      ..addAll([for (final i in q['slots'] as List) ?_at(DropKind.values, i)]);
    me.gems
      ..clear()
      ..addAll((q['gems'] as Map).cast<String, int>());
    for (final (i, g) in Gun.values.indexed) {
      me.mag[g] = (q['mag'] as List)[i] as int;
    }
    for (final k in DropKind.values) {
      me.bag[k] = 0;
    }
    final bag = q['bag'] as List;
    for (var i = 0; i + 1 < bag.length; i += 2) {
      final k = _at(DropKind.values, bag[i]);
      if (k != null) me.bag[k] = bag[i + 1] as int;
    }
    final warp = q['warp'] as List, knock = q['knock'] as List;
    if (warp[0] != me.warps) {
      me
        ..warps = warp[0] as int
        ..x = _d(warp[1])
        ..y = _d(warp[2])
        ..isl = w.landAt(_d(warp[1]), _d(warp[2]), 0);
    }
    if (knock[0] != _knocks) {
      if (_knocks >= 0) {
        me
          ..kx = _d(knock[1])
          ..ky = _d(knock[2])
          ..kt = 0;
      }
      _knocks = knock[0] as int;
    }
  }

  /// Animals, shots and the like.
  void _things(Map<String, dynamic> m) {
    final ids = <int>{};
    for (final r in _l(m['m'])) {
      final id = r[0] as int, k = _at(MobKind.values, r[1]);
      if (k == null) continue;
      ids.add(id);
      var b = _mobs[id];
      if (b == null) {
        b = _mobs[id] = Mob(id, k, _d(r[2]), _d(r[3]), _d(r[5]), isl: r[10] as int);
        w.mobs.add(b);
      }
      final q = b;
      _toward(q, _d(r[2]), _d(r[3]), q.x, q.y, (x, y) {
        q.x = x;
        q.y = y;
      });
      q
        ..hp = _d(r[4])
        ..facing = _d(r[6])
        ..air = _bit(r[7], 0)
        ..sit = _bit(r[7], 1)
        ..running = _bit(r[7], 2)
        ..stunT = _bit(r[7], 3) ? .3 : 0
        ..aim = _d(r[8])
        ..trapT = _d(r[9])
        ..state = r[11] as int;
      if (_bit(r[7], 4) && q.bite <= 0) q.bite = .25;
    }
    _mobs.removeWhere((id, b) {
      if (ids.contains(id)) return false;
      _to.remove(b);
      return w.mobs.remove(b);
    });
    w.shots
      ..clear()
      ..addAll([for (final r in _l(m['s'])) Shot(_d(r[0]), _d(r[1]), _d(r[2]), _d(r[3]), 0, 1, glob: _bit(r[4], 0), fire: _bit(r[4], 1))]);
    w.bullets
      ..clear()
      ..addAll([for (final r in _l(m['b'])) Bullet(_d(r[0]), _d(r[1]), _d(r[2]), _d(r[3]), 0, 1, 0, r[4] as int)]);
    w.turrets
      ..clear()
      ..addAll([for (final r in _l(m['tu'])) Turret(_d(r[0]), _d(r[1]), 0)..angle = _d(r[2])]);
    w.zones
      ..clear()
      ..addAll([for (final r in _l(m['z'])) Zone(r[0] == 1, _d(r[1]), _d(r[2]), _d(r[3]), _d(r[4]))]);
    for (final r in _l(m['tg'])) {
      _structs[r[0]]
        ?..angle = _d(r[1])
        ..firing = _d(r[2]);
    }
    final sh = <int>{};
    for (final r in _l(m['sh'])) {
      final id = r[0] as int, b = _boats[r[4]];
      if (b == null) continue;
      sh.add(id);
      final s = _sharks[id] ??= _add(w.sharks, Shark(id, _d(r[1]), _d(r[2]), _d(r[3]), b));
      _toward(s, _d(r[1]), _d(r[2]), s.x, s.y, (x, y) {
        s.x = x;
        s.y = y;
      });
      s
        ..facing = _d(r[3])
        ..bite = _d(r[5])
        ..out = _d(r[6])
        ..slow = _d(r[7]);
    }
    _sharks.removeWhere((id, s) => !sh.contains(id) && w.sharks.remove(s));
    final r = m['v'] as List?;
    if (r == null) {
      w.vendor = null;
      return;
    }
    var v = w.vendor;
    final home = _loot[r[3]];
    if ((v == null || v.id != r[0]) && home != null) w.vendor = v = Vendor(r[0] as int, r[1] as int, r[2] as int, w.fires.first, home, 0, 0, 0, _d(r[5]), _d(r[6]));
    if (v == null) return;
    final q = v;
    _toward(q, _d(r[5]), _d(r[6]), q.bx, q.by, (x, y) {
      q.bx = x;
      q.by = y;
    });
    q
      ..st = VendorState.values[r[4] as int]
      ..ba = _d(r[7])
      ..facing = _d(r[10]);
    _toward(q.stall, _d(r[8]), _d(r[9]), q.x, q.y, (x, y) {
      q.x = x;
      q.y = y;
    });
    q.stall
      ..tx = _d(r[8])
      ..ty = _d(r[9])
      ..trader = r[11] as int;
  }

  /// Fires, what lies about, what has been built, chests, doors, trees and rocks.
  void _world(Map<String, dynamic> m) {
    void rows(String k, void Function(int id, List<dynamic> r) put, void Function(int id) gone) {
      final l = m[k] as List?;
      if (l == null) return;
      for (final r in (l[0] as List).cast<List<dynamic>>()) {
        put(r[0] as int, r);
      }
      (l[1] as List).cast<int>().forEach(gone);
    }

    rows('f', (i, r) {
      while (w.fires.length <= i) {
        w.fires.add(Fire(_d(r[1]), _d(r[2]), r[3] as int));
      }
      w.fires[i]
        ..fuel = _d(r[4])
        ..lvl = r[5] as int;
    }, (_) {});
    rows('d', (id, r) {
      final k = _at(DropKind.values, r[1]);
      if (k != null) _drops[id] ??= _add(w.drops, Drop(id, k, _d(r[2]), _d(r[3])));
    }, (id) => w.drops.remove(_drops.remove(id)));
    rows('q', (id, r) => (_pools[id] ??= _add(w.pools, Pool(id, r[1] as int, _d(r[2]), _d(r[3]), r[4] as int, 0, 1e9))).left = r[5] as int, (id) => w.pools.remove(_pools.remove(id)));
    rows('l', (id, r) => _loot[id]
      ?..open = r[1] == 1
      ..trader = r[2] as int, (_) {});
    rows('x', (id, r) {
      final k = _at(StructKind.values, r[1]);
      if (k == null) return;
      final s = _structs[id] ??= _add(w.structs, Struct(id, k, _d(r[2]), _d(r[3]), mat: '${r[4]}', rot: r[5] as int, hp: _d(r[7]))..hp = _d(r[6]));
      if (_d(r[6]) < s.hp) s.hurtT = 2;
      s
        ..hp = _d(r[6])
        ..open = r[8] == 1
        ..queue = r[9] as int
        ..progress = _d(r[10])
        ..items.clear();
      final it = r[11] as List;
      for (var i = 0; i + 1 < it.length; i += 2) {
        final k = _at(DropKind.values, it[i]);
        if (k != null) s.items[k] = it[i + 1] as int;
      }
    }, (id) => w.structs.remove(_structs.remove(id)));
    rows('o', (i, r) {
      final c = _at(w.cabins, i);
      if (c == null) return;
      for (final (j, g) in c.gates.indexed) {
        final v = _at(r, j + 1) ?? 0;
        g
          ..open = v != 0
          ..broken = v == 2;
      }
    }, (_) {});
    if (m['k'] case final Map k) {
      k.forEach((i, n) {
        final q = _at(MobKind.values, int.parse('$i'));
        if (q != null) w.kills[q] = n as int;
      });
    }
    final ch = m['r'] as List? ?? const [];
    for (var i = 0; i + 1 < ch.length; i += 2) {
      final r = _at(w.res, ch[i]), c = ch[i + 1] as int, k = _at(ResKind.values, c ~/ 10000);
      if (r == null || k == null) continue;
      r
        ..kind = k
        ..hp = c % 10000 / 100;
    }
  }

  /// What the host says happened. Something that is not known here (any more) is left out.
  void hear(List<dynamic> a) {
    Mob mob() => _mobs[a[1]] ?? Mob(a[1] as int, MobKind.values[a[2] as int], _d(a[3]), _d(a[4]), 1, isl: a[5] as int);
    int n(int i) => a[i] as int;
    double d(int i) => _d(a[i]);
    final Ev? e = switch (a[0]) {
      'sw' => SwingEv(n(1), d(2), '${a[3]}'),
      'hi' => n(1) < 0 ? null : HitEv(w.res[n(1)]),
      'br' => n(1) < 0 ? null : BreakEv(w.res[n(1)], d(2)),
      'pk' => PickupEv(Drop(n(1), DropKind.values[n(2)], d(3), d(4)), n(5)),
      'mh' => MobHitEv(mob()),
      'md' => DeadEv(mob()),
      'hu' => HurtEv(n(1)),
      'dn' => DownEv(n(1)),
      'rv' => ReviveEv(n(1)),
      'gr' => GrowlEv(d(1), d(2)),
      'ch' => ChargerEv(mob()),
      'ra' => RaidEv(n(1)),
      'bu' => BuildEv(d(1), d(2)),
      'wh' => WallHitEv(Struct(0, StructKind.values[n(1)], d(2), d(3), mat: '${a[4]}')
        ..dead = _bit(a[5], 0)
        ..broken = _bit(a[5], 1)),
      'sn' => StationEv('${a[1]}', d(2), d(3)),
      'op' => n(2) == 0 ? OpenEv(n(1), null) : _structs[a[2]] == null ? null : OpenEv(n(1), _structs[a[2]]),
      'lv' => LevelEv(n(1), n(2)),
      'tr' => TrappedEv(),
      'sl' => SlamEv(),
      'fe' => _at(w.fires, a[1]) == null ? null : FeedEv(w.fires[n(1)], a[2] as bool),
      'to' => ToastEv('${a[1]}', n(2)),
      'sp' => SplashEv(d(1), d(2), a[3] as bool),
      'bi' => _boats[a[1]] == null ? null : BiteEv(_boats[a[1]]!),
      'lo' => _loot[a[1]] == null ? null : LootEv(_loot[a[1]]!, empty: a[2] as bool),
      'fi' => _pools[a[2]] == null ? null : FishEv(n(1), _pools[a[2]]!),
      'td' => a[2] == -1 ? (w.vendor == null ? null : TradeEv(n(1), w.vendor!.stall)) : _loot[a[2]] == null ? null : TradeEv(n(1), _loot[a[2]]!),
      'bo' => BoomEv(d(1), d(2), d(3)),
      'bl' => BlockEv(d(1), d(2)),
      'vh' => _loot[a[3]] == null ? null : VendorHomeEv(n(1), Vendor(0, n(2), 0, w.fires.first, _loot[a[3]]!, 0, 0, 0, 0, 0)),
      'di' => DiaEv(n(1), n(2)),
      'xp' => XpEv(n(1), n(2)),
      'fl' => FloatEv(n(1), '${a[2]}', n(3), '${a[4]}'),
      'go' => GoneEv(d(1), d(2)),
      'ds' => DishEv(d(1), d(2)),
      'dd' => DidEv(n(1), '${a[2]}', n(3)),
      'ab' => AbilityEv(n(1)),
      _ => null,
    };
    if (e != null) w.events.add(e);
  }

  /// Between messages: you walk by yourself, everything else slides to where it was last seen.
  void tick(double dt) {
    if (w.over) return;
    w.time += dt;
    w.clock += dt;
    if (w.clock >= cycleSec) w.clock = cycleSec - .01; // the new day comes from the host
    final k = math.min(1.0, dt * 14);
    double go(double from, double to) => from + (to - from) * k;
    for (final b in w.boats) {
      final (x, y) = _to[b] ?? (b.x, b.y);
      b
        ..x = go(b.x, x)
        ..y = go(b.y, y);
    }
    for (final p in w.players) {
      if (p == me && p.boat == null) {
        if (!p.down) w._walk(p, dt);
        continue;
      }
      final (x, y) = _to[p] ?? (p.x, p.y);
      p
        ..x = go(p.x, x)
        ..y = go(p.y, y);
    }
    for (final m in w.mobs) {
      final (x, y) = _to[m] ?? (m.x, m.y);
      m
        ..x = go(m.x, x)
        ..y = go(m.y, y)
        ..bite = math.max(0, m.bite - dt);
    }
    for (final s in w.sharks) {
      final (x, y) = _to[s] ?? (s.x, s.y);
      s
        ..x = go(s.x, x)
        ..y = go(s.y, y);
    }
    for (final s in w.shots) {
      s
        ..x += s.vx * dt
        ..y += s.vy * dt;
    }
    for (final b in w.bullets) {
      b
        ..x += b.vx * dt
        ..y += b.vy * dt;
    }
    if (w.vendor case final v?) {
      final (bx, by) = _to[v] ?? (v.bx, v.by);
      final (x, y) = _to[v.stall] ?? (v.x, v.y);
      v
        ..bx = go(v.bx, bx)
        ..by = go(v.by, by)
        ..x = go(v.x, x)
        ..y = go(v.y, y);
    }
    for (final s in w.structs) {
      s
        ..hurtT = math.max(0, s.hurtT - dt)
        ..firing = math.max(0, s.firing - dt);
    }
    _to.removeWhere((o, _) => o is Boat && !w.boats.contains(o) || o is Shark && !w.sharks.contains(o) || o is Vendor && o != w.vendor || o is Loot && o != w.vendor?.stall);
  }
}

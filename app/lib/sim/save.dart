// A game put into text and back (saveBlob and fromSave in server.js). Whatever the game code makes again (islands, chests, cabins) is not
// stored, only how it has changed; animals and villagers are made again around you.
part of 'world.dart';

const int saveVersion = 1;

double _d(Object? v) => (v as num).toDouble();
double _round1(double v) => (v * 10).round() / 10;
T? _named<T extends Enum>(List<T> all, Object? name) => all.where((e) => e.name == name).firstOrNull;

extension Saving on World {
  Map<String, dynamic> save() => {
        'v': saveVersion, 'code': code, 'map': map, 'clock': _round1(clock), 'night': night, 'scrap': scrapFound, 'gas': true,
        'fires': [for (final f in fires) [_round1(f.x), _round1(f.y), f.isl, _round1(f.fuel), f.lvl, _round1(f.slow), _round1(f.gas)]],
        'res': [for (final (i, r) in res.indexed) if (r.hp < r.kind.hp || r.kind != r.was) [i, r.kind.name, _round1(r.hp), _round1(r.regrow)]],
        'drops': [
          for (final d in drops) [d.kind.name, _round1(d.x), _round1(d.y), _round1(d.ttl)],
          for (final d in _pending) [d.kind.name, _round1(d.x), _round1(d.y), 100],
        ],
        'structs': [for (final s in structs) [s.kind.name, _round1(s.x), _round1(s.y), s.mat, s.rot, _round1(s.hp), s.maxHp, s.open, s.queue, _round1(s.progress), {for (final e in s.items.entries) e.key.name: e.value}]],
        'boats': [for (final b in boats) [b.kind.name, _round1(b.x), _round1(b.y), b.angle, _round1(b.life), b.riders]],
        'pools': [for (final p in pools) [p.isl, _round1(p.x), _round1(p.y), p.kind, p.left, _round1(p.ttl)]],
        'open': [for (final l in loot) if (l.open) l.id],
        'traders': [for (final l in loot) if (l.trader > 0) [l.id, l.trader, l.twin]],
        'doors': [for (final c in cabins) [for (final g in c.gates) g.broken ? 2 : g.open ? 1 : 0]],
        'mobs': [for (final m in mobs) if (m.village == null && (m.kind.night || m.kind.raider)) [m.kind.name, _round1(m.x), _round1(m.y), _round1(m.hp), m.maxHp, m.speed, m.dmg, m.reach, m.stop, m.atkCd, m.isl]],
        'kills': {for (final e in kills.entries) e.key.name: e.value},
        'charger': {for (final e in _chargerNight.entries) '${e.key}': e.value},
        'raid': {for (final e in _raidNight.entries) '${e.key}': e.value},
        'vend': _vendNight,
        'vendType': _lastVendor,
        'players': [for (final p in players) if (p.uid.isEmpty) _playerJson(p)],
        'away': {...away, for (final p in players) if (p.uid.isNotEmpty) p.uid: _playerJson(p)},
      };

  Map<String, dynamic> _playerJson(Player p) => {
        'id': p.id, 'since': p.since, 'cls': p.cls.id, 'x': _round1(p.x), 'y': _round1(p.y), 'facing': p.facing, 'hp': _round1(p.hp), 'sta': _round1(p.sta), 'tea': _round1(p.tea), 'xp': p.xp, 'kills': p.kills, 'down': p.down,
        'gear': [...p.gear], 'slots': [for (final k in p.slots) k.name], 'gems': {...p.gems}, 'gun': p.gun?.name, 'ability': p.ability, 'cd': _round1(p.abilityCd),
        'bag': {for (final e in p.bag.entries) if (e.value > 0) e.key.name: e.value}, 'mag': {for (final e in p.mag.entries) e.key.name: e.value},
      };

  Player _playerFrom(Map<String, dynamic> q, {int? id}) {
    final p = Player(id ?? _nextId++, classById(q['cls'] as String), q['xp'] as int);
    p
      ..x = _d(q['x'])
      ..y = _d(q['y'])
      ..facing = _d(q['facing'])
      ..hp = math.min(_d(q['hp']), p.maxHp)
      ..sta = math.min(_d(q['sta']), p.staMost)
      ..tea = _d(q['tea'])
      ..kills = q['kills'] as int
      ..down = q['down'] as bool
      ..ability = q['ability'] as bool
      ..abilityCd = _d(q['cd'])
      ..gun = _named(Gun.values, q['gun']);
    p.gear.addAll((q['gear'] as List).cast<String>());
    for (final n in q['slots'] as List) {
      final k = _named(DropKind.values, n);
      if (k == DropKind.foot) {
        p.bag[k!] = 1; // older saves kept the rabbit's foot in a slot
      } else if (k != null) {
        p.slots.add(k);
      }
    }
    p.gems.addAll((q['gems'] as Map).cast<String, int>());
    (q['bag'] as Map).forEach((n, v) {
      final k = _named(DropKind.values, n);
      if (k != null) p.bag[k] = v as int;
    });
    (q['mag'] as Map).forEach((n, v) {
      final g = _named(Gun.values, n);
      if (g != null) p.mag[g] = v as int;
    });
    p.isl = landAt(p.x, p.y, 0);
    p.since = q['since'] as int? ?? 1;
    return p;
  }

  /// Makes this fresh world (of the same code) the saved one. Throws if the save makes no sense.
  void restore(Map<String, dynamic> m) {
    if (m['v'] != saveVersion || m['code'] != code) throw const FormatException('another kind of save');
    List<List<dynamic>> rows(String k) => (m[k] as List).cast<List<dynamic>>();
    clock = _d(m['clock']);
    night = m['night'] as int;
    scrapFound = m['scrap'] as bool;
    _rnd = math.Random();
    fires.clear();
    for (final f in rows('fires')) {
      fires.add(Fire(_d(f[0]), _d(f[1]), f[2] as int, fuel: _d(f[3]))
        ..lvl = f[4] as int
        ..slow = _d(f[5])
        ..gas = f.length > 6 ? _d(f[6]) : 0);
    }
    if (fires.isEmpty) throw const FormatException('no campfire');
    for (final r in rows('res')) {
      final k = _named(ResKind.values, r[1]), i = r[0] as int;
      if (k == null || i >= res.length) continue;
      res[i]
        ..kind = k
        ..hp = math.min(_d(r[2]), k.hp)
        ..regrow = _d(r[3]);
    }
    if (m['gas'] == true) drops.clear(); // (older games get the canisters in their cabins now)
    for (final d in rows('drops')) {
      final k = _named(DropKind.values, d[0]);
      if (k != null) drops.add(Drop(_nextId++, k, _d(d[1]), _d(d[2]))..ttl = _d(d[3]));
    }
    for (final s in rows('structs')) {
      final k = _named(StructKind.values, s[0]);
      if (k == null) continue;
      final t = Struct(_nextId++, k, _d(s[1]), _d(s[2]), mat: s[3] as String, rot: s[4] as int, hp: _d(s[6]))
        ..hp = _d(s[5])
        ..open = s[7] as bool
        ..queue = s[8] as int
        ..progress = _d(s[9]);
      (s[10] as Map).forEach((n, v) {
        final k = _named(DropKind.values, n);
        if (k != null) t.items[k] = v as int;
      });
      structs.add(t);
    }
    for (final b in rows('boats')) {
      final k = _named(DropKind.values, b[0]);
      if (!boatDefs.containsKey(k)) continue;
      boats.add(Boat(_nextId++, k!, _d(b[1]), _d(b[2]), _d(b[3]))
        ..life = _d(b[4])
        ..riders.addAll((b[5] as List).cast<int>()));
    }
    for (final p in rows('pools')) {
      pools.add(Pool(_nextId++, p[0] as int, _d(p[1]), _d(p[2]), p[3] as int, p[4] as int, _d(p[5])));
    }
    final open = (m['open'] as List).toSet(), stalls = {for (final t in rows('traders')) t[0] as int: t};
    for (final l in loot) {
      l.open = open.contains(l.id);
      l.trader = (stalls[l.id]?[1] ?? 0) as int;
      l.twin = (stalls[l.id]?[2] ?? 0) as int;
    }
    for (final (i, d) in rows('doors').indexed) {
      if (i >= cabins.length) break;
      for (final (j, g) in cabins[i].gates.indexed) {
        if (j >= d.length) break;
        g.open = d[j] != 0;
        g.broken = d[j] == 2;
        if (g.broken) g.hp = 0;
      }
    }
    for (final a in rows('mobs')) {
      final k = _named(MobKind.values, a[0]);
      if (k == null) continue;
      _add(k, _d(a[1]), _d(a[2]), _d(a[4]), speed: _d(a[5]), dmg: _d(a[6]), reach: _d(a[7]), stop: _d(a[8]), atkCd: _d(a[9]), isl: a[10] as int).hp = _d(a[3]);
    }
    (m['kills'] as Map).forEach((n, v) {
      final k = _named(MobKind.values, n);
      if (k != null) kills[k] = v as int;
    });
    (m['charger'] as Map).forEach((k, v) => _chargerNight[int.parse(k as String)] = v as int);
    (m['raid'] as Map).forEach((k, v) => _raidNight[int.parse(k as String)] = v as int);
    _vendNight = m['vend'] as int;
    _lastVendor = m['vendType'] as int? ?? 0;
    final ids = <int, int>{};
    for (final q in (m['players'] as List).cast<Map<String, dynamic>>()) {
      final p = _playerFrom(q);
      ids[q['id'] as int] = p.id;
      players.add(p);
    }
    (m['away'] as Map? ?? const {}).forEach((k, v) => away[k as String] = (v as Map).cast<String, dynamic>());
    for (final b in boats) {
      final r = [for (final id in b.riders) if (ids[id] != null) ids[id]!];
      b.riders
        ..clear()
        ..addAll(r);
      for (final id in r) {
        _player(id)!
          ..boat = b
          ..isl = -1;
      }
    }
  }
}

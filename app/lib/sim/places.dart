// What is on the outer islands: trees and rocks, loot spots with chests and traders, and lava pools
// (islandRes, genLoot and genLava in server.js; test/parity_test.dart checks that they come out the same), and what the traders sell.
part of 'world.dart';

List<Res> islandRes(Island i, int idx, String code) {
  final rnd = seeded('$code#$idx'), area = math.pi * i.r * i.r, out = <Res>[];
  void add(ResKind k, int n, bool? forest, [String? biome]) {
    for (var c = 0, tries = 0; c < n && tries < n * 40; tries++) {
      final a = rnd() * 6.283, d = 30 + math.sqrt(rnd()) * (edgeR(i, a) - 110), x = i.x + math.cos(a) * d, y = i.y + math.sin(a) * d;
      if (forest != null && inForestPart(i.x, i.y, i.r, x, y) != forest) continue;
      if (biome != null && biomeAt(i, x, y) != biome) continue;
      out.add(Res(k == ResKind.rock && rnd() < goldChance ? ResKind.gold : k, x, y, idx));
      c++;
    }
  }

  int n(double v, int least) => math.max(least, jsRound(v));
  final wood = i.b == 'f' ? 1 : .25, inWood = i.b == 'f' ? null : true; // an island may be forest all over
  add(ResKind.tree, n(area * wood * 1.3e-5, 2), inWood);
  add(ResKind.bush, n(area * wood * 3.2e-6, 1), inWood);
  final half = i.b == 'm' ? .5 : 1;
  if (i.b == 'd' || i.b == 'm') add(ResKind.cactus, n(area * .75 * half * 1.1e-5, 3), false, 'd');
  if (i.b == 's' || i.b == 'm') add(ResKind.pine, n(area * .75 * half * 1.0e-5, 3), false, 's');
  if (i.b == 'l') {
    add(ResKind.rock, n(area * .75 * 1.6e-5, 4), false, 'l');
    add(ResKind.gold, n(area * .75 * .9e-5, 3), false, 'l');
  }
  add(ResKind.rock, n(area * 8e-6, 2), null);
  return out;
}

/// A spot worth visiting: there may be a chest (tier 1 small, 2 silver, 3 golden) and a trader (1-5) next to it.
class Loot {
  Loot(this.id, this.isl, this.x, this.y, this.b, this.seed, this.tier, this.cx, this.cy, this.tx, this.ty, {this.cab = 0, this.kind = 'chest'});
  final int id, isl, seed, tier, cab; // cab: the cabin it is in
  final double x, y, cx, cy;
  double tx, ty; // (the travelling vendor's stall moves with him)
  final String b, kind; // chest, or a cabin's cabinet, barrel, crate, shelf
  int trader = 0, twin = 0;
  bool open = false;
}

double _r0(double v) => jsRound(v).toDouble();

List<Loot> genLoot(List<Island> islands, String code) {
  final out = <Loot>[];
  var id = 1;
  for (var i = 1; i < islands.length; i++) {
    final s = islands[i], rnd = seeded('$code@loot$i'), n = math.max(1, jsRound((5 + (rnd() * 4).floor()) * islandFull(s)));
    for (var k = 0, tries = 0; k < n && tries < 800; tries++) {
      final a = rnd() * 6.283, d = 160 + math.sqrt(rnd()) * math.max(100, edgeR(s, a) - 520), x = s.x + math.cos(a) * d, y = s.y + math.sin(a) * d;
      if (out.any((l) => l.isl == i && hypot(l.x - x, l.y - y) < 500)) continue;
      final q = rnd(), tier = q < .30 ? 1 : q < .50 ? 2 : q < .58 ? 3 : 0, seed = (rnd() * 1e6).floor(), ca = (seed % 628) / 100;
      out.add(Loot(id++, i, _r0(x), _r0(y), biomeAt(s, x, y), seed, tier, _r0(x + math.cos(ca) * 90), _r0(y + math.sin(ca) * 90), _r0(x + math.cos(ca + 3.14159) * 105), _r0(y + math.sin(ca + 3.14159) * 105)));
      k++;
    }
  }
  // one of each of the five traders, each on an island of its own while there are enough
  final rnd = seeded('$code@traders'), isls = out.map((l) => l.isl).toSet().toList();
  for (var t = 1; t <= 5 && isls.isNotEmpty; t++) {
    final free = isls.where((i) => !out.any((l) => l.isl == i && l.trader > 0)).toList(), pool = free.isNotEmpty ? free : isls, isl = pool[(rnd() * pool.length).floor()];
    final c = out.where((l) => l.isl == isl && l.trader == 0).toList();
    if (c.isNotEmpty) c[(rnd() * c.length).floor()].trader = t;
  }
  // each has a twin on another island: whichever is found first stays, the other leaves
  final rnd2 = seeded('$code@twins');
  for (var t = 1; t <= 5; t++) {
    final a = out.where((l) => l.trader == t && l.twin == 0).firstOrNull;
    if (a == null) continue;
    final other = isls.where((i) => i != a.isl).toList(), free = other.where((i) => !out.any((l) => l.isl == i && l.trader > 0)).toList(), pool = free.isNotEmpty ? free : other;
    if (pool.isEmpty) continue;
    final isl = pool[(rnd2() * pool.length).floor()], c = out.where((l) => l.isl == isl && l.trader == 0).toList();
    if (c.isEmpty) continue;
    final b = c[(rnd2() * c.length).floor()]..trader = t;
    a.twin = b.id;
    b.twin = a.id;
  }
  return out;
}

class Lava {
  Lava(this.isl, this.x, this.y, this.r);
  final int isl;
  final double x, y, r;
}

List<Lava> genLava(List<Island> islands, String code, List<Loot> loot) {
  final rnd = seeded('$code@lava'), out = <Lava>[];
  for (var i = 1; i < islands.length; i++) {
    final s = islands[i];
    if (s.b != 'l') continue;
    for (var t = 0, n = 0; t < (s.big ? 900 : 400) && n < (s.big ? 24 : 12); t++) {
      final a = rnd() * 6.283, d = 250 + math.sqrt(rnd()) * math.max(100, edgeR(s, a) - 750), x = s.x + math.cos(a) * d, y = s.y + math.sin(a) * d, r = 60 + rnd() * 80;
      if (biomeAt(s, x, y) != 'l' || biomeAt(s, x + math.cos(a) * r, y + math.sin(a) * r) != 'l') continue;
      if (out.any((q) => hypot(q.x - x, q.y - y) < q.r + r + 160) || loot.any((l) => hypot(l.x - x, l.y - y) < r + 420 || hypot(l.cx - x, l.cy - y) < r + 200 || hypot(l.tx - x, l.ty - y) < r + 200)) continue;
      out.add(Lava(i, _r0(x), _r0(y), _r0(r)));
      n++;
    }
  }
  return out;
}

// ---- traders ----
class Offer {
  const Offer(this.id, this.name, this.emoji, this.about, this.cost, {this.gear, this.item, this.ammo, this.amount = 0});
  final String id, name, emoji, about;
  final Map<DropKind, int> cost;
  final String? gear;
  final DropKind? item, ammo;
  final int amount;
}

class TraderDef {
  const TraderDef(this.name, this.emoji, this.about, this.offers);
  final String name, emoji, about;
  final List<Offer> offers;
}

const Map<int, TraderDef> traders = {
  1: TraderDef('Pelt Trader', '🐺', 'Trades wolf pelts for armor, and lucky rabbit\'s feet for boots.', [
    Offer('phood', 'Pelt Hood', '🧢', 'Head armor: take 10% less damage.', {DropKind.pelt: 4, DropKind.scrap: 3}, gear: 'ah'),
    Offer('plegs', 'Pelt Leggings', '👖', 'Leg armor: take 12% less damage.', {DropKind.pelt: 6, DropKind.scrap: 5}, gear: 'al'),
    Offer('pbody', 'Alpha Mantle', '🦺', 'Body armor: take 23% less damage. The strongest piece.', {DropKind.apelt: 1, DropKind.pelt: 8, DropKind.scrap: 8, DropKind.gold: 2}, gear: 'ab'),
    Offer('boots', 'Rabbit Boots', '🥾', 'You run 25% faster.', {DropKind.foot: 2, DropKind.pelt: 2, DropKind.scrap: 2}, gear: 'bt'),
  ]),
  2: TraderDef('Fisherman', '🎣', 'Sells a fishing rod.', [
    Offer('rod', 'Fishing Rod', '🎣', 'Press ACT at the shore to fish, or next to a fish pool to catch what is in it.', {DropKind.scrap: 4, DropKind.gold: 1}, gear: 'rod'),
  ]),
  3: TraderDef('Blacksmith', '⚒️', 'Trades scrap for weapons, guns included.', [
    Offer('sword', 'Iron Sword', '🗡️', '+8 melee damage.', {DropKind.scrap: 6}, gear: 'sword'),
    Offer('pistol', 'Makeshift Pistol', '🔫', 'AIM, and it fires after 2 seconds; hold AIM to keep firing. 18 damage, long range. Holds 6 rounds, then reloads. Comes with 24 rounds.', {DropKind.scrap: 10}, gear: 'pistol'),
    Offer('rifle', 'Makeshift Rifle', '🎯', 'AIM, and it fires one heavy shot after 2 seconds: 50 damage, very long range. One round, then a long reload. Comes with 10 rounds.', {DropKind.scrap: 18}, gear: 'rifle'),
    Offer('ammoP', 'Pistol rounds', '🔸', '20 rounds for the makeshift pistol.', {DropKind.scrap: 2}, ammo: DropKind.ammoP, amount: 20),
    Offer('ammoR', 'Rifle rounds', '🔹', '8 heavy rounds for the makeshift rifle.', {DropKind.scrap: 3}, ammo: DropKind.ammoR, amount: 8),
  ]),
  4: TraderDef('Boat Dealer', '⚓', 'Sells bigger, faster boats that carry more loot.', [
    Offer('sloop', 'Sloop', '🚤', 'Faster, 3 riders, +2 item slots while aboard. Goes into a slot; tap it at the shore.', {DropKind.scrap: 8, DropKind.gold: 2}, item: DropKind.sloop),
    Offer('galleon', 'Galleon', '🛳️', 'The fastest, 4 riders, +4 item slots while aboard. Goes into a slot; tap it at the shore.', {DropKind.scrap: 20, DropKind.gold: 6}, item: DropKind.galleon),
  ]),
  5: TraderDef('Ability Unlocker', '🔮', 'Unlocks the hidden ability of the character you are playing, for this game.', []),
};

const double cabinEmpty = .35; // how many of the things to open in a cabin hold nothing

extension Places on World {
  Loot? _chestNear(Player p) {
    for (final l in loot) {
      if (l.tier > 0 && !l.open && hypot(p.x - l.cx, p.y - l.cy) < 80) return l;
    }
    return null;
  }

  Loot? _traderNear(Player p) {
    for (final l in loot) {
      if (l.trader > 0 && hypot(p.x - l.tx, p.y - l.ty) < 100) return l;
    }
    final v = vendor?.stall;
    return v != null && v.trader > 0 && hypot(p.x - v.tx, p.y - v.ty) < 100 ? v : null;
  }

  bool nearTrader(Player p, Loot l) => l.trader > 0 && hypot(p.x - l.tx, p.y - l.ty) < 150;

  // (nothing that animals drop: that only comes from hunting)
  void _openChest(Player p, Loot l) {
    if (l.cab > 0 && _rnd.nextDouble() < cabinEmpty) {
      l.open = true;
      events.add(LootEv(l, empty: true));
      events.add(ToastEv("It's empty.", p.id));
      return;
    }
    int r2(int a, int b) => a + _rnd.nextInt(b - a + 1);
    final got = <String>[], t = l.tier;
    void give(DropKind k, int n) {
      n = math.min(n, bagMax - p.bag[k]!);
      if (n <= 0) return;
      p.bag[k] = p.bag[k]! + n;
      got.add('+$n ${k.said}');
      if (k == DropKind.scrap) events.add(DidEv(p.id, 'scrap', n));
    }

    void gas(double chance) {
      if (_rnd.nextDouble() >= chance) return;
      got.add('+1 ⛽');
      if (p.slots.length < slotCap(p)) {
        p.slots.add(DropKind.gas);
      } else {
        _pending.add(_Pending(DropKind.gas, p.x, p.y, .4)); // no slot free: it stays at your feet
      }
    }

    if (l.kind != 'chest') {
      // cabin furniture: scrap, and often something better
      give(DropKind.scrap, r2(2, 5));
      if (_rnd.nextDouble() < .3) give(DropKind.gold, r2(1, 2));
      if (_rnd.nextDouble() < .04) {
        _award(p, 1, 'chest');
        got.add('+1 💎');
      }
      if (_rnd.nextDouble() < .35) _rnd.nextDouble() < .6 ? give(DropKind.ammoP, r2(6, 12)) : give(DropKind.ammoR, r2(3, 5));
      gas(.08);
      return _opened(p, l, '', got);
    }
    give(DropKind.scrap, t == 1 ? r2(2, 4) : t == 2 ? r2(5, 8) : r2(9, 14));
    if (t >= 2) give(DropKind.gold, t == 2 ? r2(1, 2) : r2(3, 5));
    final gems = t == 3 ? r2(2, 4) : t == 2 && _rnd.nextDouble() < .3 ? 1 : 0;
    if (gems > 0) {
      _award(p, gems, 'chest');
      got.add('+$gems 💎');
    }
    if (_rnd.nextDouble() < (t == 1 ? .25 : .5)) {
      final m = t == 3 ? 2 : 1;
      _rnd.nextDouble() < .6 ? give(DropKind.ammoP, r2(6, 12) * m) : give(DropKind.ammoR, r2(3, 5) * m);
    }
    gas(t == 1 ? .1 : t == 2 ? .15 : .25);
    _opened(p, l, '${['', 'Small', 'Silver', 'Golden'][t]} chest', got);
  }

  void _opened(Player p, Loot l, String name, List<String> got) {
    l.open = true;
    scrapFound = true;
    events.add(DidEv(p.id, 'loot'));
    events.add(LootEv(l));
    final what = got.isEmpty ? 'Your bag is full' : got.join('  ');
    events.add(ToastEv(l.cab > 0 ? what : '$name: $what', p.id)); // in a cabin: only what you got
  }

  /// What this trader offers this player. The Ability Unlocker only has the ability of the class being played.
  List<Offer> offers(Player p, Loot l) {
    if (l.trader != 5) return traders[l.trader]?.offers ?? const [];
    final a = p.cls.ability;
    return [Offer('ability', a.name, a.emoji, '${a.about} Recharges in ${a.cd.round()} s. Yours for this game.', abilityCost(p.cls))];
  }

  bool hasOffer(Player p, Offer o) => o.id == 'ability' ? p.ability : o.gear != null && p.gear.contains(o.gear);
  bool canAfford(Player p, Offer o) => o.cost.entries.every((e) => p.bag[e.key]! >= e.value); // (from your own bag)

  Result trade(Player p, Loot l, Offer o) {
    if (p.down || !nearTrader(p, l)) return _no('Stand next to the trader.');
    if (hasOffer(p, o)) return _no('You already have that.');
    if (!canAfford(p, o)) return _no('You need ${o.cost.entries.map((e) => '${e.value} ${e.key.said}').join(', ')} in your bag.');
    for (final e in o.cost.entries) {
      p.bag[e.key] = p.bag[e.key]! - e.value;
    }
    void rounds(DropKind k, int n) => p.bag[k] = math.min(bagMax, p.bag[k]! + n);
    if (o.id == 'ability') p.ability = true;
    if (o.gear != null) {
      p.gear.add(o.gear!);
      final g = Gun.values.where((g) => g.name == o.gear).firstOrNull;
      if (g != null) {
        p.gun = g; // a gun you just bought is in your hands, and comes with some rounds
        p.mag[g] = g.size;
        p.reload = p.raised = 0;
        rounds(g.ammo, g == Gun.pistol ? 18 : 9);
      }
    }
    if (o.ammo != null) rounds(o.ammo!, o.amount);
    if (o.item != null) {
      if (p.slots.length < slotCap(p)) {
        p.slots.add(o.item!);
      } else {
        final (x, y) = landPoint(p.x + 30, p.y + 30, 50);
        _pending.add(_Pending(o.item!, x, y, .2));
      }
    }
    events.add(DidEv(p.id, 'trade'));
    return _yes('Deal!');
  }

  void _stepTwins(double dt) {
    if ((_twinT -= dt) > 0) return;
    _twinT = .33;
    for (final l in loot) {
      if (l.twin == 0 || l.trader == 0 || !_up.any((p) => hypot(p.x - l.tx, p.y - l.ty) < 450)) continue;
      final o = loot.where((q) => q.id == l.twin).firstOrNull;
      l.twin = 0;
      if (o == null) continue;
      o.twin = o.trader = 0;
      events.add(GoneEv(o.tx, o.ty));
      events.add(ToastEv('You found the ${traders[l.trader]!.name}! The other one has left.'));
    }
  }

  // ---- the sea's edge ----
  int landAt(double x, double y, [double m = 30]) {
    for (final (i, s) in islands.indexed) {
      if (inIsland(s, x, y, m)) return i;
    }
    return -1;
  }

  bool isWater(double x, double y) => hypot(x, y) <= worldR && !islands.any((s) => inIsland(s, x, y, -40));

  /// The nearest island, and how far out to sea from its shore (negative: inland).
  (Island, double) nearestShore(double x, double y) {
    var best = islands.first, bd = 1e9;
    for (final s in islands) {
      final c = hypot(x - s.x, y - s.y);
      if (c - s.r * shapeMax > bd) continue;
      final d = c - edgeRat(s, x, y);
      if (d < bd) {
        bd = d;
        best = s;
      }
    }
    return (best, bd);
  }

  /// The nearest place on land, at least [m] in from the shore.
  (double, double) landPoint(double x, double y, [double m = 30]) {
    final s = nearestShore(x, y).$1, dx = x - s.x, dy = y - s.y, len = math.max(.01, hypot(dx, dy)), k = math.min(len, edgeRat(s, x, y) - m) / len;
    return (s.x + dx * k, s.y + dy * k);
  }

  /// Keeps something at least [m] in from the shore of its own island.
  (double, double) _ashore(Island s, double x, double y, double m) {
    final dx = x - s.x, dy = y - s.y, d = hypot(dx, dy);
    if (d < s.r * (2 - shapeMax) - m) return (x, y); // well inland
    final e = edgeRat(s, x, y) - m;
    return d <= e ? (x, y) : (s.x + dx * e / d, s.y + dy * e / d);
  }
}

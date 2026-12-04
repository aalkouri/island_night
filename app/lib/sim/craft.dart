// Crafting, building, cooking and smelting (public/recipes.js and craft / cook / smelterLoad / chestOp / dismantle in server.js).
part of 'world.dart';

/// What can be put up in or near the camp.
enum StructKind {
  bench(30, 0), chest(26, 0), pot(24, 0), smelter(30, 0), wall(24, 150), gate(52, 50), spike(30, 120), trap(18, 0), cwall(11, 0), gun(20, 260), flame(20, 320), dish(34, 0);

  const StructKind(this.r, this.hp);
  final double r, hp;
  bool get station => index <= smelter.index; // has a menu
  bool get flat => this == spike || this == trap; // walked over
  bool get turret => this == gun || this == flame;
  bool get turns => this == wall || this == gate;
  double get fireClear => 46 + r + 10; // how far its middle must be from the fire
}

class Struct {
  Struct(this.id, this.kind, this.x, this.y, {this.mat = '', double? hp, this.rot = 0, double? len, double? rad, this.cab, this.side = 0})
      : hp = hp ?? kind.hp,
        maxHp = hp ?? kind.hp,
        len = len ?? (kind == StructKind.gate ? 52 : 0),
        rad = rad ?? (kind == StructKind.gate ? 12 : kind.r);
  final int id;
  final StructKind kind;
  final String mat; // '' wood, 'r' rock, 'm' metal, 'c' a cabin's door
  final double len, rad; // its solid body: a bar this long each way from its middle (0: round), this thick each way
  final Cabin? cab; // the cabin whose door this is,
  final int side; // and on which side of it
  bool broken = false; // a smashed cabin door hangs open until morning
  final double x, y, maxHp;
  final int rot; // eighths of a turn
  double hp, hurtT = 0;
  bool open = false, dead = false;
  final Map<DropKind, int> items = {}; // what is in a chest
  int queue = 0; // scrap still to be smelted
  double progress = 0;
  double angle = 0, cd = 0, firing = 0; // a turret: where it points, until its next shot, how long its flame still shows

  bool get solid => !kind.flat && !(kind == StructKind.gate && open);
  bool get blocks => kind.turret || kind == StructKind.wall || kind == StructKind.cwall || (kind == StructKind.gate && !open);

  /// The nearest point of its solid body, and how wide that is. A gate is a 104-long bar, a cabin's wall any length; the rest are round.
  (double, double, double) solidAt(double px, double py) {
    if (len == 0) return (x, y, rad);
    final a = rot * math.pi / 4, ux = math.cos(a), uy = math.sin(a), t = ((px - x) * ux + (py - y) * uy).clamp(-len, len);
    return (x + ux * t, y + uy * t, rad);
  }

  bool far(double px, double py) {
    final e = math.max(kind.r, rad) + len + 100;
    return (px - x).abs() > e || (py - y).abs() > e;
  }
}

class Recipe {
  const Recipe(this.id, this.name, this.emoji, this.about, {this.build, this.gear, this.item, this.mat = '', this.hp, this.max = 99, this.wood = 0, this.stone = 0, this.scrap = 0, this.gold = 0, this.gas = 0});
  final String id, name, emoji, about, mat;
  final StructKind? build;
  final String? gear;
  final DropKind? item;
  final double? hp;
  final int max, wood, stone, scrap, gold, gas;
  Map<DropKind, int> get cost => {if (wood > 0) DropKind.wood: wood, if (stone > 0) DropKind.stone: stone, if (scrap > 0) DropKind.scrap: scrap, if (gold > 0) DropKind.gold: gold, if (gas > 0) DropKind.gas: gas};
  bool get turns => build?.turns ?? false;

  /// Which part of the crafting menu it is in.
  String get section => gear != null ? 'Tools' : build == StructKind.wall || build == StructKind.gate || build == StructKind.spike || (build?.turret ?? false) || item == DropKind.trap ? 'Defensive Structures' : 'Crafts';
}

const recipeSections = ['Tools', 'Crafts', 'Defensive Structures'];

const List<Recipe> recipes = [
  Recipe('bench', 'Crafting Bench', '🛠️', 'Place it in your camp (inside the fire ring) to unlock more recipes.', build: StructKind.bench, wood: 10, stone: 5),
  Recipe('axe', 'Stone Axe', '🪓', 'Trees fall in 3 hits instead of 4.', gear: 'axe', wood: 3, stone: 4),
  Recipe('pick', 'Stone Pickaxe', '⛏️', 'Rocks break in 2 hits instead of 3.', gear: 'pick', wood: 3, stone: 5),
  Recipe('spear', 'Wooden Spear', '🔱', '+6 damage, and your attack becomes a long-reaching poke straight ahead.', gear: 'spear', wood: 4, stone: 3),
  Recipe('spike', 'Spike Strip', '🗡️', 'Hurts anything hostile that runs over it until it wears out. You can walk on it.', build: StructKind.spike, max: 12, scrap: 3),
  Recipe('trap', 'Trap', '🪤', 'Goes into a slot. Tap it to set it down. The Charger is stuck on it for 20 seconds.', item: DropKind.trap, scrap: 2),
  Recipe('wall', 'Wood Wall', '🚧', 'Blocks aliens until they break it down. Placed in front of you, near camp.', build: StructKind.wall, max: 60, wood: 6),
  Recipe('gate', 'Wood Gate', '🚪', 'About two walls wide. ACT opens and closes it. Weaker than a wall.', build: StructKind.gate, max: 8, wood: 12),
  Recipe('chest', 'Storage Chest', '📦', 'Only takes things in. Everything inside is used automatically when anyone crafts.', build: StructKind.chest, max: 1, wood: 15, stone: 5),
  Recipe('pot', 'Cooking Pot', '🍲', 'Press ACT next to it to cook food and drinks.', build: StructKind.pot, max: 1, wood: 5, stone: 15),
  Recipe('smelter', 'Smelter', '⚒️', 'Every 5 rocks you put in smelt into 1 metal scrap.', build: StructKind.smelter, max: 1, wood: 10, stone: 25),
  Recipe('rockwall', 'Rock Wall', '🧱', 'Three times as tough as a wood wall.', build: StructKind.wall, mat: 'r', hp: 450, max: 60, stone: 8),
  Recipe('rockgate', 'Rock Gate', '🏰', 'Three times as tough as a wood gate.', build: StructKind.gate, mat: 'r', hp: 150, max: 8, stone: 16),
  Recipe('boat', 'Boat', '⛵', 'Takes two players across the sea to other islands. It goes into a slot: at the shore, face the sea and tap it.', item: DropKind.boat, wood: 20, scrap: 4),
  Recipe('campfire', 'Campfire', '🔥', 'Goes into a slot. Tap it to light a fire where you stand on an outer island, away from the shore. One per island. It works just like the fire at home.', item: DropKind.campfire, wood: 25, stone: 10),
  Recipe('metalwall', 'Metal Wall', '⬜', 'Three times as tough as a rock wall.', build: StructKind.wall, mat: 'm', hp: 1350, max: 60, scrap: 4),
  Recipe('metalgate', 'Metal Gate', '🔩', 'Three times as tough as a rock gate.', build: StructKind.gate, mat: 'm', hp: 450, max: 8, scrap: 8),
  Recipe('gunturret', 'Gun Turret', '🔫', 'Shoots whatever attacks the camp, from far away. Enemies can break it.', build: StructKind.gun, max: 4, wood: 15, stone: 15, scrap: 20),
  Recipe('flameturret', 'Flamethrower Turret', '🔥', 'Burns everything that comes close. Needs a gas canister, from a cabin or a chest.', build: StructKind.flame, max: 3, stone: 20, scrap: 15, gas: 1),
  Recipe('dish', 'Satellite Dish', '📡', 'Shows a huge part of the map around it, about three islands across every way.', build: StructKind.dish, max: 1, wood: 120, stone: 120, scrap: 150, gold: 30),
];

const Map<DropKind, Map<DropKind, int>> foods = {
  DropKind.juice: {DropKind.food: 2},
  DropKind.tea: {DropKind.food: 3},
  DropKind.steak: {DropKind.food: 2, DropKind.meat: 2},
  DropKind.fishc: {DropKind.fish1: 1},
  DropKind.fishr: {DropKind.fish2: 1},
  DropKind.fishl: {DropKind.fish3: 1},
};

const int slotMax = 3, chestCap = 500, smeltCost = 5, smeltQueue = 5;
const double smeltSec = 10, reach = 62, placeAhead = 58, trapSec = 20, gasSec = 120, dishR = 15000; // dishR: how far a satellite dish sees
const List<DropKind> chestTakes = [DropKind.wood, DropKind.stone, DropKind.food, DropKind.scrap];

typedef Result = ({bool ok, String msg});
Result _no(String m) => (ok: false, msg: m);
Result _yes(String m) => (ok: true, msg: m);

extension Crafting on World {
  bool _in(Fire f, double x, double y) => hypot(x - f.x, y - f.y) < f.ring;
  bool benchIn(Fire f) => structs.any((s) => s.kind == StructKind.bench && _in(f, s.x, s.y));
  bool near(Player p, Struct s) => structs.contains(s) && hypot(p.x - s.x, p.y - s.y) < s.kind.r + reach + 30;

  /// How much of something you can use: your bag, then the chests.
  int pool(Player p, DropKind k) => structs.fold(p.bag[k]! + (k.item ? p.slots.where((q) => q == k).length : 0), (n, s) => n + (s.items[k] ?? 0));
  bool canPay(Player p, Map<DropKind, int> cost) => cost.entries.every((e) => pool(p, e.key) >= e.value);

  void _pay(Player p, Map<DropKind, int> cost) {
    for (final e in cost.entries) {
      var need = e.value;
      while (e.key.item && need > 0 && p.slots.remove(e.key)) {
        need--;
      }
      final own = math.min(p.bag[e.key]!, need);
      p.bag[e.key] = p.bag[e.key]! - own;
      need -= own;
      for (final s in structs) {
        final take = math.min(s.items[e.key] ?? 0, need);
        if (take > 0) s.items[e.key] = s.items[e.key]! - take;
        need -= take;
      }
    }
  }

  (double, double) placeSpot(Player p) => (p.x + math.cos(p.facing) * placeAhead, p.y + math.sin(p.facing) * placeAhead);

  /// This camp already has as many of these stations as it can have.
  bool atMost(Fire f, Recipe r) => r.build != null && r.build!.station && structs.where((s) => s.kind == r.build && _in(f, s.x, s.y)).length >= r.max;

  /// Why this cannot be built or crafted right now, or null.
  String? problem(Player p, Recipe r) {
    if (p.down) return 'You are down.';
    final f = campAt(p.x, p.y);
    if (f == null) return 'Stand inside a camp to craft.';
    final bench = benchIn(f);
    if (r.id == 'bench' && bench) return 'This camp already has a crafting bench.';
    if (r.id != 'bench' && !bench) return 'Build a crafting bench in this camp first.';
    if (r.scrap > 0 && !scrapFound) return 'Find metal scrap first.';
    if (r.gear != null && p.gear.contains(r.gear)) return 'You already have that.';
    if (!canPay(p, r.cost)) return 'Not enough materials (your bag plus the chests).';
    final k = r.build;
    if (k == null) return null;
    final (x, y) = placeSpot(p);
    final d = hypot(x - f.x, y - f.y), ring = f.ring;
    if (cabinAt(x, y, k.r + 20) != null) return 'There is a cabin in the way.';
    if (d < k.fireClear) return 'Too close to the fire.';
    if (k.station && d > ring) return 'Stand inside the fire ring, facing a free spot.';
    if (!k.station && d > ring + 200) return 'Walls go in or just outside the camp.';
    if (!inIsland(islands[f.isl], x, y, 50)) return 'Too close to the water.';
    if (structs.where((s) => s.kind == k && s.mat == r.mat && hypot(s.x - f.x, s.y - f.y) < ring + (k.station ? 0 : 200)).length >= r.max) return 'You have built the maximum number of those.';
    for (final s in structs) {
      final wallish = !s.kind.station && s.kind != StructKind.trap;
      final need = k.station && s.kind.station ? 120.0 : k.station || !wallish ? 80.0 : s.kind.r + k.r - 4;
      if (hypot(s.x - x, s.y - y) < need) return need > 60 ? 'Too close to another structure.' : 'Something is already there. Turn and try another spot.';
    }
    return null;
  }

  Result craft(Player p, Recipe r, [int rot = 0]) {
    final why = problem(p, r);
    if (why != null) return _no(why);
    _pay(p, r.cost);
    if (r.gear != null) {
      p.gear.add(r.gear!);
      return _yes('${r.name} crafted!');
    }
    if (r.item != null) {
      if (p.slots.length < slotCap(p)) {
        p.slots.add(r.item!);
        return _yes('${r.name} crafted - it is in your slot.');
      }
      _pending.add(_Pending(r.item!, p.x + 30, p.y + 30, .2));
      return _yes('${r.name} crafted - your slots are full, so it dropped on the floor.');
    }
    if (r.build == StructKind.wall || r.build == StructKind.gate) events.add(DidEv(p.id, 'wall'));
    final (x, y) = placeSpot(p);
    structs.add(Struct(_nextId++, r.build!, x, y, mat: r.mat, hp: r.hp, rot: r.turns ? rot % 8 : 0));
    events.add(BuildEv(x, y));
    if (r.build == StructKind.dish) events.add(DishEv(x, y));
    return _yes(r.id == 'bench' ? 'Crafting bench placed! More recipes unlocked.' : '${r.name} placed.');
  }

  /// Takes a station apart: its materials drop around it.
  Result dismantle(Player p, Struct s) {
    if (p.down || !near(p, s) || !s.kind.station) return _no('Stand next to it to dismantle it.');
    final r = recipes.firstWhere((r) => r.build == s.kind), out = {DropKind.wood: r.wood, DropKind.stone: r.stone + s.queue * smeltCost};
    for (final e in s.items.entries) {
      final fit = math.max(0, math.min(e.value, bagMax - p.bag[e.key]!));
      p.bag[e.key] = p.bag[e.key]! + fit;
      out[e.key] = (out[e.key] ?? 0) + math.min(e.value - fit, 25);
    }
    structs.remove(s);
    for (final e in out.entries) {
      for (var i = 0; i < e.value; i++) {
        _pop(e.key, s, _rnd.nextDouble() * tau, 16 + _rnd.nextDouble() * 30);
      }
    }
    events.add(BuildEv(s.x, s.y));
    return _yes('${r.name} dismantled.${s.items.values.any((n) => n > 0) ? ' What was inside went into your bag; what did not fit ($bagMax max) is on the floor.' : ''}');
  }

  void _pop(DropKind k, Struct s, [double? angle, double? out]) {
    final a = angle ?? math.pi * (.15 + _rnd.nextDouble() * .7), d = s.kind.r + (out ?? 24 + _rnd.nextDouble() * 18); // lands in front of it
    _pending.add(_Pending(k, s.x + math.cos(a) * d, s.y + math.sin(a) * d, .45));
  }

  Result smelt(Player p, Struct s, int n) {
    if (p.down || !near(p, s)) return _no('Stand next to the smelter.');
    final room = smeltQueue - s.queue, k = math.min(math.min(n, room), pool(p, DropKind.stone) ~/ smeltCost);
    if (room <= 0) return _no('The smelter is full.');
    if (k <= 0) return _no('Need $smeltCost rocks to smelt (your bag plus the chests).');
    _pay(p, {DropKind.stone: k * smeltCost});
    if (s.queue == 0) s.progress = 0;
    s.queue += k;
    events.add(StationEv('smelterStart', s.x, s.y));
    return _yes('Put in ${k * smeltCost} rocks.');
  }

  void deposit(Player p, Struct s, DropKind k, int n) {
    if (p.down || !near(p, s) || !chestTakes.contains(k)) return;
    final m = math.min(math.min(n, p.bag[k]!), chestCap - (s.items[k] ?? 0));
    if (m <= 0) return;
    p.bag[k] = p.bag[k]! - m;
    s.items[k] = (s.items[k] ?? 0) + m;
    events.add(StationEv('chest', s.x, s.y));
  }

  Result cook(Player p, Struct s, DropKind dish) {
    final cost = foods[dish]!;
    if (p.down || !near(p, s)) return _no('Stand next to a cooking pot.');
    if (!canPay(p, cost)) return _no('Not enough ingredients (your bag plus the chests).');
    _pay(p, cost);
    _pop(dish, s);
    events.add(StationEv('cook', s.x, s.y));
    events.add(DidEv(p.id, 'cook'));
    return _yes('${dish.title} popped out of the pot!');
  }

  /// Eats or drinks what is in a slot, or sets a trap down.
  Result useSlot(Player p, int i) {
    if (p.down || i >= p.slots.length) return _no('');
    final k = p.slots[i];
    switch (k) {
      case DropKind.trap:
        if (p.boat != null) return _no('Not from a boat.');
        if (fireNear(p.x, p.y, StructKind.trap.fireClear) != null) return _no('Too close to the fire.');
        if (structs.any((s) => s.kind == StructKind.trap && hypot(s.x - p.x, s.y - p.y) < 36)) return _no('There is already a trap here.');
        structs.add(Struct(_nextId++, StructKind.trap, p.x, p.y));
        events.add(BuildEv(p.x, p.y));
      case DropKind.gas:
        final f = fireNear(p.x, p.y, 120);
        if (f == null) return _no('Stand next to a campfire to pour it in.');
        f.fuel = fuelMax(f.lvl);
        f.gas = gasSec;
        events.add(FeedEv(f, false));
      case DropKind.juice:
        p.hp = math.min(p.maxHp, p.hp + 40);
      case DropKind.steak:
        p.hp = math.min(p.maxHp, p.hp + 80);
      case DropKind.tea:
        p.tea = 60;
      case DropKind.fishc:
        p.hp = math.min(p.maxHp, p.hp + 50);
        p.buffs.regen = 15;
      case DropKind.fishr:
        p.hp = p.maxHp;
        p.buffs.regen2 = 30;
      case DropKind.fishl:
        p.buffs.safe = 10;
      case DropKind.boat || DropKind.sloop || DropKind.galleon:
        return _placeBoat(p, i);
      case DropKind.campfire:
        return _placeCampfire(p, i);
      default:
        return _no('');
    }
    p.slots.removeAt(i);
    return _yes(k == DropKind.trap ? 'Trap set.' : k == DropKind.gas ? 'The fire is full, and burns slower for 2 minutes.' : k == DropKind.tea ? '${k.title}: +25% speed for a minute' : k == DropKind.fishl ? '${k.title}: nothing can hurt you for 10 seconds' : '${k.title}: healed');
  }

  void _stepStructs(double dt) {
    for (final s in structs) {
      s.hurtT = math.max(0, s.hurtT - dt);
      if (s.queue > 0 && (s.progress += dt) >= smeltSec) {
        s.progress = 0;
        s.queue--;
        _pop(DropKind.scrap, s);
        events.add(StationEv('smeltDone', s.x, s.y));
      }
      if (s.kind.turret) _stepTurret(s, dt);
      if (s.kind != StructKind.spike) continue;
      for (final m in mobs) {
        if (m.hp <= 0 || m.kind == MobKind.charger || m.kind.prey || m.air || hypot(m.x - s.x, m.y - s.y) > 36 || (m.spikeT -= dt) > 0) continue;
        m.spikeT = .5;
        m.hp -= 10;
        if (m.hp > 0) events.add(MobHitEv(m));
        m.chase = true; // an animal fights back
        _hitWall(s, 3);
        if (s.dead) break;
      }
    }
    structs.removeWhere((s) => s.dead);
  }

  bool _foe(Mob m) => m.hp > 0 && m.kind != MobKind.charger && (m.kind.night || m.kind.raider || m.kind.beast && m.state == 1);

  /// A turret you built: a gun with a long range, or a flame close by.
  void _stepTurret(Struct s, double dt) {
    final fire = s.kind == StructKind.flame;
    s.cd -= dt;
    s.firing = math.max(0, s.firing - dt);
    if (s.cd > 0) return;
    Mob? best;
    var bd = fire ? 170.0 : 420.0;
    for (final m in mobs) {
      if (!_foe(m)) continue;
      final d = hypot(m.x - s.x, m.y - s.y);
      if (d < bd) {
        bd = d;
        best = m;
      }
    }
    if (best == null) {
      s.cd = .1;
      return;
    }
    s.angle = math.atan2(best.y - s.y, best.x - s.x);
    Player? owner; // whoever is nearest is paid for it
    var od = 1e9;
    for (final p in players) {
      final d = hypot(p.x - s.x, p.y - s.y);
      if (d < od) {
        od = d;
        owner = p;
      }
    }
    if (!fire) {
      s.cd = .7;
      s.firing = .12;
      bullets.add(Bullet(s.x, s.y, math.cos(s.angle) * 800, math.sin(s.angle) * 800, 12, .65, owner?.id ?? 0, 4));
      events.add(StationEv('shot', s.x, s.y));
      return;
    }
    if (s.firing <= .05) events.add(StationEv('flame', s.x, s.y));
    s.cd = .25;
    s.firing = .4;
    for (final m in mobs) {
      if (!_foe(m) || hypot(m.x - s.x, m.y - s.y) > 190 || angDiff(math.atan2(m.y - s.y, m.x - s.x), s.angle).abs() > .45) continue;
      m.hp -= 8;
      if (m.hp > 0) {
        events.add(MobHitEv(m));
      } else if (owner != null) {
        _credit(owner, m);
      }
    }
  }

  void _hitWall(Struct s, double dmg) {
    if (s.kind == StructKind.cwall || s.hp <= 0) return;
    s.hp -= dmg;
    s.hurtT = 2;
    if (s.hp <= 0 && s.cab != null) {
      s.hp = 0;
      s.broken = s.open = true;
    } else if (s.hp <= 0) {
      s.dead = true;
    }
    events.add(WallHitEv(s));
  }

  Struct? _gateNear(Player p) {
    Struct? best;
    var bd = 70.0;
    for (final s in _solidsNear(p.x, p.y)) {
      if (s.kind != StructKind.gate) continue;
      final (qx, qy, _) = s.solidAt(p.x, p.y);
      final d = hypot(p.x - qx, p.y - qy);
      if (d < bd) {
        bd = d;
        best = s;
      }
    }
    return best;
  }

  /// The station ACT would open (unless the fire is closer).
  Struct? _stationNear(Player p) {
    Struct? best;
    final f = fireNear(p.x, p.y);
    var bd = f == null ? 1e9 : hypot(p.x - f.x, p.y - f.y);
    for (final s in structs) {
      final d = hypot(p.x - s.x, p.y - s.y);
      if (!s.kind.station || d >= s.kind.r + reach || d >= bd) continue;
      bd = d;
      best = s;
    }
    return best;
  }

  /// Pushes something of this radius out of every solid structure.
  (double, double) _outOfStructs(double x, double y, double rad) {
    for (final s in _solidsNear(x, y)) {
      if (!s.solid || s.far(x, y)) continue;
      final (qx, qy, qr) = s.solidAt(x, y);
      final d = hypot(x - qx, y - qy), min = qr + rad;
      if (d < min && d > .01) {
        x = qx + (x - qx) / d * min;
        y = qy + (y - qy) / d * min;
      }
    }
    return (x, y);
  }

  /// Moves something by (dx, dy) in steps of at most 8px, pushed out of walls after each one, so a big knock-back cannot jump through a thin cabin wall.
  (double, double) _shove(double x, double y, double dx, double dy, double rad) {
    final n = math.max(1, (hypot(dx, dy) / 8).ceil());
    for (var k = 0; k < n; k++) {
      x += dx / n;
      y += dy / n;
      if (rad < 0) continue;
      final o = _outOfStructs(x, y, rad);
      x = o.$1;
      y = o.$2;
    }
    return (x, y);
  }

  // ---- how enemies deal with walls ----
  static const _cell = 20.0, _half = 30, _n = 61;

  /// Grid cells round a player that are blocked: the index of the wall in [walls], or -1.
  List<int> _blocked(Player p, List<Struct> walls) {
    final blk = List.filled(_n * _n, -1), ox = p.x - _half * _cell, oy = p.y - _half * _cell;
    for (final (wi, s) in walls.indexed) {
      final rr = s.rad + 12, e = s.len + rr;
      final x0 = math.max(0, ((s.x - e - ox) / _cell).floor()), x1 = math.min(_n - 1, ((s.x + e - ox) / _cell).ceil());
      final y0 = math.max(0, ((s.y - e - oy) / _cell).floor()), y1 = math.min(_n - 1, ((s.y + e - oy) / _cell).ceil());
      for (var i = x0; i <= x1; i++) {
        for (var j = y0; j <= y1; j++) {
          final cx = ox + (i + .5) * _cell, cy = oy + (j + .5) * _cell;
          final (qx, qy, _) = s.solidAt(cx, cy);
          if (hypot(cx - qx, cy - qy) < rr) blk[i * _n + j] = wi;
        }
      }
    }
    return blk;
  }

  List<Struct> _wallsAround(Player p, {bool cabins = false}) => [
        for (final s in cabins ? _solidsNear(p.x, p.y, _half * _cell + 80) : structs)
          if (s.blocks && (s.x - p.x).abs() < _half * _cell + 80 + s.len && (s.y - p.y).abs() < _half * _cell + 80 + s.len) s
      ];

  /// The walls that shut this player in completely, or null. Worked out twice a second.
  List<Struct>? _enclosure(Player p) {
    if (time - p._encAt < .5) return p._enc;
    p._encAt = time;
    p._enc = p._encCab = null;
    final cab = cabinAt(p.x, p.y);
    if (cab != null && cab.gates.every((g) => !g.open)) {
      p._encCab = cab; // shut inside a cabin: its doors are what enemies break
      return p._enc = [...cab.gates];
    }
    final walls = _wallsAround(p);
    if (walls.length < 3) return null;
    final blk = _blocked(p, walls), seen = List.filled(_n * _n, false), q = [_half * _n + _half], hit = <int>{};
    seen[q[0]] = true;
    for (var qi = 0; qi < q.length; qi++) {
      final c = q[qi], i = c ~/ _n, j = c % _n;
      if (i == 0 || j == 0 || i == _n - 1 || j == _n - 1) return null; // got out
      for (final n in [c + _n, c - _n, c + 1, c - 1]) {
        if (seen[n]) continue;
        if (blk[n] >= 0) {
          hit.add(blk[n]);
          continue;
        }
        seen[n] = true;
        q.add(n);
      }
    }
    return p._enc = hit.isEmpty ? null : [for (final i in hit) walls[i]];
  }

  void _pathField(Player p) {
    if (time - p._pathAt < .4) return;
    p._pathAt = time;
    final walls = _wallsAround(p, cabins: true);
    if (walls.isEmpty) {
      p._blk = p._dist = null;
      return;
    }
    final blk = _blocked(p, walls), dist = List.filled(_n * _n, -1), q = [_half * _n + _half];
    dist[q[0]] = 0;
    for (var qi = 0; qi < q.length; qi++) {
      final c = q[qi], i = c ~/ _n, j = c % _n;
      for (var di = -1; di <= 1; di++) {
        for (var dj = -1; dj <= 1; dj++) {
          final ni = i + di, nj = j + dj;
          if ((di == 0 && dj == 0) || ni < 0 || nj < 0 || ni >= _n || nj >= _n) continue;
          final n = ni * _n + nj;
          if (dist[n] >= 0 || blk[n] >= 0) continue;
          if (di != 0 && dj != 0 && (blk[ni * _n + j] >= 0 || blk[i * _n + nj] >= 0)) continue; // no squeezing between two corners
          dist[n] = dist[c] + 1;
          q.add(n);
        }
      }
    }
    p._blk = blk;
    p._dist = dist;
    p._px = p.x - _half * _cell;
    p._py = p.y - _half * _cell;
  }

  /// Is a wall between here and the player, and which way leads round it (0, 0 = none)?
  (bool, double, double) _pathStep(Player p, double x, double y) {
    _pathField(p);
    final blk = p._blk, dist = p._dist, ox = p._px, oy = p._py;
    if (blk == null || dist == null) return (false, 0, 0);
    final i = ((x - ox) / _cell).floor(), j = ((y - oy) / _cell).floor();
    if (i < 0 || j < 0 || i >= _n || j >= _n) return (false, 0, 0);
    var blocked = false;
    final len = hypot(p.x - x, p.y - y);
    for (var s = 12.0; s < len && !blocked; s += 12) {
      final ci = ((x + (p.x - x) * s / len - ox) / _cell).floor(), cj = ((y + (p.y - y) * s / len - oy) / _cell).floor();
      blocked = ci >= 0 && cj >= 0 && ci < _n && cj < _n && blk[ci * _n + cj] >= 0;
    }
    if (!blocked) return (false, 0, 0);
    var bi = -1, bj = -1, bd = dist[i * _n + j] >= 0 ? dist[i * _n + j] : 1 << 30;
    for (var di = -1; di <= 1; di++) {
      for (var dj = -1; dj <= 1; dj++) {
        final ni = i + di, nj = j + dj;
        if ((di == 0 && dj == 0) || ni < 0 || nj < 0 || ni >= _n || nj >= _n) continue;
        final v = dist[ni * _n + nj];
        if (v >= 0 && v < bd) {
          bd = v;
          bi = ni;
          bj = nj;
        }
      }
    }
    if (bi < 0) return (true, 0, 0);
    final cx = ox + (bi + .5) * _cell - x, cy = oy + (bj + .5) * _cell - y, d = math.max(.01, hypot(cx, cy));
    return (true, cx / d, cy / d);
  }

  Struct? _nearWall(Iterable<Struct> list, double x, double y) {
    Struct? best;
    var bd = 1e9;
    for (final s in list) {
      final (qx, qy, _) = s.solidAt(x, y);
      final d = hypot(qx - x, qy - y);
      if (d < bd) {
        bd = d;
        best = s;
      }
    }
    return best;
  }

  Struct? _wallToBreak(double x, double y) => _nearWall(_solidsNear(x, y, 500).where((s) => s.blocks && s.hp > 0 && (s.x - x).abs() < 500 && (s.y - y).abs() < 500), x, y);

  /// Keeps count of how long a wall has been in the way; after 5 s the enemy turns on the nearest one for up to 8 s.
  void _stuckBehind(Mob m, bool blocked, double dt) {
    if (!blocked) {
      m.blockT = 0;
      return;
    }
    if ((m.blockT += dt) <= 5) return;
    m.blockT = 0;
    m.wall = _wallToBreak(m.x, m.y);
    m.wallT = 8;
  }

  /// The wall this enemy is busy breaking, if it still is.
  Struct? _busyWall(Mob m, double dt) {
    final w = m.wall;
    if (w == null) return null;
    if (w.dead || !w.blocks || (m.wallT -= dt) <= 0) {
      m.wall = null;
      m.blockT = 0;
    }
    return m.wall;
  }
}

// The game rules, with no drawing code in here: they run on the phone (later: on the host's phone in co-op) and in tests without a screen.
// Ported from class Room in server.js: walking and running, gathering, campfires, day and night, fighting (creatures.dart), crafting and
// building (craft.dart), the outer islands and their traders (places.dart), cabins, villages and the travelling vendor, boats and fish (sea.dart),
// guns and abilities (abilities.dart), saving (save.dart).
import 'dart:convert';
import 'dart:math' as math;
import 'shapes.dart';
part 'abilities.dart';
part 'cabins.dart';
part 'classes.dart';
part 'craft.dart';
part 'creatures.dart';
part 'net.dart';
part 'places.dart';
part 'save.dart';
part 'sea.dart';
part 'villages.dart';

const double daySec = 90, duskSec = 30, nightSec = 60, cycleSec = daySec + duskSec + nightSec;
const int bagMax = 99, fireMax = 20, dropMax = 160;

/// What levelling a fire up from [lvl] costs: rocks (10 per level) until level 10, then gold (2 at level 10, one more each level).
(DropKind, int) fireUp(int lvl) => lvl >= 10 ? (DropKind.gold, lvl - 8) : (DropKind.stone, 10 * lvl);
const double reviveSec = 10;
const double goldChance = 0.01;

/// Stamina (STA in server.js).
class Sta {
  static const double max = 200, resume = .3, drain = 16, regen = 22, delay = 1, tiredDelay = 1.6, sprint = 1.7, swing = 8, bush = 5;
}

double campR(int lvl) => lvl <= 5 ? 140.0 + lvl * 40 : 340.0 + (lvl - 5) * 12;
double fuelMax(int lvl) => lvl <= 5 ? 150.0 + (lvl - 1) * 75 : 450.0 + (lvl - 5) * 40;

/// A campfire: the one at home, or one you lit on another island.
class Fire {
  Fire(this.x, this.y, this.isl, {this.fuel = 150});
  final double x, y;
  final int isl;
  double fuel, slow = 0, gas = 0; // slow: burning half as fast, gas: a quarter slower; seconds left
  int lvl = 1;
  double get ring => campR(lvl);
  double get range => fuel > 0 ? campR(lvl) : 0;
}

enum ResKind {
  tree(4, 17), pine(8, 15), cactus(4, 13), rock(3, 24), gold(5, 24), bush(1, 0);

  const ResKind(this.hp, this.radius);
  final double hp, radius; // hits to break; how wide the solid base is (0 = walk through)
  bool get woody => this == tree || this == pine || this == cactus;
  bool get rocky => this == rock || this == gold;
}

class Res {
  Res(this.kind, this.x, this.y, [this.isl = 0])
      : hp = kind.hp,
        was = kind;
  final int isl;
  final ResKind was; // what the game code put here
  ResKind kind;
  final double x, y;
  double hp, regrow = 0;
}

enum DropKind {
  wood('🪵', 'Wood'), stone('🪨', 'Rocks'), food('🍓', 'Berries'), gold('🥇', 'Gold ore'), meat('🥩', 'Meat'), pelt('🐺', 'Wolf pelt'), scrap('🔩', 'Metal scrap'), diamond('💎', 'Diamond'),
  apelt('🦺', 'Alpha pelt'), fish1('🐟', 'Common fish'), fish2('🐠', 'Rare fish'), fish3('🐡', 'Legendary fish'), ammoP('🔸', 'Pistol rounds'), ammoR('🔹', 'Rifle rounds'),
  foot('🐾', "Lucky rabbit's foot"),
  // these go into your 3 slots instead of the bag
  juice('🧃', 'Berry Juice', 'Heals 40 HP right away.'), steak('🍖', 'Steak Dinner', 'Heals 80 HP right away.'), tea('🍵', 'Berry Tea', '+25% movement speed for 60 seconds.'), trap('🪤', 'Trap'),
  fishc('🍤', 'Grilled Fish', 'Heals 50 HP, and a little more for 15 seconds.'), fishr('🥘', 'Fish Stew', 'Heals you to full, and keeps healing you for 30 seconds.'), fishl('🍣', 'Golden Sashimi', 'You take no damage at all for 10 seconds.'),
  boat('⛵', 'Boat'), sloop('🚤', 'Sloop'), galleon('🛳️', 'Galleon'), campfire('🔥', 'Campfire'),
  gas('⛽', 'Gas canister', 'Fills a campfire right up, and it burns 25% slower for 2 minutes.');

  const DropKind(this.emoji, this.title, [this.about = '']);

  /// What it is called inside a message.
  String get said => this == gold ? 'gold ore' : emoji;

  final String emoji, title, about;
  bool get item => index >= juice.index;
}

class Drop {
  Drop(this.id, this.kind, this.x, this.y);
  final int id;
  final DropKind kind;
  final double x, y;
  double ttl = 100;
}

class _Pending {
  _Pending(this.kind, this.x, this.y, this.t);
  final DropKind kind;
  final double x, y;
  double t;
}

class Input {
  double dx = 0, dy = 0, run = 0; // stick direction (length up to 1) and how hard it is pushed into a run
  bool act = false, hit = false, aiming = false, actAiming = false; // aiming: ATTACK or ACT is being dragged, aim is where to
  double aim = 0, actAim = 0;
}

class Player {
  Player(this.id, this.cls, [this.xp = 0])
      : hp = cls.hp,
        maxHp = cls.hp,
        staMost = staMax(levelOf(xp)),
        sta = staMax(levelOf(xp));
  final int id;
  final ClassDef cls;
  String name = ''; // shown over the head
  String uid = ''; // whose account (the host's own player: empty)
  bool remote = false; // on the host: plays on another phone, which says where it walks:
  (double, double)? goal;
  int since = 1; // the day it came into this game
  int warps = 0, knocks = 0; // how often the rules themselves have moved it
  double warpX = 0, warpY = 0, _wx = 0, _wy = 0;
  double revive = 0, _revAt = -9; // down: how long a friend has been helping it up
  bool inf = false; // a test account: the bag is always full
  int best = 0; // the most days survived in one run, shown next to the name
  final Input input = Input();
  double x = 0, y = 0, facing = math.pi / 2, sta, staMost, tea = 0, staWait = 0, actWait = 0, hitWait = 0, hp, kx = 0, ky = 0, kt = 9; // k: being knocked back
  final double maxHp;
  bool tired = false, down = false, _actBefore = false, _actDone = false; // _actDone: this press opened something, so holding it does nothing more (no swing) until you let go
  int xp, kills = 0;
  final Set<String> gear = {}; // axe, pick, spear, sword, rod, pistol, rifle, and armor: ah, al, ab
  int isl = 0; // the island it stands on, -1 at sea
  Boat? boat;
  Pool? fishing;
  DropKind? lastFish;
  double _fishAt = 0, _burnT = 0;
  Gun? gun; // in the hand instead of a melee weapon
  final Map<Gun, int> mag = {for (final g in Gun.values) g: 0};
  double reload = 0, abilityCd = 0;
  double raised = 0, gunDir = 0; // how long the gun has been aimed, and where to
  double? _dragDir; // the direction chosen by dragging AIM
  bool _toFire = false; // the shot of this press is still to come, even once AIM is let go
  bool ability = false; // unlocked, for this game
  final Buffs buffs = Buffs();
  double get armor => (gear.contains('ah') ? .10 : 0) + (gear.contains('al') ? .12 : 0) + (gear.contains('ab') ? .23 : 0);
  final List<DropKind> slots = [];
  final Map<String, int> gems = {}; // diamonds earned this run, by where they came from: days, kills, finds
  // walls round this player, worked out now and then
  Cabin? _encCab; // shut in a cabin
  double _encAt = -9, _pathAt = -9, _px = 0, _py = 0;
  List<Struct>? _enc;
  List<int>? _blk, _dist;
  final Map<DropKind, int> bag = {for (final k in DropKind.values) k: 0};
}

/// Things the screen should show (and later: send to the other phones).
sealed class Ev {}

class SwingEv extends Ev { SwingEv(this.player, this.angle, this.tool); final int player; final double angle; final String tool; }
class HitEv extends Ev { HitEv(this.res); final Res res; }
class BreakEv extends Ev { BreakEv(this.res, this.fromX); final Res res; final double fromX; }
class PickupEv extends Ev { PickupEv(this.drop, this.player); final Drop drop; final int player; }
class MobHitEv extends Ev { MobHitEv(this.mob); final Mob mob; }
class DeadEv extends Ev { DeadEv(this.mob); final Mob mob; }
class HurtEv extends Ev { HurtEv(this.player); final int player; }
class DownEv extends Ev { DownEv(this.player); final int player; }
class ReviveEv extends Ev { ReviveEv(this.player); final int player; }
class GrowlEv extends Ev { GrowlEv(this.x, this.y); final double x, y; }
class ChargerEv extends Ev { ChargerEv(this.mob); final Mob mob; }
class RaidEv extends Ev { RaidEv(this.isl); final int isl; }
class BuildEv extends Ev { BuildEv(this.x, this.y); final double x, y; }
class WallHitEv extends Ev { WallHitEv(this.wall); final Struct wall; }
class StationEv extends Ev { StationEv(this.sound, this.x, this.y); final String sound; final double x, y; }
class OpenEv extends Ev { OpenEv(this.player, this.station); final int player; final Struct? station; } // null: the crafting menu, before there is a bench
class LevelEv extends Ev { LevelEv(this.player, this.level); final int player, level; }
class TrappedEv extends Ev {}
class SlamEv extends Ev {}
class FeedEv extends Ev { FeedEv(this.fire, this.leveled); final Fire fire; final bool leveled; }
class ToastEv extends Ev { ToastEv(this.text, [this.player = 0]); final String text; final int player; } // player 0: everyone
class SplashEv extends Ev { SplashEv(this.x, this.y, [this.big = false]); final double x, y; final bool big; }
class BiteEv extends Ev { BiteEv(this.boat); final Boat boat; }
class LootEv extends Ev { LootEv(this.loot, {this.empty = false}); final Loot loot; final bool empty; }
class FishEv extends Ev { FishEv(this.player, this.pool); final int player; final Pool pool; }
class TradeEv extends Ev { TradeEv(this.player, this.loot); final int player; final Loot loot; }
class BoomEv extends Ev { BoomEv(this.x, this.y, this.r); final double x, y, r; }
class BlockEv extends Ev { BlockEv(this.x, this.y); final double x, y; }
class VendorHomeEv extends Ev { VendorHomeEv(this.player, this.vendor); final int player; final Vendor vendor; }
class DiaEv extends Ev { DiaEv(this.player, this.n); final int player, n; }
class XpEv extends Ev { XpEv(this.player, this.n); final int player, n; }
class FloatEv extends Ev { FloatEv(this.player, this.text, this.color, [this.sound = '']); final int player, color; final String text, sound; } // rises from the player
class GoneEv extends Ev { GoneEv(this.x, this.y); final double x, y; } // a trader's twin has left
class DidEv extends Ev { DidEv(this.player, this.what, [this.n = 1]); final int player, n; final String what; } // counts towards a quest
class DishEv extends Ev { DishEv(this.x, this.y); final double x, y; } // a satellite dish: the map round it
class AbilityEv extends Ev { AbilityEv(this.player); final int player; }

const int mapVersion = 3;

class World {
  World(this.code, {this.map = mapVersion}) : islands = map < 3 ? genIslands(code) : genBigIslands(code) {
    _rnd = math.Random(code.hashCode);
    _genHome();
    for (var i = 1; i < islands.length; i++) {
      res.addAll(islandRes(islands[i], i, code));
    }
    for (final c in cabins) {
      // nothing grows in a cabin or right up against it
      res.removeWhere((r) => r.isl == c.isl && (r.x - c.x).abs() < c.w / 2 + 110 && (r.y - c.y).abs() < c.h / 2 + 110);
    }
    _grid = {};
    for (final r in res) {
      _grid.putIfAbsent(cell(r.x, r.y), () => []).add(r);
    }
    _leaveGas();
  }

  final String code;
  final int map; // which way the islands were made
  final List<Island> islands;
  final List<Res> res = [];
  final List<Drop> drops = [];
  final List<_Pending> _pending = [];
  final List<Player> players = [];
  final List<Mob> mobs = [];
  final List<Shot> shots = [];
  final List<Struct> structs = [];
  final List<Fire> fires = [Fire(0, 0, 0)]; // the first one is home's
  late final List<Loot> _spots = genLoot(islands, code);
  late final List<Lava> lava = genLava(islands, code, _spots);
  late final List<Village> villages = genVillages(islands, code, _spots, lava);
  late final (List<Cabin>, List<Loot>) _cabins = genCabins(islands, code, _spots);
  List<Cabin> get cabins => _cabins.$1;
  late final List<Loot> loot = [..._spots, ..._cabins.$2]; // loot spots, then what is in the cabins
  Vendor? vendor;
  final List<Boat> boats = [];
  final List<Shark> sharks = [];
  final List<Pool> pools = [];
  final List<Bullet> bullets = [];
  final List<Turret> turrets = [];
  final List<Zone> zones = [];
  bool scrapFound = false; // metal recipes show up once anyone has had scrap
  final Map<MobKind, int> kills = {};
  final List<Ev> events = []; // the screen empties this every frame
  late math.Random _rnd;
  late Map<int, List<Res>> _grid;
  double clock = 0;
  int night = 1, _nextId = 1, _resAt = 0, _vendNight = 0, _lastVendor = 0;
  double _windedAt = -9, _preyT = 0, _beastT = 0, _twinT = 0, _poolT = 2, _activeT = 0;
  final Map<int, int> _chargerNight = {}, _raidNight = {}; // by island
  Set<int> _active = {}; // islands with a player close enough to need their animals
  final Set<int> _stocked = {};
  final Map<String, Map<String, dynamic>> away = {}; // those who have played here and left, by account
  bool mirror = false; // a guest's world: the host runs the rules
  final Map<Res, int> _resIds = {};
  bool over = false; // everyone is down: the run has ended
  double time = 0;

  int get phase => clock < daySec ? 0 : clock < daySec + duskSec ? 1 : 2; // day, dusk, night
  double get fuel => fires.first.fuel;
  set fuel(double v) => fires.first.fuel = v;
  double get fireRange => fires.first.range;
  int get fireLvl => fires.first.lvl;
  set fireLvl(int v) => fires.first.lvl = v;

  /// The campfire whose ring this is inside of (burning or not).
  Fire? campAt(double x, double y, [double margin = 0]) {
    for (final f in fires) {
      if (hypot(x - f.x, y - f.y) < f.ring + margin) return f;
    }
    return null;
  }

  /// The burning campfire whose light this is in.
  Fire? litAt(double x, double y, [double margin = 0]) {
    final f = campAt(x, y, margin);
    return f != null && f.fuel > 0 ? f : null;
  }

  Fire? fireNear(double x, double y, [double within = 80]) {
    Fire? best;
    for (final f in fires) {
      final d = hypot(x - f.x, y - f.y);
      if (d >= within) continue;
      within = d;
      best = f;
    }
    return best;
  }

  void _genHome() {
    final rnd = seeded('$code#home'); // seeded, so a saved game only needs the code
    void add(ResKind k, int n, double min) {
      for (var i = 0, tries = 0; i < n && tries < n * 20; tries++) {
        final a = rnd() * 6.283, d = min + math.sqrt(rnd()) * (homeR - 70 - min), x = math.cos(a) * d, y = math.sin(a) * d, snow = inSnow(x, y);
        if (k == ResKind.bush && snow) continue;
        final kind = k == ResKind.tree && snow ? ResKind.pine : k == ResKind.rock && rnd() < goldChance ? ResKind.gold : k;
        res.add(Res(kind, x, y));
        i++;
      }
    }

    add(ResKind.tree, 540, campR(fireMax) + 30);
    add(ResKind.rock, 336, 130);
    add(ResKind.bush, 132, 130);
  }

  static const double cellSize = 200;
  static int cell(double x, double y) => (x / cellSize).floor() * 100003 + (y / cellSize).floor();

  Iterable<Res> resNear(double x, double y, [int reach = 1]) sync* {
    final cx = (x / cellSize).floor(), cy = (y / cellSize).floor();
    for (var i = -reach; i <= reach; i++) {
      for (var j = -reach; j <= reach; j++) {
        yield* _grid[(cx + i) * 100003 + cy + j] ?? const <Res>[];
      }
    }
  }

  /// In some cabins a gas canister stands on the floor, until someone takes it.
  void _leaveGas() {
    final rnd = seeded('$code#gas');
    for (final c in cabins) {
      if (rnd() >= .3) continue;
      for (var t = 0; t < 20; t++) {
        final x = (rnd() - .5) * (c.w - 120), y = (rnd() - .5) * (c.h - 120);
        if (c.decor.any((d) => (d.x - x).abs() < d.w / 2 + 26 && (d.y - y).abs() < d.h / 2 + 26)) continue;
        if (c.divs.any((d) => ((d.vertical ? x : y) - d.pos).abs() < 34)) continue;
        drops.add(Drop(_nextId++, DropKind.gas, c.x + x, c.y + y)..ttl = 1e9);
        break;
      }
    }
  }

  Player addPlayer([ClassDef? cls, int xp = 0]) {
    final p = Player(_nextId++, cls ?? classes.first, xp), a = _rnd.nextDouble() * 6.283;
    p.x = math.cos(a) * 100;
    p.y = math.sin(a) * 100;
    players.add(p);
    return p;
  }

  bool _spend(Player p, double amt) {
    if (p.tired || p.sta <= 0) return false;
    p.sta = math.max(0, p.sta - amt);
    p.staWait = Sta.delay;
    if (p.sta <= 0) {
      p.tired = true;
      p.staWait = Sta.tiredDelay;
    }
    return true;
  }

  void tick(double dt) {
    if (over) return;
    time += dt;
    clock += dt;
    if (clock >= cycleSec) {
      clock -= cycleSec;
      night++;
      _mendDoors();
      for (final p in players) {
        _gainXp(p, 40 + 8 * (night - 1));
        if (!p.down) events.add(DidEv(p.id, 'night'));
      }
    }
    var burn = 1.0;
    for (final p in players) {
      burn = math.min(burn, p.cls.burn);
    }
    burn *= math.min(2, 1 + 0.03 * math.max(0, night - 1));
    for (final f in fires) {
      f.fuel = math.max(0, f.fuel - (phase == 0 ? 0.4 : 1) * burn * (f.slow > 0 ? .5 : 1) * (f.gas > 0 ? .75 : 1) * dt);
      f.gas = math.max(0, f.gas - dt);
      f.slow = math.max(0, f.slow - dt);
    }
    // what grows back: a thirtieth of everything each step, so a whole round takes a second
    final from = res.length * _resAt ~/ 30, to = res.length * (_resAt + 1) ~/ 30;
    _resAt = (_resAt + 1) % 30;
    for (var i = from; i < to; i++) {
      final r = res[i];
      if (r.hp > 0 || (r.regrow -= dt * 30) > 0) continue;
      if (campAt(r.x, r.y) != null) {
        r.regrow = 0; // nothing grows back inside the campfire's ring
        continue;
      }
      if (r.kind.rocky) r.kind = _rnd.nextDouble() < goldChance ? ResKind.gold : ResKind.rock;
      r.hp = r.kind.hp;
    }
    _stepBoats(dt);
    _stepSharks(dt);
    _stepPools(dt);
    _stepBattle(dt);
    for (final p in players) {
      _stepPlayer(p, dt);
      if (p.down && time - p._revAt > .2) p.revive = math.max(0, p.revive - dt);
      if (!p.inf) continue;
      for (final k in const [DropKind.wood, DropKind.stone, DropKind.food, DropKind.scrap, DropKind.meat, DropKind.gold, DropKind.pelt, DropKind.apelt]) {
        p.bag[k] = 999;
      }
      scrapFound = true;
    }
    _stepTwins(dt);
    stepVendor(dt);
    _stepStructs(dt);
    _stepCabins(dt);
    _stepDrops(dt);
    _stepMobs(dt);
    for (final p in players) {
      if (!p.remote || p.boat != null || p.x == p._wx && p.y == p._wy) continue;
      _warp(p); // something other than walking has moved it
    }
    if (players.isEmpty || players.any((p) => !p.down)) return;
    over = true;
    for (final p in players) {
      final pay = runPayout(night - p.since);
      if (pay > 0) _award(p, pay, 'days');
    }
  }

  void _warp(Player p) {
    p
      ..warps += 1
      ..warpX = p.x
      ..warpY = p.y
      .._wx = p.x
      .._wy = p.y
      ..goal = null;
  }

  void _award(Player p, int n, String why) {
    final k = math.max(1, jsRound(n * p.cls.dia));
    p.gems[why] = (p.gems[why] ?? 0) + k;
    events.add(DiaEv(p.id, k));
  }

  void _gainXp(Player p, int n) {
    final before = levelOf(p.xp);
    p.xp += n;
    if (n >= 3) events.add(XpEv(p.id, n));
    final lv = levelOf(p.xp);
    if (lv == before) return;
    final more = staMax(lv) - p.staMost;
    p.staMost += more;
    p.sta += more;
    events.add(LevelEv(p.id, lv));
  }

  /// Gets stamina back, faster by a fire.
  void _rest(Player p, double dt) {
    p.staWait -= dt;
    final lit = litAt(p.x, p.y);
    if (p.staWait <= 0) p.sta = math.min(p.staMost, p.sta + Sta.regen * (lit != null ? 10 * (1 + 0.05 * (lit.lvl - 1)) : 1) * dt);
    if (p.tired && p.sta >= Sta.resume * p.staMost) p.tired = false;
  }

  void _stepPlayer(Player p, double dt) {
    if (p.down) return;
    final inp = p.input;
    p.actWait -= dt;
    p.hitWait -= dt;
    p.abilityCd = math.max(0, p.abilityCd - dt);
    p.buffs.step(dt);
    _stepReload(p, dt);
    if (p.boat != null) {
      // the boat carries you; ACT next to a fish pool fishes, otherwise it gets you out near land
      p.isl = -1;
      _rest(p, dt);
      final edge = inp.act && !p._actBefore;
      p._actBefore = inp.act;
      if (!edge) return;
      final q = p.gear.contains('rod') ? _poolNear(p) : null;
      q != null ? _castAt(p, q) : _exitBoat(p);
      return;
    }
    final bf = p.buffs;
    if (bf.regen > 0) p.hp = math.min(p.maxHp, p.hp + 2 * dt);
    if (bf.regen2 > 0) p.hp = math.min(p.maxHp, p.hp + 5 * dt);
    _walk(p, dt);
    if (p.down) return;
    final edge = inp.act && !p._actBefore;
    p._actBefore = inp.act;
    if (!inp.act) p._actDone = false;
    final hurtOne = downNear(p);
    if (hurtOne != null && inp.act) {
      if (hypot(inp.dx, inp.dy) < .1) _helpUp(p, hurtOne, dt);
    } else if (inp.act) {
      _act(p, edge);
    }
    if (p.gun != null) {
      _stepAim(p, dt);
    } else if (inp.hit && p.hitWait <= 0 && p.fishing == null) {
      _attack(p);
    }
    if (p.cls.heal > 0) {
      for (final q in players) {
        if (!q.down && hypot(q.x - p.x, q.y - p.y) < 90) q.hp = math.min(q.maxHp, q.hp + p.cls.heal * dt);
      }
    }
    if (p.cls.regen > 0) p.hp = math.min(p.maxHp, p.hp + p.cls.regen * dt);
    if (p.hp < p.maxHp) {
      final lit = litAt(p.x, p.y);
      if (lit != null) p.hp = math.min(p.maxHp, p.hp + 2 * (1 + 0.1 * (lit.lvl - 1)) * dt);
    }
  }

  /// A friend who is down within reach.
  Player? downNear(Player p) {
    Player? best;
    var bd = 64.0;
    for (final q in players) {
      final d = hypot(q.x - p.x, q.y - p.y);
      if (q == p || !q.down || d >= bd) continue;
      bd = d;
      best = q;
    }
    return best;
  }

  void _helpUp(Player p, Player q, double dt) {
    q._revAt = time;
    p.facing = math.atan2(q.y - p.y, q.x - p.x);
    if ((q.revive += dt) < reviveSec) return;
    q
      ..revive = 0
      ..down = false
      ..hp = q.maxHp * .5;
    events.add(ReviveEv(q.id));
  }

  /// One step on foot. (In a guest's world only your own player walks; the rest of the rules are the host's.)
  void _walk(Player p, double dt) {
    final inp = p.input, bf = p.buffs, g = p.goal;
    var dx = inp.dx, dy = inp.dy;
    final m = hypot(dx, dy);
    if (m > 1) {
      dx /= m;
      dy /= m;
    }
    if (!mirror) p.tea = math.max(0, p.tea - dt);
    var spd = p.cls.spd * (p.tea > 0 ? 1.25 : 1) * (bf.haste > 0 ? 2 : 1) * (bf.strong ? 1.4 : 1);
    final run = m > 0.1 && !p.tired ? inp.run.clamp(0.0, 1.0) : 0.0;
    if (run > 0 && p.sta > 0) {
      if (!mirror) {
        p.sta = math.max(0, p.sta - Sta.drain * run * dt);
        p.staWait = Sta.delay;
      }
      spd *= (1 + (Sta.sprint - 1) * run) * (p.gear.contains('bt') ? 1 + .25 * run : 1);
      if (p.sta <= 0 && !mirror) {
        p.tired = true;
        p.staWait = Sta.tiredDelay;
      }
    } else if (!mirror) {
      _rest(p, dt);
    }
    if (p.remote) {
      if (g != null) {
        final k = hypot(g.$1 - p.x, g.$2 - p.y) > 260 ? 1.0 : math.min(1.0, dt * 16);
        p.x += (g.$1 - p.x) * k;
        p.y += (g.$2 - p.y) * k;
      }
      p.kt += dt;
    } else if (p.kt < _stun) {
      p.kt += dt;
      final u = 1 - math.min(1, p.kt / _stun), v = _knock / _stun * u * u;
      if (p.remote) {
        p.x += p.kx * v * dt;
        p.y += p.ky * v * dt;
      } else {
        final o = _shove(p.x, p.y, p.kx * v * dt, p.ky * v * dt, 14); // knocked back: no steering until it wears off, and never through a wall
        p.x = o.$1;
        p.y = o.$2;
      }
    } else {
      p.x += dx * spd * dt;
      p.y += dy * spd * dt;
    }
    if (m > 0.1) p.facing = math.atan2(dy, dx);
    if (inp.aiming) {
      p.facing = inp.aim;
    } else if (p._toFire && p._dragDir != null) {
      p.facing = p._dragDir!;
    }
    if (!p.remote) {
      final (outX, outY) = _outOfStructs(p.x, p.y, 14);
      p.x = outX;
      p.y = outY;
    }
    for (final r in p.remote ? const <Res>[] : resNear(p.x, p.y)) {
      // trunks and boulders are obstacles
      if (r.hp <= 0 || r.kind.radius == 0) continue;
      final d = hypot(p.x - r.x, p.y - r.y), min = r.kind.radius + 14;
      if (d < min && d > 0.01) {
        p.x = r.x + (p.x - r.x) / d * min;
        p.y = r.y + (p.y - r.y) / d * min;
      }
    }
    for (final l in mirror ? const <Lava>[] : lava) {
      if (l.isl != p.isl || hypot(p.x - l.x, p.y - l.y) >= l.r - 6) continue;
      hurt(p, 15 * dt, quiet: true);
      if (time - p._burnT > 2) {
        p._burnT = time;
        events.add(HurtEv(p.id));
        events.add(ToastEv('🔥 Lava! Get out!', p.id));
      }
      if (p.down) return;
    }
    // stay on land: only boats go on water
    if (p.isl < 0 || !inIsland(islands[p.isl], p.x, p.y, 30)) {
      p.isl = landAt(p.x, p.y);
      if (p.isl < 0 && p.remote) {
        p.isl = landAt(p.x, p.y, -60); // (its own phone keeps it ashore)
      } else if (p.isl < 0) {
        final (lx, ly) = landPoint(p.x, p.y);
        p.x = lx;
        p.y = ly;
        p.isl = landAt(p.x, p.y, 0);
      }
    }
    p
      .._wx = p.x
      .._wy = p.y;
  }

  /// What ACT would do right now, for the button's label.
  String actLabel(Player p) {
    if (p.boat != null) return p.gear.contains('rod') && _poolNear(p) != null ? 'FISH' : 'GET OUT';
    if (downNear(p) != null) return 'REVIVE';
    final boat = _boatNear(p);
    if (boat != null) return boat.riders.length < boat.def.riders ? 'BOARD' : 'FULL';
    if (_chestNear(p) != null) return 'OPEN';
    if (_poolNear(p) != null) return 'FISH';
    final g = _gateNear(p);
    if (g != null) return g.open ? 'CLOSE' : 'OPEN';
    if (_traderNear(p) != null) return 'TRADE';
    final st = _stationNear(p);
    if (st != null) return switch (st.kind) { StructKind.bench => 'CRAFT', StructKind.chest => 'CHEST', StructKind.pot => 'COOK', _ => 'SMELT' };
    final f = fireNear(p.x, p.y);
    if (f != null) return fuelMax(f.lvl) - f.fuel > 15 * p.cls.feed * .5 ? 'REFUEL' : f.lvl < fireMax ? 'UPGRADE' : 'ACT';
    final r = _nearest(p), camp = campAt(p.x, p.y);
    return r == null ? (camp != null && !benchIn(camp) ? 'BUILD' : _canCast(p) ? 'CAST' : 'ACT') : r.kind.woody ? 'CHOP' : r.kind.rocky ? 'MINE' : 'PICK';
  }

  bool _canCast(Player p) => p.gear.contains('rod') && isWater(p.x + math.cos(p.facing) * 80, p.y + math.sin(p.facing) * 80);

  /// What ACT works on; with [aim], only what is that way (within 60 degrees), the straightest first.
  Res? _nearest(Player p, [double? aim]) {
    Res? best;
    var bd = 55.0;
    for (final r in resNear(p.x, p.y)) {
      if (r.hp <= 0) continue;
      var d = hypot(p.x - r.x, p.y - r.y);
      if (aim != null) {
        final off = angDiff(math.atan2(r.y - p.y, r.x - p.x), aim).abs();
        if (d >= 55 || off > math.pi / 3) continue;
        d *= .4 + off;
      }
      if (d < bd) {
        bd = d;
        best = r;
      }
    }
    return best;
  }

  void _act(Player p, bool edge) {
    if (!edge && p._actDone) return; // (still holding the press that opened it)
    if (edge) {
      final b = _boatNear(p);
      if (b != null) {
        p._actDone = true;
        return _enterBoat(p, b);
      }
      final chest = _chestNear(p);
      if (chest != null) {
        p._actDone = true;
        return _openChest(p, chest);
      }
      final pool = _poolNear(p);
      if (pool != null) {
        p._actDone = true;
        p.actWait = .6;
        if (p.gear.contains('rod')) return _castAt(p, pool);
        events.add(ToastEv('You need a fishing rod. The Fisherman trader sells one.', p.id));
        return;
      }
      final g = _gateNear(p);
      if (g != null) {
        p._actDone = true;
        p.actWait = .3;
        if (g.broken) {
          events.add(ToastEv('This door is smashed. It will be mended by morning.', p.id));
          return;
        }
        g.open = !g.open;
        events.add(StationEv('chest', g.x, g.y));
        return;
      }
    }
    if (edge) {
      final l = _traderNear(p);
      if (l != null) {
        p._actDone = true;
        p.actWait = .4;
        events.add(TradeEv(p.id, l));
        return;
      }
    }
    if (p.actWait > 0) return;
    final aimed = p.input.actAiming ? _nearest(p, p.input.actAim) : null; // dragged towards something: work on that
    final st = aimed != null ? null : _stationNear(p);
    if (st != null) {
      if (!edge) return;
      p._actDone = true;
      p.actWait = .4;
      events.add(OpenEv(p.id, st));
      return;
    }
    final f = aimed != null ? null : fireNear(p.x, p.y);
    if (f != null) {
      final per = 15 * p.cls.feed, max = fuelMax(f.lvl), need = max - f.fuel, wood = p.bag[DropKind.wood]!;
      final (uk, un) = fireUp(f.lvl); // rocks, or gold from level 10
      if (wood > 0 && need > per * 0.5) {
        final n = math.min(math.min(wood, 5), (need / per).ceil()); // only what the gauge needs, at most 5 per press
        f.fuel = math.min(max, f.fuel + n * per);
        p.bag[DropKind.wood] = wood - n;
        p.actWait = 0.3;
        events.add(FeedEv(f, false));
        events.add(DidEv(p.id, 'feed'));
      } else if (f.lvl < fireMax && p.bag[uk]! >= un) {
        p.bag[uk] = p.bag[uk]! - un;
        f.lvl++;
        p.actWait = 0.5;
        events.add(FeedEv(f, true));
        events.add(DidEv(p.id, 'level'));
      }
      return;
    }
    final best = p.input.actAiming ? aimed : _nearest(p), camp = campAt(p.x, p.y);
    if (best == null && camp != null && !benchIn(camp)) {
      if (!edge) return;
      p._actDone = true;
      p.actWait = .4; // no bench yet: ACT in camp opens the menu to place the first one
      events.add(OpenEv(p.id, null));
      return;
    }
    if (best == null && _canCast(p)) {
      if (!_spend(p, Sta.bush)) return _winded(p);
      p.actWait = 1.1;
      events.add(SwingEv(p.id, p.facing, 'rod'));
      events.add(SplashEv(p.x + math.cos(p.facing) * 80, p.y + math.sin(p.facing) * 80));
      if (_rnd.nextBool()) {
        final n = math.max(0, math.min(math.max(1, jsRound(2 * p.cls.food)), bagMax - p.bag[DropKind.food]!));
        p.bag[DropKind.food] = p.bag[DropKind.food]! + n;
        events.add(FloatEv(p.id, '+$n 🍓 fish!', 0xff9be7ff, 'pickup'));
      } else {
        events.add(FloatEv(p.id, 'Nothing bit...', 0xffcfd8dc));
      }
      return;
    }
    if (best == null) {
      p.actWait = 0.55;
      events.add(SwingEv(p.id, p.facing, 'axe'));
      return;
    }
    if (!_spend(p, best.kind == ResKind.bush ? Sta.bush : Sta.swing)) {
      return _winded(p);
    }
    p.actWait = 0.55;
    p.facing = math.atan2(best.y - p.y, best.x - p.x);
    events.add(SwingEv(p.id, p.facing, best.kind.woody ? 'axe' : best.kind.rocky ? 'pick' : ''));
    best.hp -= best.kind.woody && p.gear.contains('axe') ? 1.34 : best.kind.rocky && p.gear.contains('pick') ? 1.5 : 1;
    if (best.hp > 0) {
      events.add(HitEv(best));
      return;
    }
    _break(best, p);
  }

  void _winded(Player p) {
    p.actWait = 0.3;
    if (time - _windedAt <= 1.5) return;
    _windedAt = time;
    events.add(ToastEv('Out of breath!', p.id));
  }

  void _break(Res r, Player p) {
    r.hp = 0;
    r.regrow = 45 + _rnd.nextDouble() * 30;
    events.add(BreakEv(r, p.x));
    switch (r.kind) {
      case ResKind.gold:
        _spill(r, DropKind.gold, 1 + _rnd.nextInt(2));
      case ResKind.bush:
        _spill(r, DropKind.food, math.max(1, jsRound(2 * p.cls.food)));
      case ResKind.rock:
        _spill(r, DropKind.stone, math.max(1, jsRound(3 * p.cls.stone)));
      case ResKind.tree || ResKind.pine || ResKind.cactus:
        _spill(r, DropKind.wood, math.max(1, jsRound((r.kind == ResKind.pine ? 12 : r.kind == ResKind.cactus ? 8 : 5) * p.cls.wood)));
    }
  }

  /// A broken tree or rock leaves pickups on the ground once its falling animation is over.
  void _spill(Res r, DropKind kind, int n) {
    for (var i = 0; i < n; i++) {
      final a = _rnd.nextDouble() * 6.283, d = 24 + _rnd.nextDouble() * 28;
      final (x, y) = _ashore(islands[r.isl], r.x + math.cos(a) * d, r.y + math.sin(a) * d, 40);
      _pending.add(_Pending(kind, x, y, r.kind.woody ? .95 : .5));
    }
  }

  void _stepDrops(double dt) {
    _pending.removeWhere((q) {
      if ((q.t -= dt) > 0) return false;
      if (drops.length < dropMax) drops.add(Drop(_nextId++, q.kind, q.x, q.y));
      return true;
    });
    drops.removeWhere((d) {
      if ((d.ttl -= dt) <= 0) return true;
      for (final p in players) {
        if (p.down || hypot(p.x - d.x, p.y - d.y) >= 30) continue;
        if (d.kind.item) {
          if (p.slots.length >= slotCap(p)) continue;
          p.slots.add(d.kind);
        } else if (d.kind == DropKind.diamond) {
          _award(p, 1, 'finds');
        } else {
          if (p.bag[d.kind]! >= bagMax) continue; // a full stack stays on the floor
          p.bag[d.kind] = p.bag[d.kind]! + 1;
          if (d.kind == DropKind.scrap) scrapFound = true;
        }
        events.add(PickupEv(d, p.id));
        events.add(DidEv(p.id, d.kind.name));
        return true;
      }
      return false;
    });
  }
}

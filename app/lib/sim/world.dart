// The game rules, with no drawing code in here: they run on the phone (later: on the host's phone in co-op) and in tests without a screen.
// Ported from class Room in server.js. So far: the home island, walking and running, gathering, the campfire, day and night, and fighting (creatures.dart).
import 'dart:math' as math;
import 'shapes.dart';
part 'creatures.dart';

const double daySec = 90, duskSec = 30, nightSec = 60, cycleSec = daySec + duskSec + nightSec;
const int bagMax = 99, fireMax = 20, dropMax = 160;
const double goldChance = 0.01;

/// Stamina (STA in server.js).
class Sta {
  static const double max = 200, resume = 60, drain = 16, regen = 22, delay = 1, tiredDelay = 1.6, sprint = 1.7, swing = 8, bush = 5;
}

double campR(int lvl) => lvl <= 5 ? 140.0 + lvl * 40 : 340.0 + (lvl - 5) * 12;
double fuelMax(int lvl) => lvl <= 5 ? 150.0 + (lvl - 1) * 75 : 450.0 + (lvl - 5) * 40;

/// t tree, p snowy pine, r rock, g gold vein, b berry bush.
enum ResKind {
  tree(4, 17), pine(8, 15), rock(3, 24), gold(5, 24), bush(1, 0);

  const ResKind(this.hp, this.radius);
  final double hp, radius; // hits to break; how wide the solid base is (0 = walk through)
  bool get woody => this == tree || this == pine;
  bool get rocky => this == rock || this == gold;
}

class Res {
  Res(this.kind, this.x, this.y) : hp = kind.hp;
  ResKind kind;
  final double x, y;
  double hp, regrow = 0;
}

enum DropKind { wood, stone, food, gold, meat, pelt, foot, diamond }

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

/// The class you play. Stage 1 has the Forester; the others come with combat.
class ClassDef {
  const ClassDef({this.id = 'forester', this.spd = 150, this.wood = 1.25, this.stone = 1, this.food = 1, this.burn = 1, this.feed = 1, this.light = 125, this.hp = 100, this.dmg = 10, this.cd = .45, this.range = 65, this.knock = 22, this.crit = 0, this.slow = 0, this.regen = 0});
  final String id;
  final double spd, wood, stone, food, burn, feed, light, hp, dmg, cd, range, knock, crit, slow, regen;
}

class Input {
  double dx = 0, dy = 0, run = 0; // stick direction (length up to 1) and how hard it is pushed into a run
  bool act = false, hit = false, aiming = false; // aiming: ATTACK is being dragged, aim is where to
  double aim = 0;
}

class Player {
  Player(this.id, this.cls) : hp = cls.hp, maxHp = cls.hp;
  final int id;
  final ClassDef cls;
  final Input input = Input();
  double x = 0, y = 0, facing = math.pi / 2, sta = Sta.max, staWait = 0, actWait = 0, hitWait = 0, hp, kx = 0, ky = 0, kt = 9; // k: being knocked back
  final double maxHp;
  bool tired = false, down = false;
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
class GrowlEv extends Ev { GrowlEv(this.x, this.y); final double x, y; }
class ChargerEv extends Ev { ChargerEv(this.mob); final Mob mob; }
class RaidEv extends Ev {}
class SlamEv extends Ev {}
class FeedEv extends Ev { FeedEv(this.leveled); final bool leveled; }
class ToastEv extends Ev { ToastEv(this.text); final String text; }

class World {
  World(this.code) : islands = genIslands(code) {
    _rnd = math.Random(code.hashCode);
    _genHome();
  }

  final String code;
  final List<Island> islands;
  final List<Res> res = [];
  final List<Drop> drops = [];
  final List<_Pending> _pending = [];
  final List<Player> players = [];
  final List<Mob> mobs = [];
  final List<Shot> shots = [];
  final Map<MobKind, int> kills = {};
  final List<Ev> events = []; // the screen empties this every frame
  late math.Random _rnd;
  late Map<int, List<Res>> _grid;
  double clock = 0, fuel = 150;
  int night = 1, fireLvl = 1, _nextId = 1;
  double _windedAt = -9, _preyT = 0, _beastT = 0;
  int _chargerNight = 0, _raidNight = 0;
  bool _stocked = false;
  bool over = false; // everyone is down: the run has ended
  double time = 0;

  int get phase => clock < daySec ? 0 : clock < daySec + duskSec ? 1 : 2; // day, dusk, night
  double get fireRange => fuel > 0 ? campR(fireLvl) : 0;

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
    _grid = {};
    for (final r in res) {
      _grid.putIfAbsent(cell(r.x, r.y), () => []).add(r);
    }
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

  Player addPlayer([ClassDef cls = const ClassDef()]) {
    final p = Player(_nextId++, cls), a = _rnd.nextDouble() * 6.283;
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
    }
    var burn = 1.0;
    for (final p in players) {
      burn = math.min(burn, p.cls.burn);
    }
    burn *= math.min(2, 1 + 0.03 * math.max(0, night - 1));
    fuel = math.max(0, fuel - (phase == 0 ? 0.4 : 1) * burn * dt);

    final ring = campR(fireLvl);
    for (final r in res) {
      if (r.hp > 0 || (r.regrow -= dt) > 0) continue;
      if (hypot(r.x, r.y) < ring) {
        r.regrow = 0; // nothing grows back inside the campfire's ring
        continue;
      }
      if (r.kind.rocky) r.kind = _rnd.nextDouble() < goldChance ? ResKind.gold : ResKind.rock;
      r.hp = r.kind.hp;
    }
    for (final p in players) {
      _stepPlayer(p, dt);
    }
    _stepDrops(dt);
    _stepMobs(dt);
    if (players.isNotEmpty && players.every((p) => p.down)) over = true;
  }

  void _stepPlayer(Player p, double dt) {
    if (p.down) return;
    final inp = p.input;
    p.actWait -= dt;
    p.hitWait -= dt;
    var dx = inp.dx, dy = inp.dy;
    final m = hypot(dx, dy);
    if (m > 1) {
      dx /= m;
      dy /= m;
    }
    var spd = p.cls.spd;
    final run = m > 0.1 && !p.tired ? inp.run.clamp(0.0, 1.0) : 0.0;
    if (run > 0 && p.sta > 0) {
      p.sta = math.max(0, p.sta - Sta.drain * run * dt);
      p.staWait = Sta.delay;
      spd *= 1 + (Sta.sprint - 1) * run;
      if (p.sta <= 0) {
        p.tired = true;
        p.staWait = Sta.tiredDelay;
      }
    } else {
      p.staWait -= dt;
      final lit = hypot(p.x, p.y) < fireRange;
      if (p.staWait <= 0) p.sta = math.min(Sta.max, p.sta + Sta.regen * (lit ? 10 * (1 + 0.05 * (fireLvl - 1)) : 1) * dt);
      if (p.tired && p.sta >= Sta.resume) p.tired = false;
    }
    if (p.kt < _stun) {
      p.kt += dt;
      final u = 1 - math.min(1, p.kt / _stun), v = _knock / _stun * u * u;
      p.x += p.kx * v * dt;
      p.y += p.ky * v * dt; // knocked back: no steering until it wears off
    } else {
      p.x += dx * spd * dt;
      p.y += dy * spd * dt;
    }
    if (m > 0.1) p.facing = math.atan2(dy, dx);
    if (inp.aiming) p.facing = inp.aim;
    for (final r in resNear(p.x, p.y)) {
      // trunks and boulders are obstacles
      if (r.hp <= 0 || r.kind.radius == 0) continue;
      final d = hypot(p.x - r.x, p.y - r.y), min = r.kind.radius + 14;
      if (d < min && d > 0.01) {
        p.x = r.x + (p.x - r.x) / d * min;
        p.y = r.y + (p.y - r.y) / d * min;
      }
    }
    final d = hypot(p.x, p.y);
    if (d > homeR - 30) {
      p.x *= (homeR - 30) / d;
      p.y *= (homeR - 30) / d;
    }
    if (inp.act && p.actWait <= 0) _act(p);
    if (inp.hit && p.hitWait <= 0) _attack(p);
    if (p.cls.regen > 0) p.hp = math.min(p.maxHp, p.hp + p.cls.regen * dt);
    if (p.hp < p.maxHp && hypot(p.x, p.y) < fireRange) p.hp = math.min(p.maxHp, p.hp + 2 * (1 + 0.1 * (fireLvl - 1)) * dt);
  }

  /// What ACT would do right now, for the button's label.
  String actLabel(Player p) {
    if (hypot(p.x, p.y) < 80) return fuelMax(fireLvl) - fuel > 15 * p.cls.feed * .5 ? 'REFUEL' : fireLvl < fireMax ? 'UPGRADE' : 'ACT';
    final r = _nearest(p);
    return r == null ? 'ACT' : r.kind.woody ? 'CHOP' : r.kind.rocky ? 'MINE' : 'PICK';
  }

  Res? _nearest(Player p) {
    Res? best;
    var bd = 55.0;
    for (final r in resNear(p.x, p.y)) {
      if (r.hp <= 0) continue;
      final d = hypot(p.x - r.x, p.y - r.y);
      if (d < bd) {
        bd = d;
        best = r;
      }
    }
    return best;
  }

  void _act(Player p) {
    if (hypot(p.x, p.y) < 80) {
      final per = 15 * p.cls.feed, max = fuelMax(fireLvl), need = max - fuel, wood = p.bag[DropKind.wood]!, stone = p.bag[DropKind.stone]!;
      if (wood > 0 && need > per * 0.5) {
        final n = math.min(math.min(wood, 5), (need / per).ceil()); // only what the gauge needs, at most 5 per press
        fuel = math.min(max, fuel + n * per);
        p.bag[DropKind.wood] = wood - n;
        p.actWait = 0.3;
        events.add(FeedEv(false));
      } else if (fireLvl < fireMax && stone >= 10 * fireLvl) {
        p.bag[DropKind.stone] = stone - 10 * fireLvl;
        fireLvl++;
        p.actWait = 0.5;
        events.add(FeedEv(true));
      }
      return;
    }
    final best = _nearest(p);
    if (best == null) {
      p.actWait = 0.55;
      events.add(SwingEv(p.id, p.facing, 'axe'));
      return;
    }
    if (!_spend(p, best.kind == ResKind.bush ? Sta.bush : Sta.swing)) {
      p.actWait = 0.3;
      if (time - _windedAt > 1.5) {
        _windedAt = time;
        events.add(ToastEv('Out of breath!'));
      }
      return;
    }
    p.actWait = 0.55;
    p.facing = math.atan2(best.y - p.y, best.x - p.x);
    events.add(SwingEv(p.id, p.facing, best.kind.woody ? 'axe' : best.kind.rocky ? 'pick' : ''));
    best.hp -= 1;
    if (best.hp > 0) {
      events.add(HitEv(best));
      return;
    }
    best.regrow = 45 + _rnd.nextDouble() * 30;
    events.add(BreakEv(best, p.x));
    switch (best.kind) {
      case ResKind.gold:
        _spill(best, DropKind.gold, 1 + _rnd.nextInt(2));
      case ResKind.bush:
        _spill(best, DropKind.food, math.max(1, jsRound(2 * p.cls.food)));
      case ResKind.rock:
        _spill(best, DropKind.stone, math.max(1, jsRound(3 * p.cls.stone)));
      case ResKind.tree || ResKind.pine:
        _spill(best, DropKind.wood, math.max(1, jsRound((best.kind == ResKind.pine ? 12 : 5) * p.cls.wood)));
    }
  }

  /// A broken tree or rock leaves pickups on the ground once its falling animation is over.
  void _spill(Res r, DropKind kind, int n) {
    for (var i = 0; i < n; i++) {
      final a = _rnd.nextDouble() * 6.283, d = 24 + _rnd.nextDouble() * 28;
      var x = r.x + math.cos(a) * d, y = r.y + math.sin(a) * d;
      final q = hypot(x, y);
      if (q > homeR - 40) {
        x *= (homeR - 40) / q;
        y *= (homeR - 40) / q;
      }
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
        if (p.down || hypot(p.x - d.x, p.y - d.y) >= 30 || p.bag[d.kind]! >= (d.kind == DropKind.foot ? 1 : bagMax)) continue; // a full stack stays on the floor
        p.bag[d.kind] = p.bag[d.kind]! + 1;
        events.add(PickupEv(d, p.id));
        return true;
      }
      return false;
    });
  }
}

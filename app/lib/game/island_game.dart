// Draws the world and turns fingers into input. The rules are in sim/world.dart; this file only looks at them.
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flame/game.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import '../sim/shapes.dart';
import '../sim/world.dart';
import '../coop.dart';
import '../guide.dart';
import '../profile.dart';
import '../quests.dart';
import 'art.dart';
import 'map_view.dart';
import 'sound.dart';
part 'cabin_view.dart';
part 'feel.dart';
part 'land_view.dart';
part 'mobs_view.dart';
part 'sea_view.dart';
part 'structs_view.dart';

double _clamp(double v, double a, double b) => v < a ? a : v > b ? b : v;

/// What the buttons and bars on top of the game show. Rebuilt a few times a second.
class Hud {
  String act = 'ACT', toast = '';
  int fuel = 0, fuelMax = 1, lvl = 1, day = 1, phase = 0, secsLeft = 0, fps = 0, slowest = 0;
  double stamina = 1, hp = 1, maxHp = 1;
  int nights = 0;
  Map<MobKind, int>? over; // what was defeated, once the run has ended
  bool tired = false;
  Map<DropKind, int> bag = const {};
  List<DropKind> slots = const [];
  int slotCap = slotMax;
  int level = 1, tea = 0;
  String ability = '', gun = ''; // emoji, empty without one
  double abilityCd = 0;
  bool reloading = false, aboard = false, locked = false;
  int best = 0;
  Recipe? placing;
  String? problem; // why it cannot go here
  Map<String, int> gems = const {};
  String cls = '', xp = '', buffs = '', banner = '';
  String room = ''; // playing together: the code, and how many there are
  bool noAmmo = false, armed = false; // armed: a gun in hand
  double loaded = 0; // how far the gun is reloaded
  int boatSlot = -1; // the boat about to be put in the water
}

/// What is open on top of the game: a station's menu, or the crafting menu (station null).
class Panel {
  Panel(this.station, [this.trader]);
  final Struct? station;
  final Loot? trader;
  bool get crafting => trader == null && (station == null || station!.kind == StructKind.bench);
}

class _Part {
  _Part(this.img, this.x, this.y, this.vx, this.vy, this.max, this.s0, this.s1, this.col, this.a0, this.g) : life = max;
  final ui.Image img;
  double x, y, vx, vy, life;
  final double max, s0, s1, a0, g;
  final Color col;
}

class _ResView {
  double shake = 0, bar = 0, pop = 1;
  bool alive = true;
}

class _Faller {
  _Faller(this.res, this.kind, this.dir);
  final Res res;
  final ResKind kind;
  final double dir;
  double t = 0;
  bool landed = false;
}

class _DropView {
  _DropView(this.ph, this.from);
  double t = 0;
  final double ph;
  final (double, double)? from; // the pot or smelter it jumps out of
}

class _Flyer {
  _Flyer(this.d, this.pid);
  final Drop d;
  final int pid;
  double t = 0;
}

class _Text {
  _Text(this.p, this.x, this.y);
  final TextPainter p;
  double x, y, life = 1.1;
}

class _Who {
  bool struck = false;
  double px = 0, py = 0, x = 0, y = 0, speed = 0, walk = 0, dust = 0, fall = 0, swingT = -1, swingA = 0, reload = 0, work = 0; // work: how long the axe or pickaxe stays in the hand, in place of a gun
  String view = 'front', tool = '';
  Offset seat = Offset.zero; // aboard: how far from there they are drawn
  double flip = 1;
}

class _Item {
  _Item(this.y, this.draw);
  final double y;
  final void Function(Canvas) draw;
}

class IslandGame extends Game {
  IslandGame({String? code, this.artReady, this.sound, Art? art, ClassDef? cls, this.profile})
      : world = World(code ?? _newCode()),
        art = art ?? Art() {
    me = world.addPlayer(cls, profile?.xp[(cls ?? classes.first).id] ?? 0);
    _introduce();
  }

  /// Goes on with a saved game. Throws if the save cannot be read.
  IslandGame.load(Map<String, dynamic> m, {this.sound, Art? art, this.profile, this.artReady})
      : world = World((m['world'] as Map)['code'] as String, map: (m['world'] as Map)['map'] as int? ?? 2),
        art = art ?? Art() {
    world.restore(m['world'] as Map<String, dynamic>);
    me = world.players.first;
    _introduce();
    me.xp = math.max(me.xp, profile?.xp[me.cls.id] ?? 0);
    me.staMost = staMax(levelOf(me.xp));
    _banked = me.gems.values.fold(0, (a, b) => a + b);
    for (final s in m['seen'] as List) {
      explored.cells.add(((s as List)[0] as int, s[1] as int));
    }
    for (final s in m['areas'] as List? ?? const []) {
      explored.areas.add((((s as List)[0] as num).toDouble(), (s[1] as num).toDouble(), (s[2] as num).toDouble()));
    }
  }

  /// Plays along in someone else's game.
  IslandGame.guest(CoopGuest c, {this.sound, Art? art, this.profile, this.artReady})
      : world = c.world,
        art = art ?? Art() {
    guest = c;
    me = c.me;
    _introduce();
    _banked = me.gems.values.fold(0, (a, b) => a + b);
  }

  // ---- playing together ----
  CoopGuest? guest; // someone else's phone runs the rules
  CoopHost? host;
  final ValueNotifier<String> ended = ValueNotifier(''); // why someone else's game is over for you
  bool get shared => guest != null || (host?.shared ?? false); // the game cannot be stopped then
  final Set<int> _meeting = {};

  /// Lets friends join this game.
  void openRoom([Connect? connect]) {
    final p = profile;
    if (guest != null || p == null || !p.signedIn || !(host?.closed ?? true)) return;
    notice('Opening a room...', 8);
    host = CoopHost(world, me, p.token, connect: connect, say: (s) => notice(s, 6), onChange: () {
      if (shared && paused) resumeEngine();
    })
      ..start();
  }

  void closeRoom() {
    host?.close();
    host = null;
  }

  /// The end of playing together, when you leave.
  void part() {
    closeRoom();
    guest?.leave();
  }

  /// Something you want to do. In someone else's game the host does it.
  void order(String what, List<dynamic> args, [void Function(Result)? then]) {
    if (guest case final c?) return c.order(what, args, then);
    final r = world.order(me, what, args);
    then?.call(r);
  }

  void _introduce() {
    final p = profile;
    if (p == null) return;
    me.name = p.shownName;
    me.best = p.best;
    me.inf = p.inf;
    userZoom = p.zoom;
  }

  static String _newCode() {
    const l = 'ABCDEFGHJKLMNPQRSTUVWXYZ';
    final r = math.Random();
    return List.generate(4, (_) => l[r.nextInt(l.length)]).join();
  }

  final World world;
  final VoidCallback? artReady;
  final Art art;
  final Sound? sound; // none in tests
  final Explored explored = Explored();
  final Profile? profile; // none in tests
  late final Player me;
  final ValueNotifier<Panel?> panel = ValueNotifier(null);
  final ValueNotifier<Pool?> fishing = ValueNotifier(null); // reeling in a fish
  final ValueNotifier<Hud> hud = ValueNotifier(Hud());
  final ValueNotifier<Hint?> hint = ValueNotifier(null); // the page of the guide being read
  final Guide guide = Guide();
  final math.Random _r = math.Random();
  bool ready = false;

  // ---- input ----
  Offset? stickAt, stickTo;
  bool act = false, hit = false;
  double _actT = -1, _hitT = -1; // even the quickest tap counts for a moment
  // ---- putting things up ----
  Recipe? placing;
  int rot = 0;
  int _banked = 0;

  int boatSlot = -1;
  final Map<String, int> _lastRot = {}; // of each kind of wall or gate

  void craft(Recipe r) {
    if (r.build == null) {
      order('craft', [r.id, 0], (q) => done(q, 'levelup'));
      return;
    }
    boatSlot = -1;
    rot = _lastRot[r.id] ?? 0;
    panel.value = null;
    placing = r;
    _say(r.turns ? 'Face a free spot, rotate it if you like, then press PLACE' : 'Face a free spot, then press PLACE', 4);
  }

  void rotate() {
    rot = (rot + 1) % 8;
    if (placing case final r?) _lastRot[r.id] = rot;
    sound?.play('pickup');
  }

  void stopPlacing() {
    placing = null;
    boatSlot = -1;
  }

  /// Something in a slot was tapped. A boat is shown on the water first.
  void tapSlot(int i) {
    if (me.down || i >= me.slots.length) return;
    if (_boatLen.containsKey(me.slots[i])) {
      placing = null;
      boatSlot = boatSlot == i ? -1 : i;
      return;
    }
    final k = me.slots[i];
    order('use', [i, k.index], (r) {
      if (r.ok) boatSlot = -1;
      done(r, k == DropKind.campfire ? 'levelup' : k == DropKind.trap || k == DropKind.gas ? '' : 'cook');
    });
  }

  bool get _placingBoat => boatSlot >= 0 && boatSlot < me.slots.length && _boatLen.containsKey(me.slots[boatSlot]);

  /// Says what happened, with a sound if it worked.
  void done(Result r, String name) {
    if (r.ok && name.isNotEmpty) sound?.play(name);
    say(r);
  }

  void place() {
    if (_placingBoat) {
      order('use', [boatSlot, me.slots[boatSlot].index], (b) {
        if (b.ok) boatSlot = -1;
        done(b, 'levelup');
      });
      return;
    }
    final r = placing;
    if (r == null) return;
    order('craft', [r.id, rot], (res) {
      say(res);
      if (res.ok && placing == r && (r.build!.station || !world.canPay(me, r.cost))) placing = null; // walls keep going while you can pay
    });
  }

  void say(Result r) {
    if (r.msg.isNotEmpty) _say(r.msg, 2.5);
  }

  void reeled(bool caught) {
    fishing.value = null;
    order('fish', [caught], (r) {
      if (r.ok) {
        final k = me.lastFish;
        if (k != null) _float(me.x, me.y - 24, '${k.emoji} ${k.title}!', const Color(0xffffe082));
      }
      done(r, 'levelup');
    });
  }

  void useAbility() {
    if (me.down) return;
    order('ability', const [], (r) => r.ok ? _float(me.x, me.y - 26, '${me.cls.ability.name}!', const Color(0xffd1b3ff)) : say(r));
  }

  /// Puts diamonds and experience earned so far into the profile, so that nothing is lost if the app is closed.
  void bank() {
    final p = profile;
    if (p == null) return;
    final n = me.gems.values.fold(0, (a, b) => a + b);
    p.add(me.cls.id, n - _banked, math.max(me.xp, p.xp[me.cls.id] ?? 0), world.night - me.since);
    _banked = n;
  }

  /// Keeps the whole game on this phone, so that it can go on later.
  void save() {
    bank();
    if (world.over || !ready || guest != null) return; // (only the host keeps a game)
    profile?.saveGame({'day': world.night, 'cls': me.cls.id, 'world': world.save(), 'seen': [for (final (x, y) in explored.cells) [x, y]], 'areas': [for (final (x, y, r) in explored.areas) [x, y, r]]});
  }

  void pressAct(bool on) {
    if (on && (placing != null || _placingBoat)) {
      place();
      return;
    }
    act = on;
    if (on) _actT = t + .08;
    if (!on) actAim = null;
  }

  void pressHit(bool on) {
    if (on && (placing != null || _placingBoat)) {
      place();
      return;
    }
    hit = on;
    if (on) _hitT = t + .08;
    if (!on) aim = null;
  }

  double? aim, actAim; // where ATTACK and ACT are being dragged
  double userZoom = .85;
  void setZoom(double v) {
    userZoom = _clamp(v, .53, 1.8);
    profile?.keepZoom(userZoom);
  }

  void _readInput() {
    final i = me.input;
    i.dx = i.dy = i.run = 0;
    i.act = act || t < _actT;
    i.hit = hit || t < _hitT;
    i.aiming = hit && aim != null || act && actAim != null;
    i.aim = (hit ? aim : null) ?? actAim ?? 0;
    i.actAiming = act && actAim != null;
    i.actAim = actAim ?? 0;
    final a = stickAt, b = stickTo;
    if (a == null || b == null) return;
    final d = (b - a).distance;
    if (d < 3) return; // full walking speed after 24 points of drag; pushed past the ring you run, faster the further
    final k = math.min(1, d / 24) / d;
    i.dx = (b.dx - a.dx) * k;
    i.dy = (b.dy - a.dy) * k;
    i.run = _clamp((d / 55 - 1.15) / .75, 0, 1);
  }

  void releaseAll() {
    stickAt = stickTo = null;
    act = hit = false;
    aim = actAim = null;
  }

  // ---- state of the picture ----
  double t = 0, camX = 0, camY = 0, zoom = 1, _acc = 0, _shake = 0, _hudT = 0, _fireTick = 0, _smokeTick = 0, _toastT = 0, _flash = 0, _boltT = 3;
  String _toast = '', _notice = '';
  double _noticeT = 0, _fullT = 0, _gotT = 0, _night = -1;
  final Map<DropKind, int> _got = {}; // picked up in the last moment
  final Map<Fire, double> _fuels = {};
  final List<_Slash> _slashes = [];
  final Map<Struct, _StructView> _sv = {};
  bool _structsSeen = false;
  final Map<Res, Color?> _tinted = {};
  final Map<Loot, double> _openedAt = {};
  final List<(double, double, double, bool)> _ripples = [];
  final Paint _vig = Paint()..shader = ui.Gradient.radial(Offset.zero, 1, const [Color(0x00000000), Color(0x59000000)], const [.55, 1]);
  final Map<Mob, _MobView> _mv = {};
  double _hurt = 0, _downT = 0, _seeT = 0, _popT = 0, _saveT = 30, _stepT = 0;
  int _phase = -1;
  final Set<Fire> _lit = {};
  final Map<Fire, double> _rings = {};
  final Map<Object, _Float> _floats = {};
  final List<_Blast> _blasts = [];
  final Map<String, TextPainter> _labels = {};
  final Map<int, _Land> _lands = {};
  final Map<Cabin, _CabinView> _cabinViews = {};
  final Map<Res, double> _rustled = {};
  final List<(int, double)> _near = [];
  int _frames = 0;
  double _fpsT = 0, _worst = 0;
  Size _size = Size.zero;
  final List<_Part> _under = [], _over = [], _smoke = [];
  final Map<Res, _ResView> _rv = {};
  final List<_Faller> _fallers = [];
  final Map<Drop, _DropView> _dv = {};
  final List<_Flyer> _flyers = [];
  final List<_Text> _texts = [];
  final Map<int, _Who> _who = {};
  late final Paint _grassP, _sandP, _snowP, _basaltP, _desertP;
  late final ui.FragmentShader _water, _light;
  final List<double> _fly = [];

  /// Gets ready to draw a player.
  Future<void> meet(Player p) async {
    await art.loadClass(p.cls.id);
    _who[p.id] = _Who()..x = p.x..y = p.y..px = p.x..py = p.y;
  }

  @override
  Future<void> onLoad() async {
    await art.load();
    await meet(me);
    _water = art.water.fragmentShader();
    _light = art.light.fragmentShader();
    _loadGround();
    camX = me.x;
    camY = me.y;
    for (var i = 0; i < 60 * 3; i++) {
      _fly.add(_r.nextDouble());
    }
    ready = true;
    artReady?.call();
  }

  // ---- effects ----
  double _rnd(double a, double b) => a + _r.nextDouble() * (b - a);
  void _emit(List<_Part> l, double x, double y, double vx, double vy, double life, double s0, double s1, int col, double a, [double g = 0]) {
    if (l.length < 260) l.add(_Part(art.glow, x, y, vx, vy, life, s0, s1, Color(0xff000000 | col), a, g));
  }

  void _burst(List<_Part> l, double x, double y, int n, int col, double speed, double size) {
    for (var i = 0; i < n; i++) {
      final a = _rnd(0, tau), v = _rnd(.3, 1) * speed;
      _emit(l, x, y, math.cos(a) * v, math.sin(a) * v, _rnd(.3, .6), size, 0, col, 1);
    }
  }

  void _events() {
    host?.tell(world.events);
    for (final e in world.events) {
      switch (e) {
        case BlockEv(:final x, :final y):
          sound?.play('clang', x - me.x, y - me.y);
          _burst(_over, x, y - 10, 6, 0xffe9a0, 130, .09);
        case VendorHomeEv(:final player, :final vendor):
          if (player == me.id) {
            explored.visit(vendor.home.tx, vendor.home.ty, 2);
            sound?.play('levelup');
            notice('🧳 You followed the ${vendor.name} home - he is now marked on your map!', 5);
          }
        case SwingEv(:final player, :final angle, :final tool):
          final w = _who[player];
          if (w != null) {
            w.swingT = 0;
            w.struck = tool.isEmpty || tool == 'rod' || Gun.values.any((g) => g.name == tool); // (no streak)
            w.swingA = angle;
            w.tool = tool;
            w.work = Gun.values.any((g) => g.name == tool) ? 0 : .75;
          }
          final gun = Gun.values.where((g) => g.name == tool).firstOrNull;
          if (gun == null) {
            sound?.play('whoosh');
          } else if (w != null) {
            sound?.play(gun == Gun.rifle ? 'rifle' : 'shot', w.x - me.x, w.y - me.y);
            _burst(_over, w.x + math.cos(angle) * 34, w.y - 8 + math.sin(angle) * 34, 5, 0xffd27a, 90, .16);
            if (player == me.id) _shake = math.max(_shake, gun == Gun.rifle ? .12 : .04);
          }
        case HitEv(:final res):
          final v = _view(res);
          v.shake = .32;
          v.bar = 1.6;
          sound?.play(res.kind.woody ? 'chop' : res.kind.rocky ? 'mine' : 'pick', res.x - me.x, res.y - me.y);
          if (res.kind.woody) {
            _burst(_under, res.x, res.y - 30, 6, res.kind == ResKind.pine ? 0xf4f8ff : 0x6fcf6a, 90, .11);
            _burst(_under, res.x, res.y - 6, 5, 0xb98349, 80, .09);
            for (var i = 0; i < 4; i++) {
              _emit(_under, res.x + _rnd(-14, 14), res.y - _rnd(40, 70), _rnd(-30, 30), _rnd(20, 60), _rnd(.8, 1.3), .09, .05, 0x4caf50, .9, 40); // leaves
            }
          } else {
            _burst(_under, res.x, res.y - 8, 8, res.kind == ResKind.gold ? 0xf2c443 : 0xc5cbd3, 130, .1);
            _burst(_over, res.x, res.y - 10, 4, 0xfff59d, 90, .08);
          }
        case BreakEv(:final res, :final fromX):
          if (res.kind == ResKind.bush) {
            _burst(_under, res.x, res.y - 10, 8, 0x5fae3c, 110, .12);
            sound?.play('pick', res.x - me.x, res.y - me.y);
          } else {
            _fallers.add(_Faller(res, res.kind, res.x >= fromX ? 1 : -1));
          }
          if (res.kind.rocky) {
            _shake = math.max(_shake, .08);
            _burst(_under, res.x, res.y - 8, 14, 0xaab0b8, 170, .16);
            _burst(_under, res.x, res.y - 10, 8, 0x8d939b, 120, .2);
            for (var i = 0; i < 7; i++) {
              _emit(_under, res.x, res.y - 10, _rnd(-110, 110), _rnd(-150, -40), _rnd(.5, .8), .14, .09, 0x9aa1aa, 1, 420); // chips
            }
            sound?.play('rockbreak', res.x - me.x, res.y - me.y);
          } else if (res.kind.woody) {
            sound?.play('chop', res.x - me.x, res.y - me.y);
          }
        case PickupEv(:final drop, :final player):
          _flyers.add(_Flyer(drop, player));
          if (player == me.id) {
            if (drop.kind.item || drop.kind == DropKind.foot) {
              _float(me.x, me.y - 40, drop.kind.title, const Color(0xffffffff));
            } else if (drop.kind != DropKind.diamond) {
              _got[drop.kind] = (_got[drop.kind] ?? 0) + 1;
              _gotT = .12;
            }
            sound?.play('pickup');
          }
        case MobHitEv(:final mob):
          _mv[mob]?.flash = .12;
          _burst(mob.kind.night ? _over : _under, mob.x, mob.y - 8, 6, mob.kind.night ? 0xc6ff2a : 0xffffff, 120, .1);
          sound?.play('hit', mob.x - me.x, mob.y - me.y);
        case DeadEv(:final mob):
          if (mob.kind.night || mob.kind.raider) {
            sound?.play('alienDie', mob.x - me.x, mob.y - me.y);
            _burst(_over, mob.x, mob.y - 8, 14, 0xb45fe0, 160, .2);
            _burst(_over, mob.x, mob.y - 8, 8, 0xc6ff2a, 90, .12);
          } else {
            sound?.play('hit', mob.x - me.x, mob.y - me.y);
            _burst(_under, mob.x, mob.y - 8, 11, mob.kind.prey ? 0xf5f5f5 : 0x9aa3ad, 130, .13);
            _burst(_under, mob.x, mob.y - 8, 7, 0xc62828, 100, .1);
          }
        case HurtEv(:final player):
          if (player == me.id) {
            _hurt = .3;
            _shake = math.max(_shake, .3);
            sound?.play('hurt');
          }
        case DownEv(:final player):
          if (player == me.id) {
            sound?.play('down');
            panel.value = null;
            placing = null;
            fishing.value = null;
            boatSlot = -1;
            releaseAll();
          } else if (!world.over) {
            notice('💀 ${_nameOf(player)} is down! Hold ACT next to them to help them up.', 5);
          }
          if (_who[player] case final w?) _burst(_under, w.x, w.y + 6, 8, 0xd9c79a, 70, .12);
        case ReviveEv(:final player):
          if (player == me.id || world.players.length > 1) sound?.play('levelup');
          if (_who[player] case final w?) _burst(_over, w.x, w.y - 12, 16, 0x9fe8b0, 120, .14);
          notice(player == me.id ? '💚 You are back on your feet!' : '💚 ${_nameOf(player)} is back up!');
        case GrowlEv(:final x, :final y):
          sound?.play('growl', x - me.x, y - me.y);
        case ChargerEv(:final mob):
          if (mob.isl != me.isl) break;
          sound?.play('roar');
          _shake = math.max(_shake, .4);
          notice('⚠ A CHARGER is hunting! It cannot be killed - stay inside the fire ring until dawn!', 7);
        case RaidEv(:final isl):
          if (isl != me.isl) break;
          sound?.play('horn');
          notice('Villagers are raiding the camp!', 5);
        case SlamEv():
          sound?.play('slam');
          _shake = math.max(_shake, .6);
        case BuildEv(:final x, :final y):
          sound?.play('build', x - me.x, y - me.y);
          _burst(_under, x, y, 14, 0xd9c79a, 110, .2);
        case WallHitEv(:final wall):
          sound?.play('hit', wall.x - me.x, wall.y - me.y);
          _burst(_under, wall.x, wall.y - 8, wall.dead || wall.broken ? 16 : 5, wall.mat == 'r' ? 0xaab0b8 : wall.mat == 'm' ? 0xb8d0de : 0xb98349, wall.dead ? 160 : 100, .13);
          if (wall.dead || wall.broken) sound?.play('rockbreak', wall.x - me.x, wall.y - me.y);
        case StationEv(sound: final name, :final x, :final y):
          sound?.play(name, x - me.x, y - me.y);
          if (name == 'smeltDone') _burst(_over, x, y - 14, 10, 0xffd08a, 120, .12);
        case OpenEv(:final player, :final station):
          if (player == me.id) {
            releaseAll();
            sound?.play('chest');
            panel.value = Panel(station);
          }
        case LevelEv(:final player, :final level):
          if (player == me.id) {
            sound?.play('levelup');
            sound?.play('coin');
            _float(me.x, me.y - 56, '⭐ Level $level!', const Color(0xffffd54f));
          }
        case TrappedEv():
          sound?.play('slam');
          notice('The big monster is trapped for 20 seconds!', 4);
        case FeedEv(:final fire, :final leveled):
          sound?.play(leveled ? 'levelup' : 'feed', fire.x - me.x, fire.y - me.y);
        case ToastEv(:final text, :final player):
          if (player == 0 || player == me.id) _say(text, text.length > 30 ? 4 : 2.5);
        case SplashEv(:final x, :final y, :final big):
          _splash(x, y, big);
        case BiteEv(:final boat):
          _splash(boat.x, boat.y, true);
          _burst(_under, boat.x, boat.y, 10, 0xc62828, 130, .16);
          if (me.boat == boat) {
            sound?.play('slam');
            _shake = math.max(_shake, .5);
            _say('🦈 The shark bit the boat!', 2.5);
          }
        case LootEv(:final loot, :final empty):
          sound?.play('chest', loot.cx - me.x, loot.cy - me.y);
          _openedAt[loot] = t;
          if (empty) break;
          sound?.play('coin', loot.cx - me.x, loot.cy - me.y);
          sound?.play('levelup', loot.cx - me.x, loot.cy - me.y);
          _burst(_over, loot.cx, loot.cy - 16, 18, 0xffd54f, 150, .14);
        case FishEv(:final player, :final pool):
          if (player == me.id) {
            releaseAll();
            fishing.value = pool;
          }
        case TradeEv(:final player, :final loot):
          if (player == me.id) {
            if (loot.trader == 5 && me.ability) {
              _float(me.x, me.y - 20, 'He has nothing more to offer you.', const Color(0xffd1b3ff));
              break;
            }
            releaseAll();
            sound?.play('chest');
            panel.value = Panel(null, loot);
          }
        case BoomEv(:final x, :final y, :final r):
          sound?.play('boom', x - me.x, y - me.y);
          if (hypot(x - me.x, y - me.y) < 900) _shake = math.max(_shake, .4);
          _blasts.add(_Blast(x, y, r, const Color(0xffff8a30)));
          for (var i = math.min(40, 8 + (r / 12).round()); i > 0; i--) {
            final a = _rnd(0, tau), d = math.sqrt(_r.nextDouble()) * r;
            _burst(_over, x + math.cos(a) * d, y + math.sin(a) * d, 3, 0xffa24a, 110, .16);
          }
        case DiaEv(:final player, :final n):
          if (player == me.id) {
            _float(me.x, me.y - 24, '+$n 💎', const Color(0xff7fe9ff));
            sound?.play('coin');
          }
        case XpEv(:final player, :final n):
          if (player == me.id) _float(me.x + 18, me.y - 40, '+$n xp', const Color(0xffb39ddb));
        case FloatEv(:final player, :final text, :final color, sound: final name):
          if (player == me.id) {
            _float(me.x, me.y - 24, text, Color(color));
            if (name.isNotEmpty) sound?.play(name);
          }
        case GoneEv(:final x, :final y):
          _burst(_under, x, y, 10, 0xffe082, 90, .2);
        case DishEv(:final x, :final y):
          explored.areas.add((x, y, dishR));
          sound?.play('levelup');
          notice('📡 The satellite dish has filled in a huge part of your map!', 5);
        case DidEv(:final player, :final what, :final n):
          if (player != me.id) break;
          for (final q in profile?.did(what, n) ?? const <Quest>[]) {
            notice('📜 Quest done: ${q.text}!  +${q.gems} 💎', 5);
            sound?.play('levelup');
            sound?.play('coin');
          }
        case AbilityEv(:final player):
          final w = _who[player];
          if (w != null) {
            sound?.play('levelup', w.x - me.x, w.y - me.y);
            _blasts.add(_Blast(w.x, w.y, 110, const Color(0xff9fd8ff)));
            _burst(_over, w.x, w.y - 12, 16, 0x9fd8ff, 140, .14);
          }
      }
    }
    world.events.clear();
  }

  String _nameOf(int id) => world.players.where((p) => p.id == id).firstOrNull?.name ?? 'A friend';

  /// A headline.
  void notice(String s, [double sec = 3]) {
    _notice = s;
    _noticeT = sec;
  }

  void _say(String s, double sec) {
    _toast = s;
    _toastT = sec;
  }

  void _float(double x, double y, String s, Color c) {
    if (_texts.length > 12) _texts.removeAt(0).p.dispose();
    _texts.add(_Text(
        TextPainter(textDirection: TextDirection.ltr, text: TextSpan(text: s, style: TextStyle(color: c, fontSize: 16, fontWeight: FontWeight.w800, shadows: const [Shadow(blurRadius: 3), Shadow(blurRadius: 3)])))..layout(),
        x, y));
  }

  _ResView _view(Res r) => _rv.putIfAbsent(r, () => _ResView()..alive = r.hp > 0);

  // ---- every frame ----
  @override
  void update(double dt) {
    if (!ready) return;
    if (dt > _worst) _worst = dt;
    _frames++;
    dt = math.min(dt, .1);
    t += dt;
    _readInput();
    for (final p in world.players) {
      if (_who.containsKey(p.id) || !_meeting.add(p.id)) continue; // someone new
      meet(p).whenComplete(() => _meeting.remove(p.id));
    }
    if (_who.length > world.players.length) _who.removeWhere((id, _) => !world.players.any((p) => p.id == id));
    if (guest case final c?) {
      c.step(dt);
      if (c.ended.isNotEmpty && !world.over) ended.value = c.ended;
    }
    _acc += dt;
    while (_acc >= 1 / 30) {
      _acc -= 1 / 30;
      for (final p in world.players) {
        final w = _who[p.id];
        if (w == null) continue;
        w.px = p.x;
        w.py = p.y;
      }
      for (final v in _mv.values) {
        v.px = v.m.x;
        v.py = v.m.y;
      }
      _beforeTick();
      guest == null ? world.tick(1 / 30) : guest!.tick(1 / 30);
    }
    _events();
    host?.step(dt);
    final u = _acc * 30;
    _stepMobViews(dt, u);
    _stepFloats(dt, u);
    for (final p in world.players) {
      final w = _who[p.id];
      if (w == null) continue;
      final ox = w.x, oy = w.y;
      w.x = w.px + (p.x - w.px) * u; // between two steps of the rules, so 60 and 120 Hz screens stay smooth
      w.y = w.py + (p.y - w.py) * u;
      if (dt > 0) w.speed += (hypot(w.x - ox, w.y - oy) / dt - w.speed) * math.min(1, dt * 10);
      final moving = w.speed > 8 && p.boat == null;
      if (moving) {
        w.walk += dt * _clamp(w.speed / 150, .7, 1.7);
        _rustle(w.x, w.y, w.speed);
      }
      if (w.swingT >= 0 && (w.swingT += dt) > .42) w.swingT = -1;
      if (w.swingT >= .2 && !w.struck) {
        w.struck = true;
        _slash(w);
      }
      w.work = math.max(0, w.work - dt);
      if (moving && w.speed > 30 && (w.dust -= dt) <= 0) {
        w.dust = .14;
        _emit(_under, w.x, w.y + 8, _rnd(-8, 8), _rnd(-8, 4), .5, .12, .3, 0xd9c79a, .35);
      }
      if (w.reload <= 0 && p.reload > 0) sound?.play('reloadStart', p.x - me.x, p.y - me.y);
      if (w.reload > 0 && p.reload <= 0 && p.gun != null) sound?.play('reloadEnd', p.x - me.x, p.y - me.y);
      w.reload = p.reload;
      if (p == me && moving && w.speed > 30 && (_stepT -= dt) <= 0) {
        _stepT = w.speed > 190 ? .22 : .3;
        sound?.play('step');
      }
      w.fall = p.down ? math.min(1, w.fall + dt * 2.5) : 0;
      final a = p.facing, cx = math.cos(a), sn = math.sin(a);
      if (w.view == 'side' ? cx.abs() < sn.abs() * .8 : cx.abs() <= sn.abs() * 1.25) {
        w.view = sn > 0 ? 'front' : 'back';
      } else {
        w.view = 'side';
      }
      w.flip = w.view == 'side' && cx > 0 ? -1 : 1;
    }
    final w = _who[me.id]!;
    camX += (w.x - camX) * math.min(1, dt * 10);
    camY += (w.y - camY) * math.min(1, dt * 10);
    _shake = math.max(0, _shake - dt);
    _stepEffects(dt);
    _stepCabinViews(dt);
    _stepStructViews(dt);
    _slashes.removeWhere((s) => (s.t += dt) > (s.spear ? .2 : .16));
    if ((_noticeT -= dt) < 0) _notice = '';
    if (_got.isNotEmpty && (_gotT -= dt) <= 0) {
      for (final (i, e) in _got.entries.indexed) {
        final (n, c) = switch (e.key) { DropKind.wood => ('wood', 0xffffcc80), DropKind.stone => ('stone', 0xffcfd8dc), DropKind.food => ('food', 0xffff8a80), DropKind.gold => ('gold', 0xffffd54f), _ => (e.key.emoji, 0xffffffff) };
        _float(me.x, me.y - 40 - i * 16, '+${e.value} $n', Color(c));
      }
      _got.clear();
    }
    if ((_fullT -= dt) <= 0 && !me.down && me.slots.length >= slotCap(me) && world.drops.any((d) => d.kind.item && hypot(d.x - me.x, d.y - me.y) < 34)) {
      _fullT = 2.5;
      _float(me.x, me.y - 24, 'Slots full', const Color(0xffff8a80));
    }
    if ((_toastT -= dt) < 0) _toast = '';
    _hurt = math.max(0, _hurt - dt);
    if (world.over) {
      if (guest != null) bank(); // (the last diamonds may still be on their way)
      if (_downT == 0) {
        bank();
        if (guest == null) profile?.dropSave(); // the run is lost
      }
      _downT += dt;
    }
    _listen(dt, w);
    if ((_hudT -= dt) <= 0) {
      _hudT = .1;
      if (guest != null) {
        for (final s in world.structs) {
          if (s.kind == StructKind.dish && !explored.areas.any((a) => hypot(a.$1 - s.x, a.$2 - s.y) < 2)) explored.areas.add((s.x, s.y, dishR)); // put up before you came
        }
      }
      guide.step(this, .1);
      if (t - _fpsT >= 1) {
        hud.value.fps = (_frames / (t - _fpsT)).round();
        hud.value.slowest = (_worst * 1000).round();
        _frames = 0;
        _worst = 0;
        _fpsT = t;
      }
      final fire = world.fireNear(me.x, me.y, 1500) ?? world.fires.first, gun = me.gun;
      final lying = act && !me.down && !world.over ? world.downNear(me) : null, help = lying != null && lying.revive > 0 ? lying : null;
      final phEnd = [daySec, daySec + duskSec, cycleSec][world.phase], old = hud.value;
      hud.value = Hud()
        ..fps = old.fps
        ..slowest = old.slowest
        ..act = placing != null || _placingBoat ? 'PLACE' : world.actLabel(me)
        ..toast = help != null ? 'Helping ${help.name} up: ${(help.revive / reviveSec * 100).round()}%' : _toast
        ..room = guest != null ? '👥 ${guest!.code} · ${world.players.length}/$coopMax' : host == null || host!.closed || host!.code.isEmpty ? '' : '👥 ${host!.code} · ${world.players.length}/$coopMax'
        ..fuel = fire.fuel.ceil()
        ..fuelMax = fuelMax(fire.lvl).round()
        ..lvl = fire.lvl
        ..day = world.night
        ..phase = world.phase
        ..secsLeft = (phEnd - world.clock).ceil()
        ..stamina = me.sta / me.staMost
        ..tired = me.tired
        ..hp = me.hp
        ..maxHp = me.maxHp
        ..nights = world.night - 1
        ..over = world.over && _downT > 2.2 ? Map.of(world.kills) : null
        ..bag = Map.of(me.bag)
        ..slots = [...me.slots]
        ..slotCap = slotCap(me)
        ..level = levelOf(me.xp)
        ..tea = me.tea.ceil()
        ..cls = me.cls.emoji
        ..xp = levelOf(me.xp) >= 99 ? '(max)' : '${me.xp - xpAt(levelOf(me.xp))}/${xpAt(levelOf(me.xp) + 1) - xpAt(levelOf(me.xp))} xp'
        ..buffs = [
          for (final (e, s) in [('🍵', me.tea), ('💚', me.buffs.regen), ('💖', me.buffs.regen2), ('✨', me.buffs.safe), ('⚡', me.buffs.haste), ('🛡️', me.buffs.shield), ('🌀', me.buffs.flurry), ('⚔️', math.max(me.buffs.rage, me.buffs.power)), ('🎯', me.buffs.crit3)])
            if (s > 0) '$e${s.ceil()}s'
        ].join('  ')
        ..banner = (guest?.quiet ?? 0) > 2 ? 'Waiting for the host...' : host != null && !host!.closed && host!.code.isNotEmpty && !host!.open ? 'Reconnecting to your friends...' : me.down && !world.over ? '💀 You are down!  A friend can hold ACT next to you.${me.revive > 0 ? '  ${(me.revive / reviveSec * 100).round()}%' : ''}' : _notice.isNotEmpty ? _notice : world.phase == 2 && fire.fuel <= 0 ? '⚠ The fire is out!' : ''
        ..armed = gun != null
        ..noAmmo = gun != null && me.mag[gun]! + me.bag[gun.ammo]! <= 0
        ..loaded = gun != null && me.reload > 0 ? _clamp(1 - me.reload / gun.reloadSec, 0, 1) : 0
        ..boatSlot = _placingBoat ? boatSlot : -1
        ..ability = me.cls.ability.emoji
        ..locked = !me.ability
        ..best = profile?.best ?? 0
        ..abilityCd = me.abilityCd
        ..gun = gun == null ? (Gun.values.any((g) => me.gear.contains(g.name)) ? '⚔️' : '') : '${gun.emoji} ${me.mag[gun]}/${me.bag[gun.ammo]}'
        ..reloading = gun != null && me.reload > 0
        ..placing = placing
        ..problem = placing != null ? world.problem(me, placing!) : _placingBoat ? world.boatProblem(me) : null
        ..gems = Map.of(me.gems);
      final st = panel.value?.station;
      if (st != null && !world.near(me, st)) panel.value = null; // walked away
      final tr = panel.value?.trader;
      if (tr != null && !world.nearTrader(me, tr)) panel.value = null;
    }
  }

  /// Background sound, the sounds of day and night turning, and remembering where you have been.
  void _listen(double dt, _Who w) {
    if ((_seeT -= dt) <= 0) {
      _seeT = .6;
      explored.visit(me.x, me.y);
      final reach = math.min(_size.width, _size.height) / math.max(.01, zoom) / 2, off = -world.nearestShore(camX, camY).$2, sea = _clamp((reach - off) / math.max(1, reach * .55), 0, 1), f = world.fireNear(w.x, w.y, 520);
      sound?.ambience(darkness(world.clock) / .74, sea * sea, f != null && f.fuel > 0 ? 1 - hypot(w.x - f.x, w.y - f.y) / 520 : 0);
    }
    if (world.phase != _phase) {
      if (_phase >= 0) save();
      if (_phase >= 0 && world.phase == 1) notice('Night is approaching...');
      if (_phase >= 0) sound?.play(world.phase == 1 ? 'horn' : world.phase == 2 ? 'night' : 'dawn');
      _phase = world.phase;
    }
    if (_night >= 0 && world.night > _night) _float(0, -120, 'Night ${world.night} begins', const Color(0xffffffff));
    _night = world.night * 1.0;
    for (final f in world.fires) {
      if ((_fuels[f] ?? 0) >= 25 && f.fuel < 25 && f.fuel > 0) notice(f == world.fires.first ? 'Fire is low - bring wood!' : 'A campfire is low - bring wood!');
      _fuels[f] = f.fuel;
      if (f.fuel > 0) {
        _lit.add(f);
      } else if (_lit.remove(f)) {
        sound?.play('fireOut', f.x - w.x, f.y - w.y);
      }
    }
    if ((_saveT -= dt) <= 0) {
      _saveT = 30;
      save();
    }
    if ((_popT -= dt) <= 0) {
      _popT = _rnd(.05, .4);
      final f = world.fireNear(w.x, w.y, 600);
      if (f != null && f.fuel > 0) sound?.play('pop', f.x - w.x, f.y - w.y);
    }
  }

  void _stepEffects(double dt) {
    for (final l in [_under, _over, _smoke]) {
      l.removeWhere((p) {
        p.life -= dt;
        p.x += p.vx * dt;
        p.y += p.vy * dt;
        p.vy += p.g * dt;
        return p.life <= 0;
      });
    }
    for (final f in world.fires) {
      final r = _rings[f] ??= f.ring;
      _rings[f] = r + (f.ring - r) * math.min(1, dt * 2.5);
    }
    final fire = world.fireNear(camX, camY, 1300); // (sparks and smoke: two campfires are never in the picture together)
    if (fire != null) {
      final lit = fire.fuel > 0;
      if (lit) _fireTick += dt * (20 + 40 * fire.fuel / fuelMax(fire.lvl));
      while (_fireTick > 1) {
        _fireTick--;
        _emit(_over, fire.x + _rnd(-8, 8), fire.y - 2, _rnd(-14, 14), _rnd(-70, -35), _rnd(.6, 1.3), .08, .01, _r.nextBool() ? 0xffb347 : 0xffe08a, 1, -10);
      }
      _smokeTick += dt * (lit ? 4 : 9);
      while (_smokeTick > 1) {
        _smokeTick--;
        _emit(_under, fire.x + _rnd(-6, 6), fire.y - 14, _rnd(-6, 6), _rnd(-26, -14), 2.2, .25, .9, 0x505050, lit ? .22 : .35);
      }
    }
    for (final e in _rv.entries) {
      final v = e.value, alive = e.key.hp > 0;
      v.shake = math.max(0, v.shake - dt);
      v.bar = math.max(0, v.bar - dt);
      if (alive && !v.alive) v.pop = 0;
      v.alive = alive;
      v.pop = math.min(1, v.pop + dt * 2.5);
    }
    _rv.removeWhere((r, v) => r.hp >= r.kind.hp && v.pop >= 1 && v.shake <= 0 && v.bar <= 0);
    _fallers.removeWhere((f) {
      f.t += dt;
      if (f.kind.woody && f.t > .85 && !f.landed) {
        f.landed = true;
        sound?.play('treefall', f.res.x - me.x, f.res.y - me.y);
        _shake = math.max(_shake, .22);
        final x = f.res.x + f.dir * 70;
        for (var i = 0; i < 12; i++) {
          _emit(_under, x + _rnd(-30, 30), f.res.y + _rnd(-6, 10), _rnd(-60, 60), _rnd(-40, 10), _rnd(.5, .9), .2, .5, 0xd9c79a, .5);
        }
        _burst(_under, x, f.res.y - 10, 10, 0x5fbf5a, 120, .13);
      }
      return f.t > (f.kind.woody ? 1.55 : .38);
    });
    for (final d in world.drops) {
      (_dv[d] ??= _dropView(d)).t += dt;
    }
    if (_dv.length > world.drops.length) {
      final live = world.drops.toSet();
      _dv.removeWhere((d, _) => !live.contains(d));
    }
    _flyers.removeWhere((f) => (f.t += dt) > .2);
    _texts.removeWhere((x) {
      x.life -= dt;
      x.y -= dt * 34;
      if (x.life <= 0) x.p.dispose();
      return x.life <= 0;
    });
  }

  _DropView _dropView(Drop d) {
    if ((d.x - camX).abs() < 900 && (d.y - camY).abs() < 900) {
      _emit(_over, d.x, d.y - 6, 0, -20, .5, .16, .02, switch (d.kind) { DropKind.wood => 0xffd9a0, DropKind.food => 0xffb3b3, DropKind.diamond => 0x7fe9ff, _ => d.kind.item ? 0xffe9a8 : 0xdfe8f5 }, .8);
    }
    final from = d.kind == DropKind.scrap ? StructKind.smelter : foods.containsKey(d.kind) ? StructKind.pot : null;
    Struct? st;
    var best = 160.0;
    for (final s in world.structs) {
      if (s.kind != from) continue;
      final q = hypot(s.x - d.x, s.y - d.y);
      if (q < best) {
        best = q;
        st = s;
      }
    }
    return _DropView(_rnd(0, tau), st == null ? null : (st.x, st.y - 18));
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    _size = Size(size.x, size.y);
  }

  static double darkness(double c) => c < 5 ? .74 * (1 - c / 5) : c < 90 ? 0 : c < 120 ? .74 * (c - 90) / 30 : .74;

  final Paint _img = Paint()..filterQuality = FilterQuality.medium;

  /// Draws a picture with its anchor (ax, ay: 0..1) at the canvas origin.
  void _pic(Canvas c, ui.Image im, double w, double h, double ax, double ay, [Paint? p]) =>
      c.drawImageRect(im, Rect.fromLTWH(0, 0, im.width * 1.0, im.height * 1.0), Rect.fromLTWH(-w * ax, -h * ay, w, h), p ?? _img);

  void _shadowAt(Canvas c, double x, double y, double sx, double sy) => c.drawImageRect(art.shadow, const Rect.fromLTWH(0, 0, 64, 64), Rect.fromCenter(center: Offset(x, y), width: 64 * sx, height: 64 * sy), _img);

  @override
  void render(Canvas c) {
    if (!ready || _size.isEmpty) return;
    final w = _size.width, h = _size.height;
    zoom = math.min(w, h) / 620 * userZoom;
    final sx = _shake > 0 ? _rnd(-1, 1) * _shake * 18 : 0.0, sy = _shake > 0 ? _rnd(-1, 1) * _shake * 18 : 0.0;
    final hw = w / zoom / 2, hh = h / zoom / 2, full = Offset.zero & _size, viewR = hypot(hw, hh);
    _findNear(viewR);
    _sea(c, w, h, viewR);
    void cam() {
      c.save();
      c.translate(w / 2 + sx, h / 2 + sy);
      c.scale(zoom);
      c.translate(-camX, -camY);
    }

    cam();
    _ground(c, hw, hh, viewR);
    _drawPools(c, hw, hh);
    _drawRipples(c);
    _zones(c);
    _atlas(c, _under, false);
    _entities(c, hw, hh);
    _atlas(c, _smoke, false);
    c.restore();
    _nightfall(c, w, h);
    _fog(c, w, h);
    cam();
    _fires(c, hw, hh);
    _lavaGlow(c, hw, hh);
    _stationGlow(c, hw, hh);
    _drawSlashes(c);
    _atlas(c, _over, true);
    _eyes(c, hw, hh);
    _drawShots(c);
    _drawBullets(c);
    _aimArrow(c);
    _fireTip(c);
    _fireflies(c, hw, hh);
    _playerBars(c, hw, hh);
    for (final x in _texts) {
      c.save();
      c.translate(x.x, x.y);
      if (x.life < .5) c.scale(x.life * 2);
      x.p.paint(c, Offset(-x.p.width / 2, -x.p.height / 2));
      c.restore();
    }
    c.restore();
    _stormSky(c);
    _vignette(c);
    if (_hurt > 0 || me.down || me.hp < me.maxHp * .3) {
      final a = math.max(_hurt / .3 * .5, me.down ? .5 : me.hp < me.maxHp * .3 ? .2 + .1 * math.sin(t * 5) : 0.0);
      c.drawRect(full, Paint()..shader = ui.Gradient.radial(full.center, full.longestSide * .6, [const Color(0x00b71c1c), Color.fromRGBO(183, 28, 28, a)], const [.45, 1]));
    }
    _homeArrow(c, w, h);
    _stick(c);
  }

  void _atlas(Canvas c, List<_Part> l, bool add) {
    if (l.isEmpty) return;
    final tr = <RSTransform>[], cl = <Color>[];
    for (final p in l) {
      final k = 1 - p.life / p.max, s = math.max(.001, p.s0 + (p.s1 - p.s0) * k);
      tr.add(RSTransform.fromComponents(rotation: 0, scale: s, anchorX: 64, anchorY: 64, translateX: p.x, translateY: p.y));
      cl.add(p.col.withValues(alpha: p.a0 * (1 - k)));
    }
    c.drawAtlas(art.glow, tr, List.filled(tr.length, const Rect.fromLTWH(0, 0, 128, 128)), cl, BlendMode.modulate, null, add ? (Paint()..blendMode = BlendMode.plus) : Paint());
  }

  static const _resArt = {
    // picture, width or height on screen, anchor y, shadow
    ResKind.tree: ('tree', 0.0, 98.0, .97, 1.7, .8), ResKind.pine: ('pine', 0.0, 120.0, .97, 1.6, .75), ResKind.rock: ('rock', 46.0, 0.0, .9, 1.1, .6),
    ResKind.cactus: ('cactus', 0.0, 82.0, .97, 1.2, .6), ResKind.gold: ('gold_ore', 46.0, 0.0, .9, 1.1, .6), ResKind.bush: ('berry_bush', 44.0, 0.0, .92, 1.0, .5),
  };

  (ui.Image, double, double, double) _resSize(Res r, ResKind k) {
    final a = _resArt[k]!, im = art.spr[a.$1]!, v = k.woody ? 1 + (r.x.abs().floor() % 5) * .045 : 1.0;
    final s = (a.$2 > 0 ? a.$2 / im.width : a.$3 / im.height) * v;
    return (im, im.width * s, im.height * s, a.$4);
  }

  void _entities(Canvas c, double hw, double hh) {
    final items = <_Item>[], rx = (hw / World.cellSize).ceil() + 1, ry = (hh / World.cellSize).ceil() + 1;
    for (final r in world.resNear(camX, camY, math.max(rx, ry))) {
      if (r.hp <= 0 || (r.x - camX).abs() > hw + 90 || r.y - camY > hh + 150 || camY - r.y > hh + 60) continue;
      final sh = _resArt[r.kind]!;
      _shadowAt(c, r.x, r.y + 4, sh.$5, sh.$6); // shadows first: they lie under everything
      items.add(_Item(r.y, (c) => _drawRes(c, r)));
    }
    for (final d in world.drops) {
      items.add(_Item(d.y, (c) => _drawDrop(c, d)));
    }
    for (final s in world.structs) {
      if (!_onScreen(s.x, s.y, hw, hh)) continue;
      if (s.kind.station) _shadowAt(c, s.x, s.y + 8, 1.5, .7);
      items.add(_Item(s.kind.flat ? -1e9 : s.y, (c) => _drawStruct(c, s)));
    }
    for (final f in _flyers) {
      items.add(_Item(1e9, (c) => _drawFlyer(c, f)));
    }
    for (final f in _fallers) {
      items.add(_Item(f.res.y, (c) => _drawFaller(c, f)));
    }
    final pit = art.spr['campfire']!;
    for (final f in world.fires) {
      if (!_onScreen(f.x, f.y, hw, hh)) continue;
      items.add(_Item(f.y, (c) {
        c.save();
        c.translate(f.x, f.y + 4);
        _pic(c, pit, 84, 84.0 * pit.height / pit.width, .5, .5);
        c.restore();
      }));
    }
    _lootItems(c, items, hw, hh);
    _placeItems(c, items, hw, hh);
    _boatItems(items, hw, hh);
    _turretItems(items);
    if (placing != null) items.add(_Item(1e9, _ghost));
    if (_placingBoat) items.add(_Item(1e9, _boatGhost));
    for (final v in _mv.values) {
      if (!_onScreen(v.x, v.y, hw, hh)) continue;
      final k = _looks[v.m.kind]!;
      _shadowAt(c, v.x, v.y + k.feet - 2, k.shadow, k.shadow * .5);
      items.add(_Item(v.m.air ? v.y + 300 : v.y, (c) => _drawMob(c, v)));
    }
    for (final p in world.players) {
      if (p.boat != null && _floats[p.boat] != null && p.boat!.riders.contains(p.id)) continue; // drawn inside the boat
      final w = _who[p.id];
      if (w == null) continue;
      w.seat = Offset.zero;
      items.add(_Item(w.y, (c) => _drawPlayer(c, p)));
    }
    items.sort((a, b) => a.y.compareTo(b.y));
    for (final i in items) {
      i.draw(c);
    }
  }

  void _drawRes(Canvas c, Res r) {
    final (im, w, h, ay) = _resSize(r, r.kind);
    final v = _rv[r];
    c.save();
    c.translate(r.x, r.y);
    var skew = 0.0;
    if (v != null && v.shake > 0) {
      final s = math.sin(t * 55) * v.shake;
      c.translate(s * 3, s.abs() * -1.2);
      skew = s * .22;
    } else if (r.kind.woody) {
      skew = math.sin(t * 1.3 + r.x) * .035 + math.sin(t * 3.1 + r.x) * .01;
    } else if (r.kind == ResKind.bush) {
      skew = math.sin(t * 2 + r.x) * .02;
    }
    if (skew != 0) c.skew(-skew, 0);
    if (v != null && v.pop < 1) c.scale(.2 + .8 * (1 - math.pow(1 - v.pop, 3)));
    final tint = _resTint(r);
    _pic(c, im, w, h, .5, ay, tint == null ? null : (Paint()..filterQuality = FilterQuality.medium..colorFilter = ColorFilter.mode(tint, BlendMode.modulate)));
    c.restore();
    if (v != null && v.bar > 0 && r.hp < r.kind.hp) {
      final n = r.kind.hp.round(), tot = n * 9.0 + (n - 1) * 3, y = r.y - h * ay - 14;
      c.drawRRect(RRect.fromLTRBR(r.x - tot / 2 - 3, y - 3, r.x + tot / 2 + 3, y + 8, const Radius.circular(4)), Paint()..color = const Color(0x8c000000));
      for (var i = 0; i < n; i++) {
        final x = r.x - tot / 2 + i * 12;
        c.drawRRect(RRect.fromLTRBR(x, y, x + 9, y + 5, const Radius.circular(2)), Paint()..color = Color(i < r.hp ? (r.kind.woody ? 0xff7bd37b : r.kind == ResKind.gold ? 0xffffd54f : 0xffcfd8dc) : 0xff444444));
      }
    }
  }

  void _drawFaller(Canvas c, _Faller f) {
    final (im, w, h, ay) = _resSize(f.res, f.kind);
    c.save();
    c.translate(f.res.x, f.res.y);
    var a = 1.0;
    if (f.kind.woody) {
      final u = math.min(1.0, f.t / .85);
      a = _clamp(1 - math.max(0, (f.t - .85) / .7 - .35) / .65, 0, 1);
      c.rotate(f.dir * 1.5 * math.pow(u, 2.3));
    } else {
      final u = f.t / .38;
      a = _clamp(1 - u, 0, 1);
      c.scale(math.max(.01, 1 - u * .9));
    }
    _pic(c, im, w, h, .5, ay, Paint()..filterQuality = FilterQuality.medium..color = Color.fromRGBO(255, 255, 255, a));
    c.restore();
  }

  void _drawDrop(Canvas c, Drop d) {
    final v = _dv[d], from = v?.from, im = art.drops[d.kind]!, e = v?.t ?? 0, u = math.min(1.0, e / (from == null ? .35 : .5)), hop = math.sin(u * math.pi) * (from == null ? 26 : 46) * (1 - u * .3);
    final x = from == null ? d.x : from.$1 + (d.x - from.$1) * u, y = from == null ? d.y : from.$2 + (d.y - from.$2) * u;
    _shadowAt(c, x, y + 4, .6, .35);
    c.save();
    c.translate(x, y - hop + (u >= 1 ? math.sin(t * 3 + (v?.ph ?? 0)) * 1.2 : 0));
    if (from != null && u < 1) c.rotate(e * 14); // tumbling out of the pot or smelter
    c.scale(.85 * (.3 + .7 * math.min(1, u * 1.6)));
    _pic(c, im, im.width / 2, im.height / 2, .5, .5);
    c.restore();
  }

  void _drawFlyer(Canvas c, _Flyer f) {
    final w = _who[f.pid], u = math.min(1.0, f.t / .2), im = art.drops[f.d.kind]!;
    if (w == null) return;
    c.save();
    c.translate(f.d.x + (w.x - f.d.x) * u * u, f.d.y + (w.y - f.d.y) * u * u - math.sin(u * math.pi) * 14);
    c.scale(1 - .6 * u);
    _pic(c, im, im.width / 2, im.height / 2, .5, .5);
    c.restore();
  }

  void _drawPlayer(Canvas c, Player p) {
    final w = _who[p.id];
    if (w == null) return;
    final im = art.spr['cls_${p.cls.id}_${w.view}']!, h = 44.0, k = h / im.height, moving = w.speed > 8 && p.boat == null;
    if (p.boat == null) _shadowAt(c, w.x, w.y + 8, .8, .5);
    var lift = 0.0, rock = 0.0, sy = 1.0, sx = 1.0;
    if (moving) {
      final b = math.sin(w.walk * 10).abs();
      lift = b * h * .06;
      rock = math.sin(w.walk * 10) * .06;
      sy = 1 - .03 * b;
    } else {
      final b = math.sin(t * 2.4);
      sy = 1 + .025 * b;
      sx = 1 - .015 * b;
    }
    final turn = w.view == 'side' ? rock * -w.flip : rock * .5;
    void tool() {
      final gun = p.gun;
      if (gun != null && w.work <= 0) {
        final gi = art.spr[gun.name]!, kick = w.swingT >= 0 && w.swingT < .12 ? 6 * (1 - w.swingT / .12) : 0.0, a = w.swingT >= 0 ? w.swingA : p.raised > 0 ? p.gunDir : p.facing, len = gun == Gun.rifle ? 58.0 : 30.0;
        c.save();
        c.translate(w.x, w.y + 10 - h * .42);
        c.rotate(a);
        c.scale(1, math.cos(a) < 0 ? -1 : 1);
        c.translate(8 - kick, 0);
        _pic(c, gi, len, len * gi.height / gi.width, .15, .45);
        c.restore();
        return;
      }
      final rest = w.swingT < 0 && w.work > 0 && (w.tool == 'axe' || w.tool == 'pick'); // held still between two swings
      if (w.swingT < 0 && !rest) return _held(c, p, w, h, lift, turn, sy);
      if (w.tool.isEmpty || Gun.values.any((g) => g.name == w.tool)) return;
      if (w.tool == 'rod') {
        final o = Offset(w.x, w.y - 10), d = Offset(math.cos(w.swingA), math.sin(w.swingA) - .5);
        c.drawLine(o, o + d * 46, Paint()
          ..color = const Color(0xff8a5a30)
          ..strokeWidth = 3);
        return;
      }
      final ti = art.spr[w.tool]!, s = rest ? .42 : w.swingT; // wind-up back, fast strike, recover
      final off = s < .14 ? -1.1 * (s / .14) : s < .22 ? -1.1 + 1.9 * ((s - .14) / .08) : .8 * (1 - (s - .22) / .2);
      c.save();
      c.translate(w.x + math.cos(w.swingA) * 6, w.y + math.sin(w.swingA) * 6 + 10 - h * .42);
      if (w.tool == 'spear') {
        final poke = s < .12 ? -10 * s / .12 : s < .2 ? -10 + 38 * (s - .12) / .08 : 28 * (1 - (s - .2) / .22);
        c.rotate(w.swingA);
        c.translate(poke, 0);
        _pic(c, ti, 72, 72.0 * ti.height / ti.width, .16, .44);
        c.restore();
        return;
      }
      c.rotate(w.swingA + off);
      _pic(c, ti, 46, 46.0 * ti.height / ti.width, w.tool == 'sword' ? .08 : .1, w.tool == 'sword' ? .52 : .55);
      c.restore();
    }

    if (p.buffs.safe > 0 || p.buffs.shield > 0 || p.buffs.strong) {
      c.drawCircle(Offset(w.x, w.y - 10), 30 + math.sin(t * 6) * 2, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = Color(p.buffs.safe > 0 ? 0xb3ffd54f : p.buffs.shield > 0 ? 0xb37fc8ff : 0xb3ff6b5e));
    }
    if (w.view == 'back') tool();
    c.save();
    c.translate(w.x, w.y + 10 - lift);
    c.rotate(w.fall > 0 ? w.fall * 1.45 : turn);
    c.scale(w.flip * sx, sy);
    _pic(c, im, im.width * k, h, .5, .98, w.fall > 0 ? (Paint()..filterQuality = FilterQuality.medium..colorFilter = ColorFilter.mode(Color.lerp(const Color(0xffffffff), const Color(0xff777777), w.fall)!, BlendMode.modulate)) : null);
    c.restore();
    if (w.view != 'back') tool();
    _reloadRing(c, p, w);
  }

  /// Health above the head, and your own stamina standing to the right: over the darkness, so they can always be read.
  void _playerBars(Canvas c, double hw, double hh) {
    final back = Paint()..color = const Color(0xb3000000), full = Paint();
    for (final p in world.players) {
      final w = _who[p.id];
      if (w == null) continue;
      if (!_onScreen(w.x, w.y, hw, hh)) continue;
      final f = _clamp(p.hp / p.maxHp, 0, 1), px = w.x + w.seat.dx, py = w.y + w.seat.dy, y = py - 50;
      c.drawRRect(RRect.fromLTRBR(px - 23, y, px + 23, y + 8, const Radius.circular(4)), back);
      if (f > 0) c.drawRRect(RRect.fromLTRBR(px - 21.5, y + 1.5, px - 21.5 + 43 * f, y + 6.5, const Radius.circular(2.5)), full..color = Color(f < .25 ? 0xffff5252 : 0xff66bb6a));
      if (p.name.isNotEmpty) {
        final n = _label(p.name, 13), x0 = px - n.width / 2, ny = y - n.height - 2;
        n.paint(c, Offset(x0, ny));
        if (p.best > 0) {
          final b = _label('${p.best}', 13, const Color(0xff4fc3f7)); // the longest run
          b.paint(c, Offset(x0 - 4 - b.width, ny));
        }
      }
      final boat = p == me ? p.boat : null;
      if (boat != null) {
        final g = _clamp(boat.life / boat.def.life, 0, 1), x = px + 40, top = py - 36, sail = _label('⛵', 12);
        sail.paint(c, Offset(x + 3.5 - sail.width / 2, top - sail.height - 1));
        c.drawRRect(RRect.fromLTRBR(x, top, x + 7, top + 44, const Radius.circular(3.5)), back);
        c.drawRRect(RRect.fromLTRBR(x + 1.5, top + 42.5 - 41 * g, x + 5.5, top + 42.5, const Radius.circular(2)), full..color = Color(g > .6 ? 0xff66bb6a : g > .3 ? 0xffffee58 : 0xffff5252));
      }
      if (p != me || p.sta >= p.staMost * .99 && !p.tired) continue;
      final g = _clamp(p.sta / p.staMost, 0, 1), x = px + (boat == null ? 40 : 54), top = py - 36;
      c.drawRRect(RRect.fromLTRBR(x, top, x + 7, top + 44, const Radius.circular(3.5)), back);
      c.drawRRect(RRect.fromLTRBR(x + 1.5, top + 42.5 - 41 * g, x + 5.5, top + 42.5, const Radius.circular(2)), full..color = Color(p.tired ? (math.sin(t * 12) > 0 ? 0xffff5252 : 0xffb71c1c) : g < .3 ? 0xffffb74d : 0xffffee58));
    }
  }

  void _nightfall(Canvas c, double w, double h) {
    final k = world.clock, d = darkness(k);
    if (d <= .005) return;
    var col = const Color(0xff0a0e2e);
    var al = d;
    if (k >= 90 && k < 120) {
      final u = (k - 90) / 30; // dusk: orange first, then blue
      col = Color.lerp(const Color(0xffff8c46), col, math.pow(u, .7).toDouble())!;
      al = .12 + (d - .12) * u;
    }
    _light
      ..setFloat(0, col.r)
      ..setFloat(1, col.g)
      ..setFloat(2, col.b)
      ..setFloat(3, al);
    var n = 0;
    void lamp(double x, double y, double r, double s) {
      if (n >= 10) return;
      _light
        ..setFloat(4 + n * 4, w / 2 + (x - camX) * zoom)
        ..setFloat(5 + n * 4, h / 2 + (y - camY) * zoom)
        ..setFloat(6 + n * 4, r * zoom)
        ..setFloat(7 + n * 4, s);
      n++;
    }

    for (final f in world.fires) {
      if (f.fuel > 0 && hypot(f.x - camX, f.y - camY) < 2600 && n < 4) lamp(f.x, f.y, f.ring * 1.25 * (1 + math.sin(t * 13) * .012), 1);
    }
    for (final p in world.players) {
      if (_who[p.id] case final w?) lamp(w.x, w.y, p.cls.light, 1);
    }
    if (world.vendor case final v?) lamp(_vendorAt(v).dx, _vendorAt(v).dy, 210, 1); // his lantern
    for (final z in world.zones) {
      if (!z.totem) lamp(z.x, z.y, z.r * 1.3, 1);
    }
    while (n < 10) {
      lamp(0, 0, 0, 0);
    }
    c.drawRect(Offset.zero & _size, Paint()..shader = _light);
  }

  void _fires(Canvas c, double hw, double hh) {
    Paint add(Color col) => Paint()..blendMode = BlendMode.plus..colorFilter = ColorFilter.mode(col, BlendMode.modulate)..filterQuality = FilterQuality.low;
    for (final f in world.fires) {
      if (f.fuel <= 0 || !_onScreen(f.x, f.y, hw + f.ring, hh + f.ring)) continue;
      final k = _clamp(f.fuel / fuelMax(f.lvl), 0, 1), fl = 1 + math.sin(t * 17) * .06 + math.sin(t * 29) * .04;
      c.save();
      c.translate(f.x, f.y);
      c.drawImageRect(art.ring, const Rect.fromLTWH(0, 0, 256, 256), Rect.fromCircle(center: Offset.zero, radius: _rings[f] ?? f.ring), add(Color.fromRGBO(255, 194, 102, .35 + math.sin(t * 2) * .08)));
      c.drawImageRect(art.glow, const Rect.fromLTWH(0, 0, 128, 128), Rect.fromCircle(center: const Offset(0, -6), radius: 64 * (1.6 + k * 1.4) * fl), add(const Color.fromRGBO(255, 138, 48, .55)));
      for (var i = 0; i < 3; i++) {
        final s = (.5 + .5 * k) * (1 - i * .22) * fl;
        c.save();
        c.translate((i - 1) * 4.0, 6);
        c.rotate(math.sin(t * (6 + i * 2) + i) * .08);
        c.scale(s * (1 + math.sin(t * (9 + i * 3) + i) * .08), s * (1 + math.sin(t * (13 + i * 4) + i * 2) * .14));
        _pic(c, art.flame, 64, 96, .5, .9, Paint()..blendMode = BlendMode.plus);
        c.restore();
      }
      c.restore();
    }
  }

  void _fireflies(Canvas c, double hw, double hh) {
    final nk = darkness(world.clock) / .74;
    if (nk < .1 || me.boat != null) return;
    final tr = <RSTransform>[], cl = <Color>[];
    for (var i = 0; i < _fly.length ~/ 3; i++) {
      final ph = _fly[i * 3 + 2] * tau, x = camX + (_fly[i * 3] * 2 - 1) * hw + math.sin(t * .6 + ph) * 40, y = camY + (_fly[i * 3 + 1] * 2 - 1) * hh + math.cos(t * .5 + ph) * 30;
      if (!_near.any((e) => inIsland(world.islands[e.$1], x, y, 30))) continue; // only over land
      if (world.fires.any((f) => hypot(f.x - x, f.y - y) < f.range + 14)) continue; // and not in the light of a campfire
      tr.add(RSTransform.fromComponents(rotation: 0, scale: .14, anchorX: 64, anchorY: 64, translateX: x, translateY: y));
      cl.add(const Color(0xffd8ff6a).withValues(alpha: nk * (.4 + .6 * math.sin(t * 1.7 + ph).abs())));
    }
    if (tr.isNotEmpty) c.drawAtlas(art.glow, tr, List.filled(tr.length, const Rect.fromLTWH(0, 0, 128, 128)), cl, BlendMode.modulate, null, Paint()..blendMode = BlendMode.plus);
  }

  /// An arrow at the edge of the screen pointing to the nearest campfire, and how far it is.
  void _homeArrow(Canvas c, double w, double h) {
    final f = world.fires.reduce((a, b) => hypot(a.x - camX, a.y - camY) <= hypot(b.x - camX, b.y - camY) ? a : b);
    if (f.fuel <= 0) return;
    final x = (f.x - camX) * zoom, y = (f.y - camY) * zoom;
    if (x.abs() < w / 2 && y.abs() < h / 2) return;
    final a = math.atan2(y, x), k = math.min((w / 2 - 46) / math.max(.001, math.cos(a).abs()), (h / 2 - 160) / math.max(.001, math.sin(a).abs()));
    c.save();
    c.translate(w / 2 + math.cos(a) * k, h / 2 + math.sin(a) * k);
    c.drawCircle(Offset.zero, 21, Paint()..color = const Color(0xb3000000));
    c.drawCircle(Offset.zero, 21, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = const Color(0xffffa040));
    final fe = _label('🔥', 20);
    fe.paint(c, Offset(-fe.width / 2, -fe.height / 2));
    c.rotate(a);
    c.drawPath(Path()..addPolygon(const [Offset(34, 0), Offset(24, -8), Offset(24, 8)], true), Paint()..color = const Color(0xffffa040));
    c.rotate(-a);
    final p = _label('${(hypot(x, y) / zoom / 100).round() * 10}m', 12);
    p.paint(c, Offset(_clamp(-p.width / 2, -math.cos(a) * k - w / 2 + 4, w / 2 - math.cos(a) * k - p.width - 4), 23));
    c.restore();
  }

  /// Where the dragged ATTACK or ACT button is pointing.
  void _aimArrow(Canvas c) {
    final a = hit && aim != null ? (me.gun == null ? aim : null) : act ? actAim : null, w = _who[me.id];
    if (a == null || w == null) return;
    c.save();
    c.translate(w.x, w.y);
    c.rotate(a);
    c.drawPath(Path()..addPolygon(const [Offset(62, 0), Offset(44, -10), Offset(48, 0), Offset(44, 10)], true), Paint()..color = const Color(0xb3ffd54f));
    c.restore();
  }

  void _stick(Canvas c) {
    final a = stickAt, b = stickTo;
    if (a == null || b == null) return;
    final d = b - a, m = math.min(100.0, d.distance), k = d.distance == 0 ? a : a + d / d.distance * m;
    c.drawCircle(a, 63, Paint()..color = const Color(0x33ffffff));
    c.drawCircle(a, 63, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = const Color(0x66ffffff));
    c.drawCircle(k, 26, Paint()..color = m > 63 ? const Color(0xd0ffb74d) : const Color(0x99ffffff));
  }
}

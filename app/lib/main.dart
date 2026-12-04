import 'dart:math' as math;
import 'package:flame/game.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'coop.dart';
import 'fishing.dart';
import 'game/art.dart';
import 'game/island_game.dart';
import 'game/map_view.dart';
import 'game/sound.dart';
import 'game_over.dart';
import 'guide.dart';
import 'intro.dart';
import 'lobby.dart';
import 'menus.dart';
import 'profile.dart';
import 'sim/world.dart';
import 'ui.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(const IslandNightApp());
}

class IslandNightApp extends StatefulWidget {
  const IslandNightApp({super.key});

  @override
  State<IslandNightApp> createState() => _IslandNightAppState();
}

class _IslandNightAppState extends State<IslandNightApp> with WidgetsBindingObserver {
  final Art _art = Art();
  final Sound _sound = Sound();
  Profile? _profile;
  IslandGame? _game; // none: on the title screen
  String _lastRun = '';
  bool _intro = true;
  TitleAt _at = TitleAt.front; // after a game: back to your character

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) => _sound.awake(s == AppLifecycleState.resumed || s == AppLifecycleState.inactive);

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// The fire crackles while the title screen shows it.
  void _crackle() => _sound.campfire(!_intro && _game == null);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sound.load();
    Profile.load().then((p) {
      _sound.setMuted(p.muted);
      setState(() => _profile = p);
      p.sync();
    });
  }

  /// A game that friends can join: a new one, or the saved one (no class).
  void _host(Profile p, ClassDef? c) {
    if (c == null) {
      _continue(p);
    } else {
      setState(() => _game = IslandGame(art: _art, sound: _sound, cls: c, profile: p));
      _crackle();
    }
    _game?.openRoom();
  }

  /// Joins a friend's game. Gives what went wrong.
  Future<String> _join(Profile p, ClassDef c, String code) async {
    final q = CoopGuest(code, p.token, name: p.shownName, cls: c, xp: p.xp, best: p.best), why = await q.join();
    if (why.isNotEmpty) return why;
    if (!mounted || _game != null) {
      q.leave();
      return '';
    }
    setState(() => _game = IslandGame.guest(q, art: _art, sound: _sound, profile: p));
    _crackle();
    return '';
  }

  void _continue(Profile p) {
    IslandGame? g;
    try {
      g = IslandGame.load(p.saved!, art: _art, sound: _sound, profile: p);
    } catch (e) {
      debugPrint('Saved game: $e');
      p.dropSave(); // it cannot be read
    }
    setState(() => _game = g);
    _crackle();
  }

  void _leave(IslandGame g) {
    g.part();
    final d = g.world.night - 1, n = g.me.gems.values.fold(0, (a, b) => a + b);
    setState(() {
      _lastRun = g.world.over ? 'Last run: $d day${d == 1 ? '' : 's'} survived  ·  +$n 💎' : '';
      _game = null;
    });
    _crackle();
  }

  @override
  Widget build(BuildContext context) => WidgetsApp(
        title: 'Island Night',
        color: const Color(0xff0d2a40),
        debugShowCheckedModeBanner: false,
        builder: (_, _) {
          final p = _profile, g = _game;
          if (p == null) return const ColoredBox(color: introBack);
          if (_intro) {
            return Directionality(
              textDirection: TextDirection.ltr,
              child: Intro(
                muted: p.muted,
                onDone: () {
                  setState(() => _intro = false);
                  _crackle();
                },
              ),
            );
          }
          if (g == null) {
            return TitleScreens(profile: p, lastRun: _lastRun, at: _at, onAt: (a) => _at = a, onPlay: (c) {
              setState(() => _game = IslandGame(art: _art, sound: _sound, cls: c, profile: p));
              _crackle();
            }, onContinue: () => _continue(p), onHost: (c) => _host(p, c), onJoin: (c, code) => _join(p, c, code));
          }
          return GameScreen(key: ObjectKey(g), game: g, onLeave: () => _leave(g));
        },
      );
}

class GameScreen extends StatefulWidget {
  const GameScreen({super.key, required this.game, this.onLeave});
  final IslandGame game;
  final VoidCallback? onLeave;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> with WidgetsBindingObserver {
  late final IslandGame g = widget.game;
  int? _stick;
  bool _debug = false, _map = false, _menu = false, _help = false, _multi = false;
  String _saved = '';
  int? _aimer, _actor;
  Offset _aimAt = Offset.zero, _knob = Offset.zero, _actAt = Offset.zero, _actKnob = Offset.zero;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    g.hint.addListener(_onHint);
  }

  /// A page of the guide stops the game while it is read (not when playing together).
  void _onHint() {
    _letGo();
    if (g.hint.value != null) {
      if (!g.shared) g.pauseEngine();
    } else if (!_menu) {
      g.resumeEngine();
    }
  }

  @override
  void dispose() {
    g.hint.removeListener(_onHint);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    g.sound?.awake(s == AppLifecycleState.resumed || s == AppLifecycleState.inactive);
    if (s == AppLifecycleState.resumed) return;
    g.save();
    _stick = _aimer = _actor = null; // a call or a swipe home must not leave you walking
    g.releaseAll();
  }

  void _endStick(PointerEvent e) {
    if (e.pointer != _stick) return;
    _stick = null;
    g.stickAt = g.stickTo = null;
  }

  void _letGo() {
    _stick = _aimer = _actor = null;
    g.releaseAll();
  }

  void _openMap(bool on) {
    _letGo();
    setState(() {
      _map = on;
      _knob = _actKnob = Offset.zero;
    });
  }

  /// The menu stops the game while it is open (not when playing together).
  void _openMenu(bool on) {
    _letGo();
    on && !g.shared ? g.pauseEngine() : g.resumeEngine();
    setState(() {
      _menu = on;
      _help = _multi = false;
      _saved = '';
    });
  }

  Widget _pause() => Sheet(title: 'Menu', onClose: () => _openMenu(false), children: [
        Btn('Resume', () => _openMenu(false), pad: const EdgeInsets.symmetric(vertical: 12)),
        const SizedBox(height: 10),
        if (g.profile != null && g.guest == null) ...[
          Btn('💾 Save game', () {
            g.save();
            setState(() => _saved = g.world.over ? 'This run is over.' : 'Saved. Continue it from the first screen.');
          }, on: !g.world.over, pad: const EdgeInsets.symmetric(vertical: 12)),
          Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(_saved.isEmpty ? 'The game also saves by itself. A new game replaces the saved one, and a lost run is not kept.' : _saved, textAlign: TextAlign.center, style: bold.copyWith(fontSize: 13, fontWeight: FontWeight.w500))),
        ],
        ..._together(),
        const SizedBox(height: 10),
        if (g.profile case final p?) ...[
          Btn(p.hints == null ? '📖 Show the guide again' : '📖 Turn the guide off', () => setState(() => p.guide(p.hints == null)), pad: const EdgeInsets.symmetric(vertical: 12)),
          const SizedBox(height: 10),
        ],
        Btn('🎮 Controls', () => setState(() => _help = !_help), pad: const EdgeInsets.symmetric(vertical: 12)),
        if (_help)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
                'Left side of the screen: drag to walk, push past the ring to run.\n'
                'ACT: chop, mine, pick, open, refuel, board a boat. Drag it to choose which way.\n'
                'ATTACK: hold to keep attacking, drag it to aim.\n'
                'With a gun it says AIM: it fires after 2 seconds, and keeps firing while you hold it.\n'
                '🛠️: craft and build.\n'
                'Weapon button: tap to change weapon, hold to reload.\n'
                'Ability button: unlock it first, at the Ability Unlocker trader.\n'
                'Items next to ATTACK: tap to use one.\n'
                '🗺️ map, + and − zoom, 🔊 sound.',
                style: bold.copyWith(fontSize: 13, height: 1.5, fontWeight: FontWeight.w500)),
          ),
        const SizedBox(height: 10),
        Btn(g.profile == null || g.guest != null ? 'Leave' : 'Save and leave', () {
          g.save();
          g.resumeEngine();
          widget.onLeave?.call();
        }, red: true, pad: const EdgeInsets.symmetric(vertical: 12)),
      ]);

  /// Playing with friends: who is here, the code for them to join, or the button that lets them.
  List<Widget> _together() {
    final h = g.host, on = h != null && !h.closed, code = g.guest?.code ?? h?.code ?? '';
    Widget line(String s, [double size = 13, Color? col]) => Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Text(s, textAlign: TextAlign.center, style: bold.copyWith(fontSize: size, fontWeight: size > 14 ? FontWeight.w800 : FontWeight.w500, color: col)));
    if (g.guest == null && !on) {
      return [
        Btn('👥 Make this game multiplayer', () {
          if (g.profile?.signedIn ?? false) {
            g.openRoom();
            _openMenu(false); // the code comes up in the game
          } else {
            setState(() => _multi = true);
          }
        }, pad: const EdgeInsets.symmetric(vertical: 12)),
        if (_multi) line('Sign in first: save and leave, then choose Multiplayer. After that, host your saved game.'),
      ];
    }
    return [
      ValueListenableBuilder(
        valueListenable: g.hud,
        builder: (_, _, _) => Column(children: [
          if (code.isNotEmpty) line('Room code: $code', 20, gold) else line('Opening a room...'),
          if (code.isNotEmpty && on) line('Friends choose Multiplayer, type this code and join.'),
          line([for (final p in g.world.players) '${p.down ? '💀' : p.cls.emoji} ${p.name}'].join('   '), 14),
        ]),
      ),
      if (on) Btn('Stop multiplayer', () => setState(g.closeRoom), red: true, pad: const EdgeInsets.symmetric(vertical: 12)),
    ];
  }

  void _endAim(PointerEvent e) {
    if (e.pointer != _aimer) return;
    _aimer = null;
    g.pressHit(false);
    setState(() => _knob = Offset.zero);
  }

  void _endAct(PointerEvent e) {
    if (e.pointer != _actor) return;
    _actor = null;
    g.pressAct(false);
    setState(() => _actKnob = Offset.zero);
  }

  /// ACT: the same. Dragged, it works on what is that way.
  Widget _act() => Listener(
        key: const ValueKey('act'),
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) {
          if (_actor != null) return;
          _actor = e.pointer;
          _actAt = e.position;
          g.pressAct(true);
        },
        onPointerMove: (e) {
          if (e.pointer != _actor) return;
          final d = e.position - _actAt, m = d.distance;
          g.actAim = m > 16 ? d.direction : null;
          setState(() => _actKnob = m > 40 ? d * (40 / m) : d);
        },
        onPointerUp: _endAct,
        onPointerCancel: _endAct,
        child: Transform.translate(
          offset: _actKnob,
          child: Container(
            width: 88,
            height: 88,
            alignment: Alignment.center,
            decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xb32e7d32), border: Border.fromBorderSide(BorderSide(color: Color(0x99ffffff), width: 3))),
            child: ValueListenableBuilder(valueListenable: g.hud, builder: (_, h, _) => Text(h.act, style: bold.copyWith(fontSize: h.act.length > 5 ? 14 : 18))),
          ),
        ),
      );

  /// ATTACK: hold to keep attacking, drag to choose the direction (the button follows the finger).
  Widget _attack() => Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) {
          if (_aimer != null) return;
          _aimer = e.pointer;
          _aimAt = e.position;
          g.pressHit(true);
        },
        onPointerMove: (e) {
          if (e.pointer != _aimer) return;
          final d = e.position - _aimAt, m = d.distance;
          g.aim = m > 16 ? d.direction : null;
          setState(() => _knob = m > 40 ? d * (40 / m) : d);
        },
        onPointerUp: _endAim,
        onPointerCancel: _endAim,
        child: Transform.translate(
          offset: _knob,
          child: Container(
            width: 108,
            height: 108,
            alignment: Alignment.center,
            decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xb3b71c1c), border: Border.fromBorderSide(BorderSide(color: Color(0x99ffffff), width: 3))),
            child: ValueListenableBuilder(valueListenable: g.hud, builder: (_, h, _) => Text(h.armed ? 'AIM' : 'ATTACK', style: bold.copyWith(fontSize: h.armed ? 22 : 18))),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context), size = MediaQuery.sizeOf(context), tall = size.height > size.width;
    return Stack(fit: StackFit.expand, children: [
      Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) {
          if (_stick != null || g.me.down || e.localPosition.dx > size.width * .6) return;
          _stick = e.pointer;
          g.stickAt = g.stickTo = e.localPosition;
        },
        onPointerMove: (e) {
          if (e.pointer == _stick) g.stickTo = e.localPosition;
        },
        onPointerUp: _endStick,
        onPointerCancel: _endStick,
        child: GameWidget(game: g),
      ),
      Positioned(
        left: pad.left + 12,
        right: pad.right + 66,
        top: pad.top + 8,
        child: ValueListenableBuilder(valueListenable: g.hud, builder: (_, h, _) => _top(h)),
      ),
      Positioned(
        left: pad.left + 12,
        right: pad.right + 12,
        top: size.height * .24,
        child: IgnorePointer(
          child: ValueListenableBuilder(
            valueListenable: g.hud,
            builder: (_, h, _) => Column(children: [
              if (h.banner.isNotEmpty) Text(h.banner, textAlign: TextAlign.center, style: bold.copyWith(fontSize: h.banner.length > 60 ? 16 : 22)),
              Text(h.toast, textAlign: TextAlign.center, style: bold.copyWith(fontSize: 18)),
            ]),
          ),
        ),
      ),
      ValueListenableBuilder(valueListenable: g.hud, builder: (_, h, _) => h.placing == null ? const SizedBox.shrink() : _placing(h, pad)),
      Positioned(
        right: pad.right + (tall ? 12 : 144),
        bottom: pad.bottom + (tall ? 292 : 28),
        child: ValueListenableBuilder(valueListenable: g.hud, builder: (_, h, _) => _slots(h, tall)),
      ),
      Positioned(left: pad.left + 12, bottom: pad.bottom + 16, child: _small('🗺️', () => _openMap(true), size: 52)),
      Positioned(
        right: pad.right + 38,
        bottom: pad.bottom + 150,
        child: GestureDetector(
          onTap: () {
            _letGo();
            if (!g.me.down) g.panel.value = Panel(null);
          },
          child: Container(
            width: 64,
            height: 64,
            alignment: Alignment.center,
            decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xb35d4037), border: Border.fromBorderSide(BorderSide(color: Color(0x99ffffff), width: 3))),
            child: Text('🛠️', style: bold.copyWith(fontSize: 26)),
          ),
        ),
      ),
      Positioned(right: pad.right + 24, bottom: pad.bottom + 28, child: _attack()),
      Positioned(
        right: pad.right + 42,
        bottom: pad.bottom + 224,
        child: ValueListenableBuilder(valueListenable: g.hud, builder: (_, h, _) => h.ability.isEmpty ? const SizedBox.shrink() : _round(h.locked ? '🔒' : h.abilityCd > 0 ? '${h.abilityCd.ceil()}' : h.ability, g.useAbility, on: !h.locked && h.abilityCd <= 0)),
      ),
      Positioned(
        right: pad.right + 120,
        bottom: pad.bottom + 216,
        child: ValueListenableBuilder(
            valueListenable: g.hud,
            builder: (_, h, _) => h.gun.isEmpty || h.placing != null || h.boatSlot >= 0
                ? const SizedBox.shrink()
                : _round(h.reloading ? '⟳' : h.gun, () {
                    g.order('weapon', const []);
                    g.sound?.play('pickup');
                  }, on: !h.reloading, wide: 78, hold: () => g.order('reload', const []), red: h.noAmmo, fill: h.loaded)),
      ),
      Positioned(
        right: pad.right + 116,
        bottom: pad.bottom + 118,
        child: _act(),
      ),
      Positioned(
        right: pad.right + 12,
        top: pad.top + 8,
        child: Column(children: [
          _small('+', () => g.setZoom(g.userZoom * 1.15)),
          const SizedBox(height: 8),
          _small('−', () => g.setZoom(g.userZoom / 1.15)),
          const SizedBox(height: 8),
          if (g.sound case final s?) ...[
            _small(s.muted ? '🔇' : '🔊', () => setState(() {
                  s.setMuted(!s.muted);
                  g.profile?.keepMuted(s.muted);
                })),
            const SizedBox(height: 8),
          ],
          _small('FPS', () => setState(() => _debug = !_debug)),
          if (widget.onLeave != null) ...[
            const SizedBox(height: 8),
            _small('☰', () => _openMenu(true)),
          ],
        ]),
      ),
      ValueListenableBuilder(
        valueListenable: g.panel,
        builder: (_, p, _) => p == null ? const SizedBox.shrink() : ValueListenableBuilder(valueListenable: g.hud, builder: (_, _, _) => StationMenu(key: ObjectKey(p), g: g, panel: p)),
      ),
      if (_menu) _pause(),
      ValueListenableBuilder(valueListenable: g.fishing, builder: (_, q, _) => q == null ? const SizedBox.shrink() : FishingView(key: ObjectKey(q), g: g, pool: q)),
      ValueListenableBuilder(
        valueListenable: g.hint,
        builder: (_, h, _) => h == null
            ? const SizedBox.shrink()
            : GuidePage(
                hint: h,
                onDone: () => g.hint.value = null,
                onSkip: () {
                  g.profile?.guide(false);
                  g.hint.value = null;
                }),
      ),
      if (_map) MapView(world: g.world, me: g.me, explored: g.explored, onClose: () => _openMap(false)),
      ValueListenableBuilder(
        valueListenable: g.ended,
        builder: (_, s, _) => s.isEmpty
            ? const SizedBox.shrink()
            : Sheet(title: 'Multiplayer', onClose: () {}, children: [
                Text('$s Your diamonds and levels are kept.', style: bold),
                const SizedBox(height: 14),
                Btn('Back to the title screen', () {
                  g.bank();
                  widget.onLeave?.call();
                }, pad: const EdgeInsets.symmetric(vertical: 12)),
              ]),
      ),
      ValueListenableBuilder(valueListenable: g.hud, builder: (_, h, _) => h.over == null ? const SizedBox.shrink() : GameOver(g: g, onLeave: widget.onLeave)),
    ]);
  }

  /// What you are carrying, empty places too: tap something to eat it, drink it or set it down. Upright: down the right-hand side.
  Widget _slots(Hud h, bool tall) {
    final n = math.max(h.slotCap, h.slots.length);
    Widget line(int from) {
      final l = [for (var i = from; i < math.min(n, from + 4); i++) _slot(i < h.slots.length ? h.slots[i] : null, i, i == h.boatSlot)];
      return tall ? Column(mainAxisSize: MainAxisSize.min, children: l) : Row(mainAxisSize: MainAxisSize.min, children: l);
    }

    final lines = [for (var i = (n - 1) ~/ 4 * 4; i >= 0; i -= 4) line(i)];
    return tall ? Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: lines) : Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: lines);
  }

  Widget _slot(DropKind? k, int i, bool on) => GestureDetector(
        onTap: k == null ? null : () => g.tapSlot(i),
        child: Container(
          width: 50,
          height: 50,
          margin: const EdgeInsets.only(left: 6, top: 6),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: Color(k == null ? 0x59000000 : 0x99000000), borderRadius: BorderRadius.circular(12), border: Border.all(color: on ? gold : Color(k == null ? 0x59ffffff : 0x99ffffff), width: on ? 3 : 2)),
          child: k == null ? null : IconText(k.emoji, style: bold.copyWith(fontSize: 24)),
        ),
      );

  Widget _round(String s, VoidCallback f, {bool on = true, double wide = 56, VoidCallback? hold, bool red = false, double fill = 0}) => GestureDetector(
        onTap: f,
        onLongPress: hold,
        child: Container(
          width: wide,
          height: 56,
          alignment: Alignment.center,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(28), color: Color(on ? 0xb3512da8 : 0xb3333a44), gradient: fill <= 0 ? null : SweepGradient(startAngle: 0, endAngle: math.pi * 2, transform: const GradientRotation(-math.pi / 2), colors: const [Color(0xd9ffd000), Color(0xd9ffd000), Color(0xd90b1a2a), Color(0xd90b1a2a)], stops: [0, fill, fill, 1]), border: Border.all(color: const Color(0x99ffffff), width: 3)),
          child: Text(s, style: bold.copyWith(fontSize: s.length > 4 ? 13 : 24, color: red ? const Color(0xffff6b6b) : null)),
        ),
      );

  Widget _placing(Hud h, EdgeInsets pad) => Positioned(
        left: pad.left + 66,
        right: pad.right + 66,
        bottom: pad.bottom + 292,
        child: Column(children: [
          Text(h.problem ?? 'Looks good: press PLACE to put it down', textAlign: TextAlign.center, style: bold.copyWith(color: h.problem == null ? const Color(0xffb9f6ca) : const Color(0xffff8a80))),
          const SizedBox(height: 6),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            if (h.placing?.turns ?? false) ...[SizedBox(width: 120, child: Btn('Rotate', g.rotate)), const SizedBox(width: 10)],
            SizedBox(width: 120, child: Btn('Cancel', g.stopPlacing, red: true)),
          ]),
        ]),
      );

  Widget _small(String s, VoidCallback f, {double size = 44}) => GestureDetector(
        onTap: f,
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: const Color(0x80000000), borderRadius: BorderRadius.circular(10)),
          child: Text(s, style: bold.copyWith(fontSize: s == 'FPS' ? 12 : 22)),
        ),
      );

  Widget _top(Hud h) => IgnorePointer(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 8, runSpacing: 6, children: [
            _chip('${['☀️ Day', '🌇 Dusk', '🌙 Night'][h.phase]} ${h.day} · ${h.secsLeft}s'),
            _chip('🔥 Lv ${h.lvl} · ${h.fuel}/${h.fuelMax}', bar: h.fuel / h.fuelMax),
            _chip([
              for (final k in DropKind.values)
                if (k.index < 3 || (h.bag[k] ?? 0) > 0 && k != DropKind.ammoP && k != DropKind.ammoR) '${k.emoji} ${h.bag[k] ?? 0}'
            ].join('   ')),
            _chip('${h.cls} Lv ${h.level} · ${h.xp}${h.gems.isEmpty ? '' : '   💎 ${h.gems.values.reduce((a, b) => a + b)}'}'),
            if (h.buffs.isNotEmpty) _chip(h.buffs),
            if (h.room.isNotEmpty) _chip(h.room),
          ]),
          if (_debug) Padding(padding: const EdgeInsets.only(top: 6), child: _chip('${h.fps} FPS · slowest frame ${h.slowest} ms')),
        ]),
      );

  Widget _chip(String s, {double? bar, Color col = const Color(0xffffa040)}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: const Color(0x80000000), borderRadius: BorderRadius.circular(10)),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          IconText(s, style: bold),
          if (bar != null)
            Container(
              margin: const EdgeInsets.only(top: 3),
              width: 110,
              height: 5,
              color: const Color(0x66000000),
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(widthFactor: bar.clamp(0, 1), child: Container(color: bar < .25 ? const Color(0xffff5252) : col)),
            ),
        ]),
      );
}

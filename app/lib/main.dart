import 'package:flame/game.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'game/art.dart';
import 'game/island_game.dart';
import 'game/map_view.dart';
import 'game/sound.dart';
import 'sim/world.dart';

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

class _IslandNightAppState extends State<IslandNightApp> {
  final Art _art = Art();
  final Sound _sound = Sound();
  late IslandGame _game = IslandGame(art: _art, sound: _sound);

  @override
  void initState() {
    super.initState();
    _sound.load();
  }

  @override
  Widget build(BuildContext context) => WidgetsApp(
        title: 'Island Night',
        color: const Color(0xff0d2a40),
        debugShowCheckedModeBanner: false,
        builder: (_, _) => GameScreen(key: ObjectKey(_game), game: _game, onAgain: () => setState(() => _game = IslandGame(art: _art, sound: _sound))),
      );
}

const _bold = TextStyle(color: Color(0xffffffff), fontSize: 14, fontWeight: FontWeight.w800, decoration: TextDecoration.none, shadows: [Shadow(blurRadius: 3), Shadow(blurRadius: 3)]);

const _icons = {DropKind.wood: '🪵', DropKind.stone: '🪨', DropKind.food: '🍓', DropKind.gold: '🥇', DropKind.meat: '🥩', DropKind.pelt: '🐺', DropKind.foot: '🐾', DropKind.diamond: '💎'};

class GameScreen extends StatefulWidget {
  const GameScreen({super.key, required this.game, this.onAgain});
  final IslandGame game;
  final VoidCallback? onAgain;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> with WidgetsBindingObserver {
  late final IslandGame g = widget.game;
  int? _stick;
  bool _debug = false, _map = false;
  int? _aimer;
  Offset _aimAt = Offset.zero, _knob = Offset.zero;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    g.sound?.awake(s == AppLifecycleState.resumed || s == AppLifecycleState.inactive);
    if (s == AppLifecycleState.resumed) return;
    _stick = _aimer = null; // a call or a swipe home must not leave you walking
    g.releaseAll();
  }

  void _endStick(PointerEvent e) {
    if (e.pointer != _stick) return;
    _stick = null;
    g.stickAt = g.stickTo = null;
  }

  void _openMap(bool on) {
    _stick = _aimer = null;
    g.releaseAll();
    setState(() {
      _map = on;
      _knob = Offset.zero;
    });
  }

  void _endAim(PointerEvent e) {
    if (e.pointer != _aimer) return;
    _aimer = null;
    g.pressHit(false);
    setState(() => _knob = Offset.zero);
  }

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
            child: Text('ATTACK', style: _bold.copyWith(fontSize: 18)),
          ),
        ),
      );

  Widget _gameOver(Hud h) {
    final kills = h.over!.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return Container(
      alignment: Alignment.center,
      decoration: const BoxDecoration(gradient: RadialGradient(center: Alignment(0, -.4), radius: 1.2, colors: [Color(0xf21b2f4a), Color(0xfa060d18)])),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('GAME OVER', style: _bold.copyWith(fontSize: 42, letterSpacing: 2, color: const Color(0xffff6b5e))),
            const SizedBox(height: 6),
            Text('You survived ${h.nights} day${h.nights == 1 ? '' : 's'}', style: _bold.copyWith(fontSize: 17)),
            const SizedBox(height: 16),
            Container(
              width: 340,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(color: const Color(0xff10243a), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xffffd000), width: 2)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('Creatures defeated', style: _bold.copyWith(fontSize: 16)),
                const SizedBox(height: 8),
                if (kills.isEmpty) Text('Nothing this time.', style: _bold.copyWith(color: const Color(0xb3ffffff))),
                for (final k in kills)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      Text('${k.key.emoji} ${k.key.title}', style: _bold.copyWith(fontSize: 16)),
                      Text('× ${k.value}', style: _bold.copyWith(fontSize: 16)),
                    ]),
                  ),
              ]),
            ),
            const SizedBox(height: 22),
            GestureDetector(
              onTap: widget.onAgain,
              child: Container(
                width: 280,
                padding: const EdgeInsets.symmetric(vertical: 15),
                alignment: Alignment.center,
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xff3fd196), Color(0xff17835a)])),
                child: Text('Try again', style: _bold.copyWith(fontSize: 20)),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context), size = MediaQuery.sizeOf(context);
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
        top: size.height * .22,
        child: IgnorePointer(
          child: ValueListenableBuilder(valueListenable: g.hud, builder: (_, h, _) => Text(h.toast, textAlign: TextAlign.center, style: _bold.copyWith(fontSize: 18))),
        ),
      ),
      Positioned(right: pad.right + 24, bottom: pad.bottom + 28, child: _attack()),
      Positioned(
        right: pad.right + 116,
        bottom: pad.bottom + 118,
        child: _Hold(
          onChange: g.pressAct,
          child: Container(
            width: 88,
            height: 88,
            alignment: Alignment.center,
            decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xb32e7d32), border: Border.fromBorderSide(BorderSide(color: Color(0x99ffffff), width: 3))),
            child: ValueListenableBuilder(valueListenable: g.hud, builder: (_, h, _) => Text(h.act, style: _bold.copyWith(fontSize: h.act.length > 5 ? 14 : 18))),
          ),
        ),
      ),
      Positioned(
        right: pad.right + 12,
        top: pad.top + 8,
        child: Column(children: [
          _small('🗺️', () => _openMap(true)),
          const SizedBox(height: 8),
          _small('+', () => g.setZoom(g.userZoom * 1.15)),
          const SizedBox(height: 8),
          _small('−', () => g.setZoom(g.userZoom / 1.15)),
          const SizedBox(height: 8),
          if (g.sound case final s?) ...[
            _small(s.muted ? '🔇' : '🔊', () => setState(() => s.setMuted(!s.muted))),
            const SizedBox(height: 8),
          ],
          _small('FPS', () => setState(() => _debug = !_debug)),
        ]),
      ),
      if (_map) MapView(world: g.world, me: g.me, explored: g.explored, onClose: () => _openMap(false)),
      ValueListenableBuilder(valueListenable: g.hud, builder: (_, h, _) => h.over == null ? const SizedBox.shrink() : _gameOver(h)),
    ]);
  }

  Widget _small(String s, VoidCallback f) => GestureDetector(
        onTap: f,
        child: Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: const Color(0x80000000), borderRadius: BorderRadius.circular(10)),
          child: Text(s, style: _bold.copyWith(fontSize: s == 'FPS' ? 12 : 22)),
        ),
      );

  Widget _top(Hud h) => IgnorePointer(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 8, runSpacing: 6, children: [
            _chip('${['☀️ Day', '🌇 Dusk', '🌙 Night'][h.phase]} ${h.day} · ${h.secsLeft}s'),
            _chip('🔥 Lv ${h.lvl} · ${h.fuel}/${h.fuelMax}', bar: h.fuel / h.fuelMax),
            _chip('❤️ ${h.hp.ceil()}/${h.maxHp.round()}', bar: h.hp / h.maxHp, col: const Color(0xff66bb6a)),
            _chip([
              for (final k in DropKind.values)
                if (k.index < 3 || (h.bag[k] ?? 0) > 0) '${_icons[k]} ${h.bag[k] ?? 0}'
            ].join('   ')),
          ]),
          if (_debug) Padding(padding: const EdgeInsets.only(top: 6), child: _chip('${h.fps} FPS · slowest frame ${h.slowest} ms')),
        ]),
      );

  Widget _chip(String s, {double? bar, Color col = const Color(0xffffa040)}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: const Color(0x80000000), borderRadius: BorderRadius.circular(10)),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(s, style: _bold),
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

/// A button that stays on while a finger is on it.
class _Hold extends StatefulWidget {
  const _Hold({required this.onChange, required this.child});
  final ValueChanged<bool> onChange;
  final Widget child;

  @override
  State<_Hold> createState() => _HoldState();
}

class _HoldState extends State<_Hold> {
  bool _on = false;
  void _set(bool v) {
    setState(() => _on = v);
    widget.onChange(v);
  }

  @override
  Widget build(BuildContext context) => Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) => _set(true),
        onPointerUp: (_) => _set(false),
        onPointerCancel: (_) => _set(false),
        child: Transform.scale(scale: _on ? .92 : 1, child: widget.child),
      );
}

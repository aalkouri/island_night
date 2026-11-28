import 'package:flame/game.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'game/island_game.dart';
import 'sim/world.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(const IslandNightApp());
}

class IslandNightApp extends StatelessWidget {
  const IslandNightApp({super.key});

  @override
  Widget build(BuildContext context) => WidgetsApp(
        title: 'Island Night',
        color: const Color(0xff0d2a40),
        debugShowCheckedModeBanner: false,
        builder: (_, _) => GameScreen(game: IslandGame()),
      );
}

const _bold = TextStyle(color: Color(0xffffffff), fontSize: 14, fontWeight: FontWeight.w800, decoration: TextDecoration.none, shadows: [Shadow(blurRadius: 3), Shadow(blurRadius: 3)]);

class GameScreen extends StatefulWidget {
  const GameScreen({super.key, required this.game});
  final IslandGame game;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> with WidgetsBindingObserver {
  late final IslandGame g = widget.game;
  int? _stick;
  bool _debug = false;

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
    if (s == AppLifecycleState.resumed) return;
    _stick = null; // a call or a swipe home must not leave you walking
    g.releaseAll();
  }

  void _endStick(PointerEvent e) {
    if (e.pointer != _stick) return;
    _stick = null;
    g.stickAt = g.stickTo = null;
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context), size = MediaQuery.sizeOf(context);
    return Stack(fit: StackFit.expand, children: [
      Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) {
          if (_stick != null || e.localPosition.dx > size.width * .6) return;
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
        right: pad.right + 12,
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
      Positioned(
        right: pad.right + 24,
        bottom: pad.bottom + 28,
        child: _Hold(
          onChange: (v) => g.act = v,
          child: Container(
            width: 104,
            height: 104,
            alignment: Alignment.center,
            decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xb32e7d32), border: Border.fromBorderSide(BorderSide(color: Color(0x99ffffff), width: 3))),
            child: ValueListenableBuilder(valueListenable: g.hud, builder: (_, h, _) => Text(h.act, style: _bold.copyWith(fontSize: h.act.length > 5 ? 16 : 20))),
          ),
        ),
      ),
      Positioned(
        right: pad.right + 12,
        top: pad.top + 64,
        child: Column(children: [
          _small('+', () => g.setZoom(g.userZoom * 1.15)),
          const SizedBox(height: 8),
          _small('−', () => g.setZoom(g.userZoom / 1.15)),
          const SizedBox(height: 8),
          _small('FPS', () => setState(() => _debug = !_debug)),
        ]),
      ),
    ]);
  }

  Widget _small(String s, VoidCallback f) => GestureDetector(
        onTap: f,
        child: Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: const Color(0x80000000), borderRadius: BorderRadius.circular(10)),
          child: Text(s, style: _bold.copyWith(fontSize: s.length > 1 ? 12 : 22)),
        ),
      );

  Widget _top(Hud h) => IgnorePointer(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 8, runSpacing: 6, children: [
            _chip('${['☀️ Day', '🌇 Dusk', '🌙 Night'][h.phase]} ${h.day} · ${h.secsLeft}s'),
            _chip('🔥 Lv ${h.lvl} · ${h.fuel}/${h.fuelMax}', bar: h.fuel / h.fuelMax),
            _chip('🪵 ${h.bag[DropKind.wood] ?? 0}   🪨 ${h.bag[DropKind.stone] ?? 0}   🍓 ${h.bag[DropKind.food] ?? 0}   🥇 ${h.bag[DropKind.gold] ?? 0}'),
          ]),
          if (_debug) Padding(padding: const EdgeInsets.only(top: 6), child: _chip('${h.fps} FPS · slowest frame ${h.slowest} ms')),
        ]),
      );

  Widget _chip(String s, {double? bar}) => Container(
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
              child: FractionallySizedBox(widthFactor: bar.clamp(0, 1), child: Container(color: Color(bar < .25 ? 0xffff5252 : 0xffffa040))),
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

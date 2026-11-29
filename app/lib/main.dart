import 'dart:math' as math;
import 'package:flame/game.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'fishing.dart';
import 'game/art.dart';
import 'game/island_game.dart';
import 'game/map_view.dart';
import 'game/sound.dart';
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

class _IslandNightAppState extends State<IslandNightApp> {
  final Art _art = Art();
  final Sound _sound = Sound();
  Profile? _profile;
  IslandGame? _game; // none: on the title screen
  String _lastRun = '';

  @override
  void initState() {
    super.initState();
    _sound.load();
    Profile.load().then((p) {
      setState(() => _profile = p);
      p.sync();
    });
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
  }

  void _leave(IslandGame g) {
    final d = g.world.night, n = g.me.gems.values.fold(0, (a, b) => a + b);
    setState(() {
      _lastRun = g.world.over ? 'Last run: $d day${d == 1 ? '' : 's'} survived  ·  +$n 💎' : '';
      _game = null;
    });
  }

  @override
  Widget build(BuildContext context) => WidgetsApp(
        title: 'Island Night',
        color: const Color(0xff0d2a40),
        debugShowCheckedModeBanner: false,
        builder: (_, _) {
          final p = _profile, g = _game;
          if (p == null) return const ColoredBox(color: Color(0xff0d2a40));
          if (g == null) {
            return ListenableBuilder(
              listenable: p,
              builder: (_, _) => p.signedIn || p.guest
                  ? LobbyPage(key: ValueKey(p.email), profile: p, lastRun: _lastRun, onPlay: (c) => setState(() => _game = IslandGame(art: _art, sound: _sound, cls: c, profile: p)), onContinue: () => _continue(p))
                  : LoginPage(profile: p),
            );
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
  bool _debug = false, _map = false, _menu = false, _help = false;
  String _saved = '';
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
    g.save();
    _stick = _aimer = null; // a call or a swipe home must not leave you walking
    g.releaseAll();
  }

  void _endStick(PointerEvent e) {
    if (e.pointer != _stick) return;
    _stick = null;
    g.stickAt = g.stickTo = null;
  }

  void _letGo() {
    _stick = _aimer = null;
    g.releaseAll();
  }

  void _openMap(bool on) {
    _letGo();
    setState(() {
      _map = on;
      _knob = Offset.zero;
    });
  }

  /// The menu stops the game while it is open.
  void _openMenu(bool on) {
    _letGo();
    on ? g.pauseEngine() : g.resumeEngine();
    setState(() {
      _menu = on;
      _help = false;
      _saved = '';
    });
  }

  Widget _pause() => Sheet(title: 'Menu', onClose: () => _openMenu(false), children: [
        Btn('Resume', () => _openMenu(false), pad: const EdgeInsets.symmetric(vertical: 12)),
        const SizedBox(height: 10),
        if (g.profile != null) ...[
          Btn('💾 Save game', () {
            g.save();
            setState(() => _saved = g.world.over ? 'This run is over.' : 'Saved. Continue it from the first screen.');
          }, on: !g.world.over, pad: const EdgeInsets.symmetric(vertical: 12)),
          Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(_saved.isEmpty ? 'The game also saves by itself. A new game replaces the saved one, and a lost run is not kept.' : _saved, textAlign: TextAlign.center, style: bold.copyWith(fontSize: 13, fontWeight: FontWeight.w500))),
        ],
        Btn('🎮 Controls', () => setState(() => _help = !_help), pad: const EdgeInsets.symmetric(vertical: 12)),
        if (_help)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
                'Left side of the screen: drag to walk, push past the ring to run.\n'
                'ACT: chop, mine, pick, open, refuel, board a boat.\n'
                'ATTACK: hold to keep attacking, drag it to aim.\n'
                '🛠️: craft and build.\n'
                'Weapon button: tap to change weapon, hold to reload.\n'
                'Ability button: unlock it first, at the Ability Unlocker trader.\n'
                'Items next to ATTACK: tap to use one.\n'
                '🗺️ map, + and − zoom, 🔊 sound.',
                style: bold.copyWith(fontSize: 13, height: 1.5, fontWeight: FontWeight.w500)),
          ),
        const SizedBox(height: 10),
        Btn(g.profile == null ? 'Leave' : 'Save and leave', () {
          g.save();
          g.resumeEngine();
          widget.onLeave?.call();
        }, red: true, pad: const EdgeInsets.symmetric(vertical: 12)),
      ]);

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
            child: Text('ATTACK', style: bold.copyWith(fontSize: 18)),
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
            Text('GAME OVER', style: bold.copyWith(fontSize: 42, letterSpacing: 2, color: const Color(0xffff6b5e))),
            const SizedBox(height: 6),
            Text('You survived ${h.nights} day${h.nights == 1 ? '' : 's'}${h.best > 0 ? ' · best ${math.max(h.best, h.nights)}' : ''}', style: bold.copyWith(fontSize: 17)),
            const SizedBox(height: 16),
            Container(
              width: 340,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(color: const Color(0xff10243a), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xffffd000), width: 2)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('Creatures defeated', style: bold.copyWith(fontSize: 16)),
                const SizedBox(height: 8),
                if (kills.isEmpty) Text('Nothing this time.', style: bold.copyWith(color: const Color(0xb3ffffff))),
                for (final k in kills)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      Text('${k.key.emoji} ${k.key.title}', style: bold.copyWith(fontSize: 16)),
                      Text('× ${k.value}', style: bold.copyWith(fontSize: 16)),
                    ]),
                  ),
              ]),
            ),
            const SizedBox(height: 14),
            Text(
                h.gems.isEmpty
                    ? 'Level ${h.level}'
                    : '💎 ${h.gems.values.reduce((a, b) => a + b)} earned (${[
                        for (final e in h.gems.entries) '${e.value} ${const {'days': 'for days survived', 'kills': 'for kills', 'finds': 'found', 'chest': 'from chests', 'jackpot': 'from Jackpot'}[e.key]}'
                      ].join(', ')})\nLevel ${h.level}',
                textAlign: TextAlign.center,
                style: bold.copyWith(fontSize: 16)),
            const SizedBox(height: 18),
            GestureDetector(
              onTap: widget.onLeave,
              child: Container(
                width: 280,
                padding: const EdgeInsets.symmetric(vertical: 15),
                alignment: Alignment.center,
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xff3fd196), Color(0xff17835a)])),
                child: Text('Continue', style: bold.copyWith(fontSize: 20)),
              ),
            ),
          ]),
        ),
      ),
    );
  }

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
        top: size.height * .22,
        child: IgnorePointer(
          child: ValueListenableBuilder(valueListenable: g.hud, builder: (_, h, _) => Text(h.toast, textAlign: TextAlign.center, style: bold.copyWith(fontSize: 18))),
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
            builder: (_, h, _) => h.gun.isEmpty || h.placing != null ? const SizedBox.shrink() : _round(h.reloading ? 'reload' : h.gun, () => g.world.nextWeapon(g.me), on: !h.reloading, wide: 78, hold: () => g.world.reload(g.me))),
      ),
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
            child: ValueListenableBuilder(valueListenable: g.hud, builder: (_, h, _) => Text(h.act, style: bold.copyWith(fontSize: h.act.length > 5 ? 14 : 18))),
          ),
        ),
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
            _small(s.muted ? '🔇' : '🔊', () => setState(() => s.setMuted(!s.muted))),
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
      if (_map) MapView(world: g.world, me: g.me, explored: g.explored, onClose: () => _openMap(false)),
      ValueListenableBuilder(valueListenable: g.hud, builder: (_, h, _) => h.over == null ? const SizedBox.shrink() : _gameOver(h)),
    ]);
  }

  /// What you are carrying, empty places too: tap something to eat it, drink it or set it down. Upright: down the right-hand side.
  Widget _slots(Hud h, bool tall) {
    final n = math.max(h.slotCap, h.slots.length);
    Widget line(int from) {
      final l = [for (var i = from; i < math.min(n, from + 4); i++) _slot(i < h.slots.length ? h.slots[i] : null, i)];
      return tall ? Column(mainAxisSize: MainAxisSize.min, children: l) : Row(mainAxisSize: MainAxisSize.min, children: l);
    }

    final lines = [for (var i = (n - 1) ~/ 4 * 4; i >= 0; i -= 4) line(i)];
    return tall ? Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: lines) : Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: lines);
  }

  Widget _slot(DropKind? k, int i) => GestureDetector(
        onTap: k == null ? null : () => g.say(g.world.useSlot(g.me, i)),
        child: Container(
          width: 50,
          height: 50,
          margin: const EdgeInsets.only(left: 6, top: 6),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: Color(k == null ? 0x59000000 : 0x99000000), borderRadius: BorderRadius.circular(12), border: Border.all(color: Color(k == null ? 0x59ffffff : 0x99ffffff), width: 2)),
          child: k == null ? null : Text(k.emoji, style: bold.copyWith(fontSize: 24)),
        ),
      );

  Widget _round(String s, VoidCallback f, {bool on = true, double wide = 56, VoidCallback? hold}) => GestureDetector(
        onTap: f,
        onLongPress: hold,
        child: Container(
          width: wide,
          height: 56,
          alignment: Alignment.center,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(28), color: Color(on ? 0xb3512da8 : 0xb3333a44), border: Border.all(color: const Color(0x99ffffff), width: 3)),
          child: Text(s, style: bold.copyWith(fontSize: s.length > 4 ? 13 : 24)),
        ),
      );

  Widget _placing(Hud h, EdgeInsets pad) => Positioned(
        left: pad.left + 66,
        right: pad.right + 66,
        bottom: pad.bottom + 292,
        child: Column(children: [
          Text(h.problem ?? '${h.placing!.name}: press PLACE', textAlign: TextAlign.center, style: bold.copyWith(color: h.problem == null ? const Color(0xffb9f6ca) : const Color(0xffff8a80))),
          const SizedBox(height: 6),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            if (h.placing!.turns) ...[SizedBox(width: 120, child: Btn('Rotate', () => g.rot = (g.rot + 1) % 8)), const SizedBox(width: 10)],
            SizedBox(width: 120, child: Btn('Done', () => g.placing = null, red: true)),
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
            if (h.boat >= 0) _chip('⛵ ${(h.boat * 100).ceil()}%', bar: h.boat, col: const Color(0xff4fc3f7)),
            _chip([
              for (final k in DropKind.values)
                if (k.index < 3 || (h.bag[k] ?? 0) > 0 && k != DropKind.ammoP && k != DropKind.ammoR) '${k.emoji} ${h.bag[k] ?? 0}'
            ].join('   ')),
            _chip('⭐ ${h.level}${h.gems.isEmpty ? '' : '   💎 ${h.gems.values.reduce((a, b) => a + b)}'}${h.tea > 0 ? '   🍵 ${h.tea}s' : ''}'),
          ]),
          if (_debug) Padding(padding: const EdgeInsets.only(top: 6), child: _chip('${h.fps} FPS · slowest frame ${h.slowest} ms')),
        ]),
      );

  Widget _chip(String s, {double? bar, Color col = const Color(0xffffa040)}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: const Color(0x80000000), borderRadius: BorderRadius.circular(10)),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(s, style: bold),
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

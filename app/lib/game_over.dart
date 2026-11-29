// The end of a run: what you defeated counts up, then the diamonds, and they fly into your pool.
import 'dart:math' as math;
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'game/island_game.dart';
import 'ui.dart';

class GameOver extends StatefulWidget {
  const GameOver({super.key, required this.g, required this.onLeave});
  final IslandGame g;
  final VoidCallback? onLeave;

  @override
  State<GameOver> createState() => _GameOverState();
}

class _Row {
  _Row(this.emoji, this.name, this.note, this.n, this.ms, this.wait, this.gem);
  final String emoji, name, note;
  final int n, ms, wait; // wait: pause after it
  final bool gem;
}

class _GameOverState extends State<GameOver> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  late final int _days = math.max(0, widget.g.world.night - 1), _all = widget.g.me.gems.values.fold(0, (a, b) => a + b), _pool = widget.g.profile?.gems ?? _all;
  late final List<_Row> _rows = _list();
  final GlobalKey _from = GlobalKey(), _to = GlobalKey(), _box = GlobalKey();
  Duration _last = Duration.zero;
  double _t = -700; // ms into the current row
  int _at = 0, _shown = 0, _landed = 0;
  bool _fast = false, _flying = false;
  double _fly = 0;

  List<_Row> _list() {
    final g = widget.g, kills = g.world.kills.entries.where((e) => e.value > 0).toList()..sort((a, b) => b.value.compareTo(a.value)), m = g.me.gems;
    final finds = _all - (m['days'] ?? 0) - (m['kills'] ?? 0);
    return [
      for (final k in kills) _Row(k.key.emoji, k.key.title, '', k.value, 380 + math.min(500, k.value * 20), k == kills.last ? 620 : 120, false),
      _Row('🌙', 'Days survived', '$_days day${_days == 1 ? '' : 's'}', m['days'] ?? 0, 600, 180, true),
      if ((m['kills'] ?? 0) > 0) _Row('⚔️', 'Kill bonuses', '', m['kills']!, 600, 180, true),
      if (finds > 0) _Row('🧰', 'Chests & finds', '', finds, 600, 180, true),
      _Row('', 'Total', '', _all, 700, 500, true),
    ];
  }

  int get _flyers => math.min(14, math.max(3, _all));
  bool get _done => _flying && _fly > _flyers * 70 + 1500;

  @override
  void initState() {
    super.initState();
    _ticker.start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  int _count(int i) {
    if (i < _at) return _rows[i].n;
    final u = _clamp01(_t / _rows[i].ms);
    return (_rows[i].n * u * (2 - u)).round();
  }

  double _clamp01(double v) => v < 0 ? 0 : v > 1 ? 1 : v;

  void _tick(Duration now) {
    final dt = math.min(100, (now - _last).inMilliseconds) * (_fast ? 10.0 : 1.0);
    _last = now;
    setState(() {
      if (_flying) {
        _fly += dt;
        final n = ((_fly - 700) / 70).floor().clamp(0, _flyers);
        if (n > _landed) {
          _landed = n;
          widget.g.sound?.play('coin');
        }
        if (_done) _ticker.stop();
        return;
      }
      _t += dt;
      final r = _rows[_at], v = _t < 0 ? 0 : _count(_at);
      if (v != _shown) {
        _shown = v;
        if (v > 0) widget.g.sound?.play('coin');
      }
      if (_t < r.ms + r.wait) return;
      if (_at + 1 < _rows.length) {
        _at++;
        _t = 0;
        _shown = 0;
      } else {
        widget.g.sound?.play('levelup');
        _flying = true;
      }
    });
  }

  Widget _line(int i) {
    final r = _rows[i];
    if (i > _at || i == _at && _t < 0 && !_flying) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(children: [
        Expanded(
          child: Text.rich(TextSpan(children: [
            TextSpan(text: r.emoji.isEmpty ? r.name : '${r.emoji} ${r.name}'),
            if (r.note.isNotEmpty) TextSpan(text: ' (${r.note})', style: const TextStyle(color: Color(0xa6ffffff))),
          ]), style: bold.copyWith(fontSize: r.emoji.isEmpty ? 20 : 17)),
        ),
        Text(r.gem ? '💎 ${_count(i)}' : '× ${_count(i)}', key: r.emoji.isEmpty ? _from : null, style: bold.copyWith(fontSize: r.emoji.isEmpty ? 20 : 17)),
      ]),
    );
  }

  Widget _panel(Color edge, String title, List<Widget> children) => Container(
        width: 340,
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(color: const Color(0xff10243a), borderRadius: BorderRadius.circular(14), border: Border.all(color: edge, width: 2)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Text(title, style: bold.copyWith(fontSize: 16)), const SizedBox(height: 8), ...children]),
      );

  Offset? _where(GlobalKey k) {
    final b = k.currentContext?.findRenderObject() as RenderBox?, box = _box.currentContext?.findRenderObject() as RenderBox?;
    return b == null || box == null ? null : b.localToGlobal(b.size.center(Offset.zero), ancestor: box);
  }

  @override
  Widget build(BuildContext context) {
    final kills = _rows.indexWhere((r) => r.gem), from = _flying ? _where(_from) : null, to = _flying ? _where(_to) : null;
    final counted = _all * _clamp01((_fly - 700) / (_flyers * 70 + 700));
    return Listener(
      onPointerDown: (_) => _fast = true, // a tap speeds it up
      child: Stack(key: _box, fit: StackFit.expand, children: [
        Container(
          alignment: Alignment.center,
          decoration: const BoxDecoration(gradient: RadialGradient(center: Alignment(0, -.4), radius: 1.2, colors: [Color(0xf21b2f4a), Color(0xfa060d18)])),
          child: SafeArea(
            child: Column(children: [
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(18),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text('GAME OVER', style: bold.copyWith(fontSize: 42, letterSpacing: 2, color: const Color(0xffff6b5e))),
                      const SizedBox(height: 6),
                      Text('You survived $_days day${_days == 1 ? '' : 's'}', style: bold.copyWith(fontSize: 17)),
                      const SizedBox(height: 16),
                      _panel(const Color(0xffffd000), 'Creatures defeated', [
                        if (kills == 0) Text('Nothing this time.', style: bold.copyWith(color: const Color(0xb3ffffff))),
                        for (var i = 0; i < kills; i++) _line(i),
                      ]),
                      _panel(const Color(0xff7fe9ff), 'Gems earned', [
                        for (var i = kills; i < _rows.length - 1; i++) _line(i),
                        if (_at == _rows.length - 1) Container(height: 1, margin: const EdgeInsets.symmetric(vertical: 6), color: const Color(0x44ffffff)),
                        _line(_rows.length - 1),
                      ]),
                      Opacity(
                        opacity: _flying ? 1 : 0,
                        child: Text('Your gems: 💎 ${_pool - _all + counted.round()}', key: _to, style: bold.copyWith(fontSize: 21, color: const Color(0xff7fe9ff))),
                      ),
                    ]),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: GestureDetector(
                  onTap: widget.onLeave,
                  child: Container(
                    width: 280,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xff3fd196), Color(0xff17835a)])),
                    child: Text('Try again', style: bold.copyWith(fontSize: 20)),
                  ),
                ),
              ),
            ]),
          ),
        ),
        if (from != null && to != null)
          for (var i = 0; i < _flyers; i++)
            if (_fly > i * 70 && _fly < i * 70 + 700)
              () {
                final u = (_fly - i * 70) / 700, p = Offset.lerp(from, to, u * u)!;
                return Positioned(left: p.dx - 12 + math.sin(i * 2.4) * 15 * u, top: p.dy - 14, child: IgnorePointer(child: Opacity(opacity: 1 - .7 * u, child: Text('💎', style: bold.copyWith(fontSize: 22 * (1 - .4 * u))))));
              }(),
      ]),
    );
  }
}

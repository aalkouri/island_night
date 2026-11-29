// Reeling in a fish: keep the green zone on the fish until the bar is full (the fishing game of the website).
import 'dart:math' as math;
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'game/island_game.dart';
import 'sim/world.dart';
import 'ui.dart';

/// How hard each kind of fish is: size of the zone, how fast the fish swims, how long it keeps its mind, how fast the bar fills and empties.
const _hard = {1: (.34, .55, 1.6, .30, .10), 2: (.26, .95, 1.0, .24, .15), 3: (.19, 1.5, .65, .19, .20)};

class FishingView extends StatefulWidget {
  const FishingView({super.key, required this.g, required this.pool});
  final IslandGame g;
  final Pool pool;

  @override
  State<FishingView> createState() => FishingState();
}

class FishingState extends State<FishingView> with SingleTickerProviderStateMixin {
  final math.Random _r = math.Random();
  late final Ticker _ticker = createTicker(_tick);
  late final (double, double, double, double, double) _h = _hard[widget.pool.kind]!;
  late final double _zone = _h.$1 * (widget.g.me.gear.contains('rod') ? 1.25 : 1);
  Duration _last = Duration.zero;
  double _z = .3, _v = 0, fish = .5, _to = .5, _change = 0, done = .2, _t = 0;
  bool hold = false, _over = false;
  double get zoneAt => _z;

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

  void _end(bool ok) {
    if (_over) return;
    _over = true;
    _ticker.stop();
    widget.g.reeled(ok);
  }

  void _tick(Duration now) {
    final dt = math.min(.05, (now - _last).inMicroseconds / 1e6), g = widget.g;
    final (_, speed, change, fill, drain) = _h;
    _last = now;
    if (_over) return;
    if (g.me.down) return _end(false);
    if (g.world.tooFarToFish(g.me, widget.pool)) {
      _end(false);
      return g.notice('You walked away from the pool.');
    }
    setState(() {
      _t += dt;
      _v += (hold ? 2.4 : -2.0) * dt;
      _z += _v * dt;
      if (_z < _zone / 2 || _z > 1 - _zone / 2) {
        _z = _z.clamp(_zone / 2, 1 - _zone / 2);
        _v *= -.2;
      }
      if ((_change -= dt) <= 0) {
        _change = change * (.6 + .8 * _r.nextDouble());
        _to = .07 + .86 * _r.nextDouble();
      }
      fish += (_to - fish).clamp(-speed * dt, speed * dt);
      done += ((fish - _z).abs() < _zone / 2 + .02 ? fill : -drain) * dt;
    });
    if (done >= 1) return _end(true);
    if (done <= 0 || _t > 30) _end(false);
  }

  @override
  Widget build(BuildContext context) {
    const tall = 260.0;
    final k = widget.pool.kind, kind = [DropKind.fish1, DropKind.fish2, DropKind.fish3][k - 1], on = (fish - _z).abs() < _zone / 2 + .02;
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (_) => hold = true,
      onPointerUp: (_) => hold = false,
      onPointerCancel: (_) => hold = false,
      child: Container(
        color: const Color(0x40000000),
        alignment: const Alignment(0, .35),
        child: Container(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
          decoration: BoxDecoration(color: const Color(0xf210243a), borderRadius: BorderRadius.circular(16), border: Border.all(color: gold, width: 2)),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('${kind.emoji} ${kind.title}${k == 2 ? ' - tricky' : k == 3 ? ' - very hard!' : ''}', style: bold.copyWith(fontSize: 18)),
            const SizedBox(height: 10),
            Row(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 60,
                height: tall,
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xff3aa5c8), Color(0xff0d3a5c)])),
                child: Stack(children: [
                  Positioned(
                    left: 4,
                    right: 4,
                    bottom: (_z - _zone / 2) * tall,
                    height: _zone * tall,
                    child: Container(decoration: BoxDecoration(color: Color(on ? 0xcc66e08a : 0x994caf50), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xccffffff), width: 2))),
                  ),
                  Positioned(left: 0, right: 0, bottom: fish * tall - 18, child: Text(kind.emoji, textAlign: TextAlign.center, style: bold.copyWith(fontSize: 28))),
                ]),
              ),
              const SizedBox(width: 12),
              Container(
                width: 20,
                height: tall,
                alignment: Alignment.bottomCenter,
                decoration: BoxDecoration(color: const Color(0x66000000), borderRadius: BorderRadius.circular(8)),
                child: FractionallySizedBox(
                  heightFactor: done.clamp(0, 1),
                  child: Container(decoration: BoxDecoration(color: Color(on ? 0xffffd54f : 0xffff7043), borderRadius: BorderRadius.circular(8))),
                ),
              ),
            ]),
            const SizedBox(height: 10),
            Text('Hold anywhere to lift the green zone', style: bold.copyWith(fontSize: 13)),
            const SizedBox(height: 8),
            Btn('Let it go', () => _end(false), red: true, size: 13),
          ]),
        ),
      ),
    );
  }
}

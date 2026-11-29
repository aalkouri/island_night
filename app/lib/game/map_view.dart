// The map: a chart of the islands. Home and the near side of the others are known; the rest is under fog until you have been there.
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/widgets.dart';
import '../sim/shapes.dart';
import '../sim/world.dart';

const double mapCell = 250;

/// Which parts of the world have been seen.
class Explored {
  final Set<(int, int)> cells = {};
  final List<(double, double, double)> areas = []; // seen by satellite dishes: middle and radius

  bool has(double x, double y) => cells.contains(((x / mapCell).round(), (y / mapCell).round())) || areas.any((a) => hypot(x - a.$1, y - a.$2) < a.$3);

  void visit(double x, double y, [int n = 1]) {
    final cx = (x / mapCell).round(), cy = (y / mapCell).round();
    for (var i = -n; i <= n; i++) {
      for (var j = -n; j <= n; j++) {
        cells.add((cx + i, cy + j));
      }
    }
  }
}

/// The whole world in colour, drawn once in world units.
ui.Picture chart(List<Island> islands) {
  final rec = ui.PictureRecorder(), c = Canvas(rec);
  Path outline(Island s, double out) => Path()
    ..addPolygon([
      for (var i = 0; i < 160; i++)
        () {
          final a = i / 160 * tau, r = (identical(s, islands.first) ? drawnEdge(a, homeR) : edgeR(s, a)) + out;
          return Offset(s.x + math.cos(a) * r, s.y + math.sin(a) * r);
        }()
    ], true);
  for (final (i, s) in islands.indexed) {
    c.drawPath(outline(s, 40), Paint()..color = const Color(0xffc9b77a));
    c.save();
    c.clipPath(outline(s, -20));
    final big = Rect.fromCircle(center: Offset(s.x, s.y), radius: s.r * 3);
    if (i == 0) {
      c.drawRect(big, Paint()..color = const Color(0xff3f8040));
      final pts = <Offset>[];
      for (var k = 0; k <= 40; k++) {
        final a = snowA - math.pi / 4 + k / 40 * math.pi / 2;
        pts.add(Offset(math.cos(a) * s.r * 1.1, math.sin(a) * s.r * 1.1));
      }
      for (var k = 40; k >= 0; k--) {
        final a = snowA - math.pi / 4 + k / 40 * math.pi / 2;
        pts.add(Offset(math.cos(a) * snowIn(a), math.sin(a) * snowIn(a)));
      }
      c.drawPath(Path()..addPolygon(pts, true), Paint()..color = const Color(0xffeef4fa));
    } else {
      c.drawRect(big, Paint()..color = Color(s.b == 'f' ? 0xff3f8040 : s.b == 's' ? 0xffeef4fa : s.b == 'l' ? 0xff4a2a2e : 0xffdcb26e));
      final (ux, uy) = homeDir(s.x, s.y);
      c.save();
      c.translate(s.x, s.y);
      c.rotate(math.atan2(uy, ux)); // +x now points home
      if (s.b == 'm') c.drawRect(Rect.fromLTRB(-s.r * 3, -s.r * 3, s.r * 3, 0), Paint()..color = const Color(0xffeef4fa));
      c.drawRect(Rect.fromLTRB(forestCut * s.r, -s.r * 3, s.r * 3, s.r * 3), Paint()..color = const Color(0xff3f8040));
      c.restore();
    }
    c.restore();
  }
  return rec.endRecording();
}

class MapView extends StatefulWidget {
  const MapView({super.key, required this.world, required this.me, required this.explored, required this.onClose});
  final World world;
  final Player me;
  final Explored explored;
  final VoidCallback onClose;

  @override
  State<MapView> createState() => _MapViewState();
}

class _MapViewState extends State<MapView> with SingleTickerProviderStateMixin {
  late final AnimationController _t = AnimationController(vsync: this, duration: const Duration(seconds: 60))..repeat();
  late final ui.Picture _chart = chart(widget.world.islands);
  late final double _ext = () {
    var e = 1.0;
    for (final s in widget.world.islands) {
      e = math.max(e, math.max(s.x.abs(), s.y.abs()) + s.r * 1.2);
    }
    return e;
  }();
  double _z = 4, _z0 = 4;
  late double _cx = 0, _cy = 0; // starts on home
  Size _size = Size.zero;

  @override
  void initState() {
    super.initState();
    if (hypot(widget.me.x, widget.me.y) > homeR) {
      _cx = widget.me.x;
      _cy = widget.me.y;
    }
  }

  @override
  void dispose() {
    _t.dispose();
    _chart.dispose();
    super.dispose();
  }

  double get _scale => math.min(_size.width, _size.height) / 2 / _ext * _z;

  void _clamp() {
    final lim = _ext * (1 - 1 / math.max(1, _z));
    _cx = _cx.clamp(-lim, lim);
    _cy = _cy.clamp(-lim, lim);
  }

  void _zoom(double f) => setState(() {
        _z = (_z * f).clamp(1, 12);
        _clamp();
      });

  Widget _btn(String s, VoidCallback f) => GestureDetector(
        onTap: f,
        child: Container(
          margin: const EdgeInsets.all(5),
          width: 48,
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: const Color(0xcc22364a), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0x66ffffff))),
          child: Text(s, style: const TextStyle(color: Color(0xffffffff), fontSize: 24, fontWeight: FontWeight.w800, decoration: TextDecoration.none)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return ColoredBox(
      color: const Color(0xff0d1a28),
      child: LayoutBuilder(builder: (_, box) {
        _size = box.biggest;
        return Stack(fit: StackFit.expand, children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onScaleStart: (_) => _z0 = _z,
            onScaleUpdate: (d) => setState(() {
              _cx -= d.focalPointDelta.dx / _scale;
              _cy -= d.focalPointDelta.dy / _scale;
              if (d.pointerCount > 1) {
                final px = d.localFocalPoint.dx - _size.width / 2, py = d.localFocalPoint.dy - _size.height / 2, s0 = _scale; // the point between the fingers stays put
                _z = (_z0 * d.scale).clamp(1, 12);
                _cx += px / s0 - px / _scale;
                _cy += py / s0 - py / _scale;
              }
              _clamp();
            }),
            child: CustomPaint(painter: _MapPainter(_chart, widget.world, widget.me, widget.explored, _scale, _cx, _cy, _t)),
          ),
          Positioned(right: pad.right + 10, top: pad.top + 8, child: _btn('✕', widget.onClose)),
          Positioned(right: pad.right + 10, bottom: pad.bottom + 20, child: Column(children: [_btn('+', () {
            if (_z <= 1.01) {
              _cx = widget.me.x; // from the whole map it zooms in on you
              _cy = widget.me.y;
            }
            _zoom(1.5);
          }), _btn('−', () => _zoom(1 / 1.5))])),
          Positioned(
            left: pad.left + 16,
            bottom: pad.bottom + 22,
            right: 90,
            child: const IgnorePointer(
              child: Text('🔥 camp   ⛵ boat   🟡 you   ·  the fog clears as you explore', style: TextStyle(color: Color(0xe6ffffff), fontSize: 13, fontWeight: FontWeight.w700, decoration: TextDecoration.none, shadows: [Shadow(blurRadius: 3)])),
            ),
          ),
        ]);
      }),
    );
  }
}

class _MapPainter extends CustomPainter {
  _MapPainter(this.chart, this.world, this.me, this.seen, this.s, this.cx, this.cy, this.anim) : super(repaint: anim);
  final ui.Picture chart;
  final World world;
  final Player me;
  final Explored seen;
  final double s, cx, cy;
  final Animation<double> anim;

  @override
  void paint(Canvas c, Size size) {
    final t = anim.value * 60, full = Offset.zero & size;
    c.clipRect(full);
    for (var i = 0; i < 90; i++) {
      c.drawCircle(Offset((i * 97) % size.width, (i * 211 + 40) % size.height), 18.0 + (i % 7) * 6, Paint()..color = const Color(0x5912263a)); // cloud puffs
    }
    void world0() {
      c.translate(size.width / 2, size.height / 2);
      c.scale(s);
      c.translate(-cx, -cy);
    }

    c.saveLayer(full, Paint());
    c.drawRect(full, Paint()..color = const Color(0xff1b5f86));
    c.save();
    world0();
    c.drawPicture(chart);
    c.restore();
    c.saveLayer(full, Paint()..blendMode = BlendMode.dstIn); // keep only what has been seen
    c.save();
    world0();
    final white = Paint()..color = const Color(0xffffffff);
    c.drawCircle(Offset.zero, homeR + 160, white);
    for (final i in world.islands.skip(1)) {
      final (ux, uy) = homeDir(i.x, i.y);
      c.drawCircle(Offset(i.x + ux * i.r * .85, i.y + uy * i.r * .85), i.r * .42, white);
    }
    for (final (x, y, r) in seen.areas) {
      c.drawCircle(Offset(x, y), r, white);
    }
    c.drawPoints(ui.PointMode.points, [for (final (x, y) in seen.cells) Offset(x * mapCell, y * mapCell)], white
      ..strokeWidth = mapCell * 3.8
      ..strokeCap = StrokeCap.round);
    c.restore();
    c.restore();
    c.restore();

    Offset at(double x, double y) => Offset(size.width / 2 + (x - cx) * s, size.height / 2 + (y - cy) * s);
    void icon(String e, Offset o, double fs) {
      final p = TextPainter(textDirection: TextDirection.ltr, text: TextSpan(text: e, style: TextStyle(fontSize: fs)))..layout();
      p.paint(c, o - Offset(p.width / 2, p.height / 2));
      p.dispose();
    }

    for (final l in world.loot) {
      final d = traders[l.trader];
      if (d == null || !seen.has(l.tx, l.ty)) continue;
      final o = at(l.tx, l.ty);
      c.drawCircle(o, 22, Paint()..color = const Color(0xe60b1a2a));
      c.drawCircle(o, 22, Paint()..style = PaintingStyle.stroke..strokeWidth = 3..color = const Color(0xffffd000));
      icon(d.emoji, o, 25);
    }
    for (final b in world.boats) {
      final o = at(b.x, b.y);
      c.drawCircle(o, 14, Paint()..color = const Color(0xe60b1a2a));
      c.drawCircle(o, 14, Paint()..style = PaintingStyle.stroke..strokeWidth = 2.5..color = Color(me.boat == b ? 0xffffd000 : 0xff4fc3f7));
      icon(b.kind.emoji, o, 16);
    }
    for (final s in world.structs) {
      if (s.kind == StructKind.dish) icon('📡', at(s.x, s.y), 20);
    }
    for (final fire in world.fires) {
      final f = at(fire.x, fire.y), k = (fire.fuel / fuelMax(fire.lvl)).clamp(0.0, 1.0);
      icon('🔥', f, 20);
      c.drawRect(Rect.fromLTWH(f.dx - 18.5, f.dy + 13.5, 37, 9), Paint()..color = const Color(0xcc000000));
      c.drawRect(Rect.fromLTWH(f.dx - 17, f.dy + 15, 34 * k, 6), Paint()..color = Color(k > .5 ? 0xffffb74d : k > .2 ? 0xffff8f00 : 0xffe53935));
    }
    for (final p in world.players) {
      final o = at(p.x, p.y);
      if (p != me) {
        c.drawCircle(o, 5, Paint()..color = const Color(0xff4fc3f7));
        continue;
      }
      for (var i = 0; i < 2; i++) {
        final ph = (t * .9 + i * .5) % 1;
        c.drawCircle(o, 8 + ph * 26, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3 * (1 - ph) + .5
          ..color = Color.fromRGBO(255, 235, 59, .9 * (1 - ph)));
      }
      final r = 8.5 * (1 + .22 * math.sin(t * 5).abs());
      c.drawCircle(o, r + 2, Paint()..color = const Color(0xff000000));
      c.drawCircle(o, r, Paint()..color = const Color(0xffffeb3b));
      c.drawCircle(o, 3, Paint()..color = const Color(0xffffffff));
    }
  }

  @override
  bool shouldRepaint(_MapPainter o) => true;
}

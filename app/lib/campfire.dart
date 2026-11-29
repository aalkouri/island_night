// The start screen's forest. The painted fire sways and flickers, lights up what is around it and throws sparks.
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

final _identity = Float64List.fromList([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]);

/// Where the fire is in a picture, as parts of its width and height.
typedef _Fire = ({String asset, double x, double half, double top, double base});
const _Fire _tall = (asset: 'assets/ui/bg_tall.webp', x: .504, half: .125, top: .70, base: .905), _wide = (asset: 'assets/ui/bg.webp', x: .502, half: .045, top: .72, base: .875);

class CampfireBackground extends StatefulWidget {
  const CampfireBackground({super.key, required this.child});
  final Widget child;

  /// How much to leave free above the credit, so that the fire can be seen (nothing while typing, or on a small screen).
  static double room(Size s, double keyboard) => keyboard > 0 || s.height < 620 ? 0 : s.height * .205;

  @override
  State<CampfireBackground> createState() => _CampfireBackgroundState();
}

class _CampfireBackgroundState extends State<CampfireBackground> with SingleTickerProviderStateMixin {
  final ValueNotifier<double> _t = ValueNotifier(0);
  late final Ticker _ticker = createTicker((d) => _t.value = d.inMicroseconds / 1e6);
  late final ImageStreamListener _listener = ImageStreamListener((i, _) {
    final old = _im;
    if (mounted) {
      setState(() => _im = i.image.clone());
      old?.dispose();
    }
    i.dispose();
  });
  ImageStream? _stream;
  ui.Image? _im;
  _Fire _fire = _tall;

  @override
  void initState() {
    super.initState();
    _ticker.start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _fire = MediaQuery.sizeOf(context).aspectRatio < 1 ? _tall : _wide;
    final s = AssetImage(_fire.asset).resolve(createLocalImageConfiguration(context));
    if (s.key == _stream?.key) return;
    _stream?.removeListener(_listener);
    _stream = s..addListener(_listener);
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _im?.dispose();
    _ticker.dispose();
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        const ColoredBox(color: Color(0xff0b1a2a)),
        if (_im != null) RepaintBoundary(child: CustomPaint(painter: _Painter(_im!, _fire, _t))),
        widget.child,
      ]);
}

class _Painter extends CustomPainter {
  _Painter(this.im, this.fire, this.time) : super(repaint: time);
  final ui.Image im;
  final _Fire fire;
  final ValueNotifier<double> time;

  @override
  void paint(Canvas c, Size s) {
    final t = time.value, k = math.max(s.width / im.width, s.height / im.height), w = im.width * k, h = im.height * k;
    final ox = (s.width - w) / 2, oy = s.height - h;
    c.clipRect(Offset.zero & s);
    c.drawImageRect(im, Rect.fromLTWH(0, 0, im.width * 1.0, im.height * 1.0), Rect.fromLTWH(ox, oy, w, h), Paint()..filterQuality = FilterQuality.medium);

    // the flames, on a net that moves more the higher up, and not at all at its edges
    const nx = 12, ny = 16;
    final x0 = fire.x - fire.half, y0 = fire.top, dw = fire.half * 2, dh = fire.base - fire.top, size = dw * w;
    final at = <Offset>[], tex = <Offset>[], idx = <int>[];
    for (var j = 0; j <= ny; j++) {
      for (var i = 0; i <= nx; i++) {
        final u = i / nx, v = j / ny, up = 1 - v; // up: 0 at the logs, 1 at the top
        final m = math.pow(math.sin(math.pi * u), 1.3) * math.sin(math.pi * math.min(1, up * .9 + .05)) * _smooth(up / .25) * _smooth(v / .12);
        final dx = (math.sin(t * 6.3 - up * 7) * .6 + math.sin(t * 11.7 - up * 12 + 1) * .4) * .075 * size * m;
        final dy = (math.sin(t * 8.1 + u * 5) * .5 + math.sin(t * 13.3 - u * 8 + 2) * .5) * .075 * size * m;
        at.add(Offset(ox + (x0 + u * dw) * w + dx, oy + (y0 + v * dh) * h + dy));
        tex.add(Offset((x0 + u * dw) * im.width, (y0 + v * dh) * im.height));
        if (i < nx && j < ny) {
          final a = j * (nx + 1) + i;
          idx.addAll([a, a + 1, a + nx + 1, a + 1, a + nx + 2, a + nx + 1]);
        }
      }
    }
    c.drawVertices(
      ui.Vertices(ui.VertexMode.triangles, at, textureCoordinates: tex, indices: idx),
      BlendMode.src,
      Paint()
        ..shader = ui.ImageShader(im, TileMode.clamp, TileMode.clamp, _identity, filterQuality: FilterQuality.medium),
    );

    // what it lights up
    final o = Offset(ox + fire.x * w, oy + (fire.top + dh * .68) * h), f = .5 + .22 * math.sin(t * 5.1) + .16 * math.sin(t * 8.7 + 1) + .12 * math.sin(t * 13.9 + 2);
    void glow(double r, double a, Color col) => c.drawCircle(o, r, Paint()
      ..blendMode = BlendMode.plus
      ..shader = ui.Gradient.radial(o, r, [col.withValues(alpha: a), col.withValues(alpha: a * .35), col.withValues(alpha: 0)], const [0, .4, 1]));
    glow(size * (2.1 + .12 * f), .16 + .12 * f, const Color(0xffff7a1e));
    glow(size * (.75 + .1 * f), .16 + .2 * f, const Color(0xffffb040));

    // sparks
    for (var i = 0; i < 26; i++) {
      final life = 1.8 + (i * 37 % 17) / 8, u = (t / life + i * .377) % 1, n = (t / life + i * .377).floor() * 7 + i;
      final sx = (math.sin(n * 12.9898) * 43758.5453) % 1 - .5;
      final p = Offset(o.dx + sx * size * .35 + math.sin(t * 2 + i) * size * .1 * u + sx * size * .7 * u, o.dy - size * (.1 + u * 1.5));
      c.drawCircle(p, size * .007 * (1.2 - u) + .3, Paint()
        ..blendMode = BlendMode.plus
        ..color = Color.lerp(const Color(0xffffd98a), const Color(0xffff5a1e), u)!.withValues(alpha: math.min(1, u * 8) * (1 - u)));
    }
  }

  double _smooth(double v) {
    final u = v.clamp(0.0, 1.0);
    return u * u * (3 - 2 * u);
  }

  @override
  bool shouldRepaint(_Painter o) => o.im != im || o.fire != fire;
}

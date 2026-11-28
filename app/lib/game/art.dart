// Pictures: the sprites shared with the website, plus the few textures drawn in code (ground tiles, glow, pickups).
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import '../sim/shapes.dart';
import '../sim/world.dart';

class Art {
  final Map<String, ui.Image> spr = {};
  late ui.Image trap, glow, shadow, ring, grass, sand, snow, tuft, flower, pebble, flame;
  late Map<DropKind, ui.Image> drops;
  late ui.FragmentProgram water, light;

  static final names = ['tree', 'pine', 'rock', 'gold_ore', 'berry_bush', 'campfire', 'axe', 'pick', 'sword', 'spear', 'bench', 'chest', 'pot', 'smelter', 'spike_trap', 'wall', 'rock_wall', 'metal_wall', 'gate', 'steak',
    for (final n in ['alien', 'spitter', 'brute', 'charger', 'villager', 'wolf', 'boar', 'rabbit', 'penguin']) ...['${n}_front', '${n}_side', '${n}_back'],
  ];
  bool _loaded = false;

  Future<void> _sprite(String n) async {
    if (spr[n] != null) return;
    final d = await rootBundle.load('assets/sprites/$n.webp');
    final codec = await ui.instantiateImageCodec(d.buffer.asUint8List(d.offsetInBytes, d.lengthInBytes));
    spr[n] = (await codec.getNextFrame()).image;
  }

  /// A class's pictures are only read when someone plays it.
  Future<void> loadClass(String id) async {
    for (final v in const ['front', 'side', 'back']) {
      await _sprite('cls_${id}_$v');
    }
  }

  Future<void> load() async {
    if (_loaded) return;
    for (final n in names) {
      await _sprite(n);
    }
    water = await ui.FragmentProgram.fromAsset('shaders/water.frag');
    light = await ui.FragmentProgram.fromAsset('shaders/light.frag');
    const w = Color(0xffffffff);
    glow = await _radial(128, [w, w.withValues(alpha: .4), w.withValues(alpha: 0)], [0, .35, 1]);
    const k = Color(0xff000000);
    shadow = await _radial(64, [k.withValues(alpha: .55), k.withValues(alpha: .3), k.withValues(alpha: 0)], [0, .6, 1]);
    ring = await _radial(256, [w.withValues(alpha: 0), w.withValues(alpha: 0), w.withValues(alpha: .55), w.withValues(alpha: 0)], [0, .86, .96, 1]);
    grass = await _noise(0xff3d7a3a, [0xff4a9244, 0xff2f6a30, 0xff52a04a, 0xff357233], [0xff6cbb5d, 0xff2a5e2b, 0xff8fd070], 1);
    sand = await _noise(0xffdccb90, [0xffe8d9a2, 0xffcdb97c, 0xffd5c284], [0xfff0e4b4, 0xffbfa96c], 2);
    snow = await _noise(0xffe6eef5, [0xfff4f8fc, 0xffd9e4ee, 0xffedf3f8], [0xffffffff, 0xffc9d8e6], 3);
    tuft = await _draw(20, 18, (c) {
      for (final (x, lean, col) in [(5.0, -3.0, 0xff3f8a3c), (10.0, 0.0, 0xff6cbb5d), (15.0, 3.0, 0xff4a9a44)]) {
        c.drawPath(Path()..moveTo(x - 2, 17)..quadraticBezierTo(x, 9, x + lean, 1)..quadraticBezierTo(x + 2, 10, x + 2, 17)..close(), Paint()..color = Color(col));
      }
    });
    flower = await _draw(16, 18, (c) {
      c.drawRect(const Rect.fromLTWH(7, 8, 2, 10), Paint()..color = const Color(0xff3f8a3c));
      for (var i = 0; i < 5; i++) {
        final a = i / 5 * tau;
        c.drawCircle(Offset(8 + math.cos(a) * 3.6, 6 + math.sin(a) * 3.6), 2.8, Paint()..color = w);
      }
      c.drawCircle(const Offset(8, 6), 2.2, Paint()..color = const Color(0xffffc94d));
    });
    pebble = await _draw(16, 12, (c) {
      c.drawOval(const Rect.fromLTWH(1, 4, 14, 8), Paint()..color = const Color(0xff757b83));
      c.drawOval(const Rect.fromLTWH(2, 3, 11, 6), Paint()..color = const Color(0xffa4abb3));
    });
    flame = await _draw(64, 96, (c) {
      Path p(double k) => Path()
        ..moveTo(32, 96 - 90 * k)
        ..cubicTo(40 + 10 * k, 50, 32 + 28 * k, 62, 32 + 20 * k, 82)
        ..cubicTo(32 + 12 * k, 94, 32 - 12 * k, 94, 32 - 20 * k, 82)
        ..cubicTo(32 - 28 * k, 62, 26 - 6 * k, 56, 32, 96 - 90 * k);
      c.drawPath(p(1), Paint()..color = const Color(0xb3ff5a14)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
      c.drawPath(p(.75), Paint()..color = const Color(0xccff9a2a)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5));
      c.drawPath(p(.45), Paint()..color = const Color(0xe6ffe08a)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5));
    });
    trap = await _draw(40, 30, (c) {
      c.drawOval(const Rect.fromLTWH(2, 4, 36, 22), Paint()..color = const Color(0xff4a4f57));
      c.drawOval(const Rect.fromLTWH(6, 7, 28, 16), Paint()..color = const Color(0xff2b2f35));
      for (var i = 0; i < 12; i++) {
        final a = i / 12 * tau, x = 20 + math.cos(a) * 16, y = 15 + math.sin(a) * 9.5;
        c.drawPath(Path()..addPolygon([Offset(x - 2.5, y + 1), Offset(x + (20 - x) * .15, y - 6), Offset(x + 2.5, y + 1)], true), Paint()..color = const Color(0xffc3cad2));
      }
      c.drawCircle(const Offset(20, 15), 4, Paint()..color = const Color(0xffd4a017));
    });
    drops = {
      DropKind.scrap: await _draw(26, 22, (c) {
        c.drawPath(Path()..addPolygon(const [Offset(3, 14), Offset(8, 4), Offset(17, 3), Offset(23, 10), Offset(19, 19), Offset(8, 20)], true), Paint()..color = const Color(0xff6f8796));
        c.drawPath(Path()..addPolygon(const [Offset(8, 4), Offset(17, 3), Offset(20, 9), Offset(10, 11)], true), Paint()..color = const Color(0xffbcd0dc));
        c.drawCircle(const Offset(14, 14), 3, Paint()..color = const Color(0xff3c4a54));
      }),
      DropKind.juice: await _cup(0xffc2185b, 0xffff6f9f),
      DropKind.tea: await _cup(0xff7b5a2e, 0xff9bd06a),
      DropKind.steak: await _draw(32, 26, (c) => c.drawImageRect(spr['steak']!, Rect.fromLTWH(0, 0, spr['steak']!.width * 1.0, spr['steak']!.height * 1.0), const Rect.fromLTWH(0, 0, 32, 26), Paint()..filterQuality = FilterQuality.medium)),
      DropKind.trap: trap,
      DropKind.wood: await _draw(32, 20, (c) {
        c.drawRRect(RRect.fromLTRBR(2, 4, 30, 16, const Radius.circular(6)), Paint()..color = const Color(0xff6b4423));
        c.drawRRect(RRect.fromLTRBR(3, 5, 28, 9, const Radius.circular(3)), Paint()..color = const Color(0xff8a5a30));
        c.drawOval(const Rect.fromLTWH(24, 4, 7, 12), Paint()..color = const Color(0xffd9ad74));
        c.drawOval(const Rect.fromLTWH(26, 7, 3, 6), Paint()..color = const Color(0xffa87a45));
      }),
      DropKind.stone: await _draw(28, 24, (c) {
        c.drawPath(Path()..addPolygon(const [Offset(3, 18), Offset(6, 7), Offset(15, 2), Offset(25, 9), Offset(24, 20), Offset(10, 22)], true), Paint()..color = const Color(0xff6b7078));
        c.drawPath(Path()..addPolygon(const [Offset(6, 7), Offset(15, 2), Offset(25, 9), Offset(14, 13)], true), Paint()..color = const Color(0xffa9b0b9));
      }),
      DropKind.gold: await _draw(28, 24, (c) {
        c.drawPath(Path()..addPolygon(const [Offset(3, 18), Offset(6, 7), Offset(15, 2), Offset(25, 9), Offset(24, 20), Offset(10, 22)], true), Paint()..color = const Color(0xffb8860b));
        c.drawPath(Path()..addPolygon(const [Offset(6, 7), Offset(15, 2), Offset(25, 9), Offset(14, 13)], true), Paint()..color = const Color(0xffffe082));
      }),
      DropKind.food: await _draw(22, 24, (c) {
        c.drawPath(Path()..moveTo(3, 9)..quadraticBezierTo(2, 18, 11, 23)..quadraticBezierTo(20, 18, 19, 9)..quadraticBezierTo(11, 3, 3, 9)..close(), Paint()..color = const Color(0xffe53935));
        c.drawPath(Path()..addPolygon(const [Offset(4, 7), Offset(11, 2), Offset(18, 7), Offset(11, 10)], true), Paint()..color = const Color(0xff43a047));
        for (final o in const [Offset(8, 13), Offset(14, 13), Offset(11, 18)]) {
          c.drawCircle(o, 1, Paint()..color = const Color(0xffffe082));
        }
      }),
      DropKind.meat: await _draw(28, 22, (c) {
        c.drawOval(const Rect.fromLTWH(2, 3, 24, 17), Paint()..color = const Color(0xff9c2f2f));
        c.drawOval(const Rect.fromLTWH(4, 3, 20, 13), Paint()..color = const Color(0xffd65a52));
        c.drawOval(const Rect.fromLTWH(8, 6, 8, 5), Paint()..color = const Color(0xfff6dcc8));
      }),
      DropKind.pelt: await _draw(30, 26, (c) {
        c.drawPath(Path()..addPolygon(const [Offset(4, 3), Offset(11, 6), Offset(19, 6), Offset(26, 3), Offset(24, 12), Offset(28, 22), Offset(20, 19), Offset(15, 25), Offset(10, 19), Offset(2, 22), Offset(6, 12)], true), Paint()..color = const Color(0xff7d8791));
        c.drawOval(const Rect.fromLTWH(9, 8, 12, 11), Paint()..color = const Color(0xffa9b3bd));
      }),
      DropKind.foot: await _draw(16, 26, (c) {
        c.drawRRect(RRect.fromLTRBR(4, 2, 12, 22, const Radius.circular(4)), Paint()..color = const Color(0xffe6d3b8));
        c.drawOval(const Rect.fromLTWH(2, 15, 12, 10), Paint()..color = const Color(0xfff6e9d4));
        c.drawRect(const Rect.fromLTWH(4, 2, 8, 4), Paint()..color = const Color(0xffd4a017));
      }),
      DropKind.diamond: await _draw(24, 24, (c) {
        c.drawPath(Path()..addPolygon(const [Offset(6, 3), Offset(18, 3), Offset(23, 9), Offset(12, 22), Offset(1, 9)], true), Paint()..color = const Color(0xff3fc6ee));
        c.drawPath(Path()..addPolygon(const [Offset(6, 3), Offset(18, 3), Offset(16, 9), Offset(8, 9)], true), Paint()..color = const Color(0xffc4f2ff));
      }),
    };
    _loaded = true;
  }

  static Future<ui.Image> _cup(int body, int top) => _draw(22, 24, (c) {
        c.drawPath(Path()..addPolygon(const [Offset(3, 5), Offset(19, 5), Offset(17, 22), Offset(5, 22)], true), Paint()..color = Color(body));
        c.drawOval(const Rect.fromLTWH(3, 2, 16, 7), Paint()..color = Color(top));
        c.drawLine(const Offset(13, 5), const Offset(17, 0), Paint()..color = const Color(0xffffffff)..strokeWidth = 2);
      });

  static Future<ui.Image> _draw(int w, int h, void Function(Canvas) f) async {
    final rec = ui.PictureRecorder(), c = Canvas(rec);
    c.scale(2); // twice the size it is shown at, so it stays sharp
    f(c);
    return rec.endRecording().toImage(w * 2, h * 2);
  }

  static Future<ui.Image> _radial(int size, List<Color> cols, List<double> stops) {
    final rec = ui.PictureRecorder(), c = Canvas(rec), h = size / 2;
    c.drawRect(Rect.fromLTWH(0, 0, size * 1.0, size * 1.0), Paint()..shader = ui.Gradient.radial(Offset(h, h), h, cols, stops));
    return rec.endRecording().toImage(size, size);
  }

  /// A 256 px ground tile that repeats without seams (noiseTile in game.js).
  static Future<ui.Image> _noise(int base, List<int> cols, List<int> blades, int seed) {
    final rnd = mulberry(seed * 7919), rec = ui.PictureRecorder(), c = Canvas(rec);
    c.drawRect(const Rect.fromLTWH(0, 0, 256, 256), Paint()..color = Color(base));
    for (var i = 0; i < 700; i++) {
      final x = rnd() * 256, y = rnd() * 256, r = 6 + rnd() * 18, p = Paint()..color = Color(cols[i % cols.length]).withValues(alpha: .28);
      for (final dx in const [-256.0, 0.0, 256.0]) {
        for (final dy in const [-256.0, 0.0, 256.0]) {
          if (x + dx + r < 0 || x + dx - r > 256 || y + dy + r < 0 || y + dy - r > 256) continue;
          c.drawCircle(Offset(x + dx, y + dy), r, p);
        }
      }
    }
    for (var i = 0; i < 1100; i++) {
      final x = rnd() * 256, y = rnd() * 256, h = 3 + rnd() * 4;
      c.drawLine(Offset(x, y), Offset(x + rnd() * 4 - 2, y - h), Paint()..color = Color(blades[i % blades.length]).withValues(alpha: .5)..strokeWidth = 1.2);
    }
    return rec.endRecording().toImage(256, 256);
  }

  static ui.ImageShader tile(ui.Image i) => ui.ImageShader(i, TileMode.repeated, TileMode.repeated, Float64List.fromList([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]), filterQuality: FilterQuality.low);
}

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
  late List<ui.Image> chests; // small, silver, golden: each closed and open
  late ui.Image trap, glow, shadow, ring, grass, sand, snow, basalt, tuft, flower, pebble, flame;
  late Map<DropKind, ui.Image> drops;
  late Map<String, ui.Image> things; // around loot spots, in villages and in cabins (a cabin's furniture: 0 closed, 1 opened)
  late ui.FragmentProgram water, light;

  static final names = ['tree', 'pine', 'rock', 'gold_ore', 'berry_bush', 'campfire', 'axe', 'pick', 'sword', 'spear', 'bench', 'chest', 'pot', 'smelter', 'spike_trap', 'turret_base', 'gas', 'dish', 'wall', 'rock_wall', 'metal_wall', 'gate', 'rock_gate', 'metal_gate', 'steak', 'boat', 'boat_hull', 'oar0', 'oar1', 'sloop', 'galleon', for (final b in ['boat', 'sloop', 'galleon']) ...['${b}_front', '${b}_back'], 'cactus', 'pistol', 'rifle', 'scorpion', 'salamander', 'vulture',
    for (final n in ['alien', 'spitter', 'brute', 'charger', 'villager', 'wolf', 'boar', 'rabbit', 'penguin', 'survivor', 'alpha_wolf', 'bear', 'mammoth', 'golem', 'imp', 'mage', 'zealot']) ...['${n}_front', '${n}_side', '${n}_back'],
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
    basalt = await _noise(0xff2a2226, [0xff352b2f, 0xff201a1d, 0xff3b3034, 0xff2e2428], [0xffff6a1a, 0xff5a4046, 0xffc0451a], 4);
    chests = [
      for (final (body, lid, band) in const [(0xff8a5a2b, 0xffa8733a, 0xff4a2f14), (0xff9aa3ad, 0xffc3cad2, 0xff5a626b), (0xffe0b020, 0xfff5cf4a, 0xffa67c00)])
        for (final open in const [false, true]) await _chest(body, lid, band, open),
    ];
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
    things = await _things();
    spr['turret_gun'] = await _draw(174, 96, (c) => _turretHead(c, false));
    spr['turret_flame'] = await _draw(174, 96, (c) => _turretHead(c, true));
    drops = {
      DropKind.scrap: await _draw(26, 22, (c) {
        c.drawPath(Path()..addPolygon(const [Offset(3, 14), Offset(8, 4), Offset(17, 3), Offset(23, 10), Offset(19, 19), Offset(8, 20)], true), Paint()..color = const Color(0xff6f8796));
        c.drawPath(Path()..addPolygon(const [Offset(8, 4), Offset(17, 3), Offset(20, 9), Offset(10, 11)], true), Paint()..color = const Color(0xffbcd0dc));
        c.drawCircle(const Offset(14, 14), 3, Paint()..color = const Color(0xff3c4a54));
      }),
      DropKind.juice: await _cup(0xffc2185b, 0xffff6f9f),
      DropKind.tea: await _cup(0xff7b5a2e, 0xff9bd06a),
      DropKind.steak: await _small('steak', 32, 26),
      DropKind.boat: await _small('boat', 48, 32),
      DropKind.sloop: await _small('sloop', 48, 53),
      DropKind.galleon: await _small('galleon', 52, 57),
      DropKind.gas: await _small('gas', 28, 34),
      DropKind.campfire: await _small('campfire', 44, 34),
      DropKind.fish1: await _fish(0xff5aa9d6, 0xffa9dcf5),
      DropKind.fish2: await _fish(0xff9a63d6, 0xffffb347),
      DropKind.fish3: await _fish(0xffe0a020, 0xfffff0a0),
      DropKind.fishc: await _dish(0xffd98a3a, 0xfff2c078),
      DropKind.fishr: await _dish(0xffb5462e, 0xffffb08a),
      DropKind.fishl: await _dish(0xffffc83a, 0xfffff0a0),
      DropKind.ammoP: await _rounds(0xffd8a13a),
      DropKind.ammoR: await _rounds(0xff6f9fd8),
      DropKind.apelt: await _pelt(0xffd8dde2, 0xffffffff),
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
      DropKind.pelt: await _pelt(0xff7d8791, 0xffa9b3bd),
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

  Future<ui.Image> _small(String n, int w, int h) =>
      _draw(w, h, (c) => c.drawImageRect(spr[n]!, Rect.fromLTWH(0, 0, spr[n]!.width * 1.0, spr[n]!.height * 1.0), Rect.fromLTWH(0, 0, w * 1.0, h * 1.0), Paint()..filterQuality = FilterQuality.medium));

  /// The part of a turret that turns, seen from the side, pointing right.
  static void _turretHead(Canvas c, bool flame) {
    const ink = Color(0xff1d1a1c);
    void part(Path p, int col, [int? light]) {
      final b = p.getBounds();
      c.drawPath(p, Paint()..shader = ui.Gradient.linear(b.topCenter, b.bottomCenter, [Color(light ?? col), Color(col)]));
      c.drawPath(p, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeJoin = StrokeJoin.round
        ..color = ink);
    }

    Path box(double l, double t, double r, double b, double rad) => Path()..addRRect(RRect.fromLTRBR(l, t, r, b, Radius.circular(rad)));
    if (flame) {
      part(box(6, 8, 78, 36, 14), 0xffa3231c, 0xffe8584a); // the canister
      part(box(30, 5, 38, 39, 3), 0xff5c5f63, 0xff9aa0a6);
      part(box(100, 40, 146, 60, 5), 0xff6b3f1f, 0xffc98a4e);
      part(Path()..addPolygon(const [Offset(140, 40), Offset(168, 28), Offset(168, 72), Offset(140, 60)], true), 0xff26282b, 0xff585d63);
      part(Path()..moveTo(72, 22)..quadraticBezierTo(112, 14, 114, 42)..lineTo(104, 42)..quadraticBezierTo(102, 28, 72, 32)..close(), 0xff8f5527, 0xffd79a5b);
    } else {
      part(box(96, 32, 168, 44, 4), 0xff2b2f34, 0xff6a7078);
      part(box(96, 54, 168, 66, 4), 0xff2b2f34, 0xff6a7078);
      part(box(152, 29, 169, 69, 5), 0xff24272b, 0xff4d535a);
      part(Path()..addOval(const Rect.fromLTRB(20, 52, 72, 93)), 0xff4a3a24, 0xff8a7043); // the drum of rounds
      c.drawCircle(const Offset(46, 73), 7, Paint()..color = ink);
    }
    part(box(26, 30, 108, 70, 9), 0xff59646e, 0xffaab6c0);
    for (final o in const [Offset(36, 40), Offset(36, 60), Offset(98, 40), Offset(98, 60)]) {
      c.drawCircle(o, 3.2, Paint()..color = ink);
    }
    c.drawLine(const Offset(44, 37), const Offset(86, 37), Paint()
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..color = const Color(0x66ffffff));
    c.drawCircle(const Offset(68, 51), 10, Paint()..color = ink);
    c.drawCircle(const Offset(68, 51), 7, Paint()..color = Color(flame ? 0xffff6a2a : 0xffffc04a));
    c.drawCircle(const Offset(65.5, 48.5), 2.4, Paint()..color = const Color(0xccffffff));
  }

  static Future<ui.Image> _pelt(int dark, int light) => _draw(30, 26, (c) {
        c.drawPath(Path()..addPolygon(const [Offset(4, 3), Offset(11, 6), Offset(19, 6), Offset(26, 3), Offset(24, 12), Offset(28, 22), Offset(20, 19), Offset(15, 25), Offset(10, 19), Offset(2, 22), Offset(6, 12)], true), Paint()..color = Color(dark));
        c.drawOval(const Rect.fromLTWH(9, 8, 12, 11), Paint()..color = Color(light));
      });

  static Future<ui.Image> _fish(int body, int belly) => _draw(34, 20, (c) {
        c.drawPath(Path()..addPolygon(const [Offset(10, 10), Offset(1, 3), Offset(1, 17)], true), Paint()..color = Color(body));
        c.drawOval(const Rect.fromLTWH(7, 2, 25, 16), Paint()..color = Color(body));
        c.drawOval(const Rect.fromLTWH(11, 9, 18, 8), Paint()..color = Color(belly));
        c.drawCircle(const Offset(27, 8), 2, Paint()..color = const Color(0xff101820));
      });

  static Future<ui.Image> _dish(int food, int light) => _draw(36, 24, (c) {
        c.drawOval(const Rect.fromLTWH(1, 6, 34, 17), Paint()..color = const Color(0xffb8bec5));
        c.drawOval(const Rect.fromLTWH(3, 5, 30, 14), Paint()..color = const Color(0xfff2f4f6));
        c.drawOval(const Rect.fromLTWH(8, 3, 20, 12), Paint()..color = Color(food));
        c.drawOval(const Rect.fromLTWH(11, 4, 11, 5), Paint()..color = Color(light));
      });

  static Future<ui.Image> _rounds(int col) => _draw(24, 22, (c) {
        for (final x in const [3.0, 9.0, 15.0]) {
          c.drawRRect(RRect.fromLTRBR(x, 7, x + 5, 20, const Radius.circular(1)), Paint()..color = Color(col));
          c.drawPath(Path()..moveTo(x, 7)..quadraticBezierTo(x + 2.5, -1, x + 5, 7)..close(), Paint()..color = const Color(0xff8a8f96));
        }
      });

  static Future<ui.Image> _chest(int body, int lid, int band, bool open) => _draw(60, 50, (c) {
        final b = Paint()..color = Color(band);
        if (open) {
          c.drawRRect(RRect.fromLTRBR(6, 2, 54, 20, const Radius.circular(7)), Paint()..color = Color(lid));
          c.drawRect(const Rect.fromLTWH(12, 2, 5, 18), b);
          c.drawRect(const Rect.fromLTWH(43, 2, 5, 18), b);
          c.drawRect(const Rect.fromLTWH(6, 18, 48, 8), Paint()..color = const Color(0xff1c120a));
        } else {
          c.drawRRect(RRect.fromLTRBAndCorners(5, 8, 55, 27, topLeft: const Radius.circular(12), topRight: const Radius.circular(12)), Paint()..color = Color(lid));
        }
        c.drawRRect(RRect.fromLTRBR(5, 25, 55, 47, const Radius.circular(3)), Paint()..color = Color(body));
        c.drawRect(const Rect.fromLTWH(5, 25, 50, 3), b);
        for (final x in const [11.0, 44.0]) {
          c.drawRect(Rect.fromLTWH(x, open ? 25 : 9, 5, open ? 22 : 38), b);
        }
        if (!open) {
          c.drawRRect(RRect.fromLTRBR(25, 22, 35, 33, const Radius.circular(2)), b);
          c.drawCircle(const Offset(30, 27), 2, Paint()..color = const Color(0xff1c120a));
        }
      });

  static Future<Map<String, ui.Image>> _things() async {
    Paint p(int col) => Paint()..color = Color(col > 0xffffff ? col : 0xff000000 | col);
    Paint s(int col, double w) => p(col)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round;
    const edge = 0x80000000, dim = 0x33000000;
    void ell(Canvas c, double x, double y, double rx, double ry, int col) => c.drawOval(Rect.fromCenter(center: Offset(x, y), width: rx * 2, height: ry * 2), p(col));
    void box(Canvas c, double x, double y, double w, double h, int col) => c.drawRect(Rect.fromLTWH(x, y, w, h), p(col));
    void tri(Canvas c, List<double> v, int col) => c.drawPath(Path()..addPolygon([for (var i = 0; i < v.length; i += 2) Offset(v[i], v[i + 1])], true), p(col));
    final out = {
      'mush': await _draw(46, 36, (c) {
        for (final (x, y, r) in const [(12.0, 26.0, 8.0), (28.0, 22.0, 10.0), (20.0, 30.0, 6.0)]) {
          box(c, x - 2, y - 4, 4, 9, 0xeadfc8);
          ell(c, x, y - 5, r, r * .7, 0xd33f3a);
          ell(c, x - 2, y - 7, 1.6, 1.6, 0xffffff);
          ell(c, x + 3, y - 5, 1.3, 1.3, 0xffffff);
        }
      }),
      'log': await _draw(62, 30, (c) {
        c.drawRRect(RRect.fromLTRBR(4, 8, 56, 24, const Radius.circular(7)), p(0x5a3a1e));
        box(c, 8, 9, 44, 4, 0x7b5230);
        ell(c, 22, 10, 10, 3, 0x4f8a3c);
        ell(c, 42, 11, 8, 3, 0x4f8a3c);
        ell(c, 55, 16, 4, 7, 0xd9b676);
      }),
      'cairn': await _draw(40, 44, (c) {
        for (final (x, y, rx, ry, col) in const [(20.0, 36.0, 15.0, 8.0, 0x8b9096), (20.0, 26.0, 11.0, 7.0, 0xa2a8ae), (20.0, 17.0, 7.0, 6.0, 0xb6bcc2), (20.0, 10.0, 4.0, 4.0, 0xc9ced3)]) {
          ell(c, x, y, rx, ry, col);
          c.drawOval(Rect.fromCenter(center: Offset(x, y), width: rx * 2, height: ry * 2), s(0x4d000000, 1));
        }
      }),
      'bones': await _draw(64, 42, (c) {
        c.drawLine(const Offset(10, 36), const Offset(54, 36), s(0xefe6cf, 4));
        for (var i = 0; i < 5; i++) {
          c.drawArc(Rect.fromCenter(center: const Offset(32, 22), width: 20.0 + i * 6, height: 8.0 + i * 8), math.pi, math.pi, false, s(0xefe6cf, 4));
        }
      }),
      'skull': await _draw(34, 34, (c) {
        ell(c, 17, 14, 12, 11, 0xefe6cf);
        box(c, 10, 20, 14, 9, 0xefe6cf);
        ell(c, 12, 14, 3.4, 3.4, 0x2b2118);
        ell(c, 22, 14, 3.4, 3.4, 0x2b2118);
        box(c, 15, 21, 1.5, 6, 0x2b2118);
        box(c, 19, 21, 1.5, 6, 0x2b2118);
      }),
      'pillar': await _draw(48, 78, (c) {
        ell(c, 24, 72, 20, 6, 0x2e000000);
        box(c, 10, 20, 28, 52, 0xcdb98a);
        box(c, 28, 20, 10, 52, 0xb6a173);
        tri(c, const [8, 20, 14, 8, 22, 14, 30, 4, 40, 20], 0xdccb9c);
        box(c, 6, 68, 36, 8, 0xa8946a);
      }),
      'dry': await _draw(46, 38, (c) {
        for (var i = 0; i < 14; i++) {
          final a = i / 14 * tau;
          c.drawPath(Path()..moveTo(23, 22)..quadraticBezierTo(23 + math.cos(a) * 12, 22 + math.sin(a) * 4, 23 + math.cos(a + .6) * 19, 22 + math.sin(a + .6) * 14), s(0xa07a3c, 2));
        }
      }),
      'ice': await _draw(48, 56, (c) {
        for (final (x, y, w, h) in const [(14.0, 50.0, 9.0, 34.0), (26.0, 52.0, 11.0, 46.0), (37.0, 50.0, 8.0, 28.0)]) {
          tri(c, [x - w / 2, y, x, y - h, x + w / 2, y], 0xbfe6ff);
          tri(c, [x - 1, y, x, y - h, x + w / 4, y], 0x99ffffff);
        }
      }),
      'stump': await _draw(46, 40, (c) {
        box(c, 10, 14, 26, 22, 0x6b4a2c);
        ell(c, 23, 14, 13, 5, 0x8a6540);
        ell(c, 23, 11, 14, 5, 0xf2f7fb);
        ell(c, 14, 15, 5, 3, 0xf2f7fb);
        box(c, 31, 22, 3, 12, 0xd9a441);
      }),
      'snowm': await _draw(60, 36, (c) {
        ell(c, 30, 26, 26, 11, 0xeef4fa);
        ell(c, 22, 20, 14, 10, 0xeef4fa);
        ell(c, 38, 22, 12, 8, 0xeef4fa);
        ell(c, 30, 30, 22, 5, 0xcfe0ee);
      }),
      'tipi': await _draw(120, 136, (c) {
        ell(c, 60, 122, 52, 11, 0x38000000);
        c.drawLine(const Offset(52, 10), const Offset(46, 0), s(0x5a3a1e, 4));
        c.drawLine(const Offset(68, 10), const Offset(74, 0), s(0x5a3a1e, 4));
        tri(c, const [60, 8, 112, 122, 8, 122], 0xe8d4a6);
        c.drawPath(Path()..addPolygon(const [Offset(60, 8), Offset(112, 122), Offset(8, 122)], true), s(edge, 2));
        tri(c, const [60, 8, 112, 122, 76, 122], 0xd3b97d);
        for (var i = 0; i < 3; i++) {
          box(c, 48.0 - i * 11, 46.0 + i * 20, 24.0 + i * 22, 5, 0xb3402a);
        }
        tri(c, const [60, 70, 76, 122, 44, 122], 0x3a2412);
      }),
      'vfire': await _draw(90, 60, (c) {
        ell(c, 45, 42, 36, 12, dim);
        for (var i = 0; i < 9; i++) {
          final a = i / 9 * tau;
          ell(c, 45 + math.cos(a) * 28, 38 + math.sin(a) * 11, 7, 5, 0x8a8d92);
        }
        c.drawLine(const Offset(30, 40), const Offset(60, 34), s(0x4b2f17, 6));
        c.drawLine(const Offset(32, 33), const Offset(58, 42), s(0x4b2f17, 6));
      }),
    };
    for (final o in const [false, true]) {
      final n = o ? 1 : 0;
      out['cabinet$n'] = await _draw(56, 70, (c) {
        ell(c, 28, 64, 22, 5, dim);
        box(c, 8, 8, 40, 54, 0x6e4623);
        box(c, 10, 10, 36, 50, 0x8a5a2b);
        c.drawRect(const Rect.fromLTWH(8, 8, 40, 54), s(edge, 1.5));
        if (o) {
          box(c, 12, 12, 32, 46, 0x1c130a);
          box(c, 2, 12, 10, 46, 0xa8733a);
          box(c, 44, 12, 10, 46, 0xa8733a);
        } else {
          for (final x in const [12.0, 29.0]) {
            box(c, x, 12, 15, 46, 0xa8733a);
            c.drawRect(Rect.fromLTWH(x, 12, 15, 46), s(edge, 1.5));
          }
          ell(c, 24, 36, 2.2, 2.2, 0xffe27a);
          ell(c, 32, 36, 2.2, 2.2, 0xffe27a);
          box(c, 6, 4, 44, 6, 0x5a3a1c);
        }
      });
      out['barrel$n'] = await _draw(50, 60, (c) {
        ell(c, 25, 54, 21, 5, dim);
        c.drawPath(Path()..moveTo(8, 18)..quadraticBezierTo(2, 36, 8, 52)..lineTo(42, 52)..quadraticBezierTo(48, 36, 42, 18)..close(), p(0x7a4a22));
        for (final y in const [24.0, 36.0, 47.0]) {
          c.drawPath(Path()..moveTo(6, y)..quadraticBezierTo(25, y + 5, 44, y), s(0x3b3f45, 3));
        }
        ell(c, 25, 18, 17, 7, o ? 0x1c130a : 0xa56b34);
        c.drawOval(Rect.fromCenter(center: const Offset(25, 18), width: 34, height: 14), s(edge, 1.5));
        if (!o) ell(c, 25, 17, 12, 4, 0xc28a4a);
      });
      out['crate$n'] = await _draw(56, 54, (c) {
        ell(c, 28, 48, 23, 5, dim);
        box(c, 8, 16, 40, 30, 0x9a6a35);
        c.drawRect(const Rect.fromLTWH(8, 16, 40, 30), s(0x4a2f14, 2.5));
        c.drawLine(const Offset(8, 16), const Offset(48, 46), s(0x4a2f14, 2.5));
        c.drawLine(const Offset(48, 16), const Offset(8, 46), s(0x4a2f14, 2.5));
        box(c, 6, 10, 44, 9, o ? 0x1c130a : 0xb8803f);
        c.drawRect(const Rect.fromLTWH(6, 10, 44, 9), s(0x4a2f14, 2.5));
        if (o) tri(c, const [34, 4, 40, 0, 54, 10, 50, 16], 0xb8803f);
      });
      out['shelf$n'] = await _draw(64, 62, (c) {
        const cols = [0xc0392b, 0x2e86c1, 0xd4ac0d, 0x27ae60, 0x8e44ad];
        ell(c, 32, 56, 26, 5, dim);
        box(c, 6, 8, 52, 46, 0x5a3a1c);
        box(c, 9, 11, 46, 18, 0x2b1a0c);
        box(c, 9, 32, 46, 19, 0x2b1a0c);
        box(c, 6, 29, 52, 4, 0x7a4a22);
        box(c, 6, 52, 52, 3, 0x7a4a22);
        for (var i = 0; i < 8; i++) {
          box(c, 11 + i * 5.4, 15.0 + i % 3, 4, 13.0 - i % 3, cols[i % 5]);
        }
        if (o) {
          box(c, 12, 36, 40, 12, 0x1c130a);
        } else {
          for (var i = 0; i < 4; i++) {
            box(c, 12.0 + i * 8, 38, 6, 11, cols[(i + 2) % 5]);
          }
          box(c, 44, 41, 8, 8, 0xd9c7a0);
        }
      });
    }
    return out;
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

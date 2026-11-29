// The ground of every island (buildIsland in public/game.js), and what stands on it: lava pools, loot spots, chests and traders.
part of 'island_game.dart';

class _Decor {
  _Decor(this.kind, this.x, this.y, this.s, this.rot, this.col);
  final int kind;
  final double x, y, s, rot;
  final Color col;
}

class _Layer {
  _Layer(this.path, this.fill, [this.rim]) : box = path.getBounds();
  final Path path;
  final Rect box;
  final Paint fill;
  final Paint? rim;
}

/// An island's ground, worked out once when you first come near it.
class _Land {
  _Land(this.shore, this.sand, this.base, this.inner, this.skip, this.layers);
  final Path shore, sand;
  final Paint base, inner; // the beach, and what is underfoot well inland
  final int skip; // layers that are not needed inland, because inner covers them
  final List<_Layer> layers;
  final Map<int, List<_Decor>> decor = {};
  final List<(Rect, Color)> blobs = []; // dunes and melt water
  void add(_Decor d) => decor.putIfAbsent(World.cell(d.x, d.y), () => []).add(d);
}

Paint _rim(int col, double w) => Paint()
  ..style = PaintingStyle.stroke
  ..strokeWidth = w
  ..color = Color(col);

extension _Ground on IslandGame {
  static Path _poly(Island s, double Function(double) f) =>
      Path()..addPolygon([for (var i = 0; i < 240; i++) Offset(s.x + math.cos(i / 240 * tau) * f(i / 240 * tau), s.y + math.sin(i / 240 * tau) * f(i / 240 * tau))], true);

  void _loadGround() {
    _sandP = Paint()..shader = Art.tile(art.sand);
    _grassP = Paint()..shader = Art.tile(art.grass);
    _snowP = Paint()..shader = Art.tile(art.snow);
    _basaltP = Paint()..shader = Art.tile(art.basalt);
    _desertP = Paint()
      ..shader = Art.tile(art.sand)
      ..colorFilter = const ColorFilter.mode(Color(0xfff2c076), BlendMode.modulate);
    _lands[0] = _homeLand();
  }

  _Land _homeLand() {
    final s = world.islands.first;
    double edge(double a) => drawnEdge(a, homeR);
    final grass = _poly(s, (a) => edge(a) - 55 + 10 * math.sin(5 * a + .7) + 6 * math.sin(11 * a));
    // the snow quarter: out along one wavy side, round the shore, back down the other side, round the inner edge
    final pts = <Offset>[];
    List<(double, double)> side(double sg) => [
          for (var d = 300.0; d < homeR + 300; d += 30)
            if (d >= snowIn(snowA + sg * snowHalf(d)) && d <= edge(snowA + sg * snowHalf(d)) - 6) (snowA + sg * snowHalf(d), d)
        ];
    final r = side(1), l = side(-1);
    Offset o(double a, double d) => Offset(math.cos(a) * d, math.sin(a) * d);
    pts.addAll(r.map((e) => o(e.$1, e.$2)));
    for (var i = 0; i <= 80; i++) {
      final a = r.last.$1 + (l.last.$1 - r.last.$1) * i / 80;
      pts.add(o(a, edge(a) - 6));
    }
    pts.addAll(l.reversed.map((e) => o(e.$1, e.$2)));
    for (var i = 0; i <= 40; i++) {
      final a = l.first.$1 + (r.first.$1 - l.first.$1) * i / 40;
      pts.add(o(a, snowIn(a)));
    }
    final land = _Land(_poly(s, (a) => edge(a) + 10), _poly(s, edge), _sandP, _grassP, 1, [_Layer(grass, _grassP, _rim(0x5925552a, 10)), _Layer(Path()..addPolygon(pts, true), _snowP, _rim(0x59ffffff, 12))]);
    final blown = mulberry(31); // snow blown out of the snow quarter onto the grass, thinner further out
    for (var i = 0; i < 1400; i++) {
      final a = snowA + (blown() - .5) * 2.4, d = 1000 + blown() * (homeR - 1100), x = math.cos(a) * d, y = math.sin(a) * d;
      final keep = blown(), w = 5 + blown() * 12;
      if (inSnow(x, y) || d > edge(a) - 70) continue;
      var off = 140.0;
      for (var q = 14.0; q < 140 && off > 139; q += 14) {
        for (var k = 0; k < 8; k++) {
          if (inSnow(x + math.cos(k * tau / 8) * q, y + math.sin(k * tau / 8) * q)) off = q;
        }
      }
      if (keep < 1 - off / 140) land.blobs.add((Rect.fromCenter(center: Offset(x, y), width: w * 2, height: w * 1.1), const Color(0x8cf2f7fc)));
    }
    final rng = mulberry(7);
    for (var i = 0; i < 3413; i++) {
      final a = rng() * tau, d = math.sqrt(rng()) * (homeR - 110);
      if (d < 90) continue;
      final k = rng(), x = math.cos(a) * d, y = math.sin(a) * d, sn = inSnow(x, y);
      var kind = k < .6 ? 0 : k < .85 ? 1 : 2;
      if (sn && kind == 1) kind = 2; // no flowers in the snow
      final size = .8 + rng() * .6, rot = (rng() - .5) * .4;
      land.add(_Decor(kind, x, y, size, rot, sn ? (kind == 0 ? const Color(0xffdfe9f2) : const Color(0xffaab6c2)) : kind == 1 ? _petals[i % 4] : const Color(0xffffffff)));
    }
    return land;
  }

  static const _petals = [Color(0xffffffff), Color(0xffff8aa0), Color(0xffffe066), Color(0xffa0c4ff)];

  _Land _outerLand(int idx) {
    final s = world.islands[idx], far = s.r * 3;
    final (ux, uy) = homeDir(s.x, s.y);
    double edge(double a) => drawnEdge(a, s.r, s.s, s.s);
    Offset at(double t, double w) => Offset(s.x + ux * t - uy * w, s.y + uy * t + ux * w); // t towards home, w across
    final sand = _poly(s, edge);
    final wood = Path()
      ..addPolygon([
        for (var i = 0; i <= 160; i++) at(forestEdge(s.x, s.y, -1.5 + i / 160 * 3) * s.r, (-1.5 + i / 160 * 3) * s.r),
        at(far, s.r * 1.5),
        at(far, -s.r * 1.5),
      ], true);
    final inner = _poly(s, (a) => edge(a) - 55 + 10 * math.sin(5 * a + .7 + s.s) + 6 * math.sin(11 * a)), grass = s.b == 'f' ? inner : Path.combine(PathOperation.intersect, inner, wood);
    final base = s.b == 'f' ? _sandP : s.b == 's' ? _snowP : s.b == 'l' ? _basaltP : _desertP, rnd = mulberry(idx * 977 + 13);
    final land = _Land(_poly(s, (a) => edge(a) + 10), sand, base, base, 0, [
      if (s.b == 'm') _Layer(Path.combine(PathOperation.intersect, sand, Path()..addPolygon([at(-far, 0), at(far, 0), at(far, -far), at(-far, -far)], true)), _snowP),
      _Layer(grass, _grassP, _rim(0x5925552a, 10)),
    ]);
    if (s.b == 'm') {
      for (var t = -s.r; t < s.r; t += 46 + rnd() * 70) {
        final w = 26 + rnd() * 60, p = at(t, 12 + rnd() * 30);
        if (biomeAt(s, p.dx + ux * 120, p.dy + uy * 120) != 'f' && inIsland(s, p.dx, p.dy, 90)) land.blobs.add((Rect.fromCenter(center: p, width: w * 2, height: w), Color(rnd() < .5 ? 0xccdfe9f2 : 0x8cbfd3df))); // the snow melts into the sand
      }
    }
    if (s.b == 'd' || s.b == 'm') {
      for (var i = 0; i < s.r / 40; i++) {
        final a = rnd() * tau, d = math.sqrt(rnd()) * (s.r - 120), x = s.x + math.cos(a) * d, y = s.y + math.sin(a) * d;
        if (biomeAt(s, x, y) != 'd' || !inIsland(s, x, y, 120)) continue;
        land.blobs.add((Rect.fromCenter(center: Offset(x, y), width: 80 + rnd() * 120, height: 20 + rnd() * 24), const Color(0x40c99a4e)));
      }
    }
    for (var i = 0, n = (math.pi * s.r * s.r * 4e-5 / 1.5).round(); i < n; i++) {
      final a = rnd() * tau, d = math.sqrt(rnd()) * math.max(60, edgeR(s, a) - 90), x = s.x + math.cos(a) * d, y = s.y + math.sin(a) * d, b = biomeAt(s, x, y), k = rnd();
      final kind = b == 'f' ? (k < .6 ? 0 : k < .85 ? 1 : 2) : k < .55 ? 2 : 0;
      final col = switch (b) {
        'f' => kind == 1 ? _petals[i % 4] : const Color(0xffffffff),
        'l' => Color(kind == 0 ? 0xff4a3036 : 0xff7a5a50),
        'd' => Color(kind == 0 ? 0xffb59a58 : 0xffffffff),
        _ => Color(kind == 0 ? 0xffdfe9f2 : 0xffaab6c2),
      };
      land.add(_Decor(kind, x, y, .8 + rnd() * .6, (rnd() - .5) * .4, col));
    }
    return land;
  }

  /// The islands that reach into the picture (or almost do), nearest first.
  void _findNear(double viewR) {
    _near.clear();
    for (final (i, s) in world.islands.indexed) {
      final d = hypot(camX - s.x, camY - s.y);
      if (d < s.r * shapeMax + viewR + 900 && d < edgeRat(s, camX, camY) * 1.25 + viewR + 900) _near.add((i, d - edgeRat(s, camX, camY)));
    }
    _near.sort((a, b) => a.$2.compareTo(b.$2));
    if (_near.length > 4) _near.length = 4;
  }

  /// True when the sea cannot be in the picture. Coasts slope, hence the wide margin.
  bool _inland(Island s, double viewR) => s.s == 0 ? hypot(camX, camY) + viewR < homeR - 60 : inIsland(s, camX, camY, (viewR + 60) * 1.5);

  void _sea(Canvas c, double w, double h, double viewR) {
    if (_near.isNotEmpty && _inland(world.islands[_near.first.$1], viewR)) return;
    _water
      ..setFloat(0, w)
      ..setFloat(1, h)
      ..setFloat(2, camX)
      ..setFloat(3, camY)
      ..setFloat(4, zoom)
      ..setFloat(5, t);
    for (var i = 0; i < 4; i++) {
      final s = i < _near.length ? world.islands[_near[i].$1] : null;
      _water
        ..setFloat(6 + i * 4, s?.x ?? 0)
        ..setFloat(7 + i * 4, s?.y ?? 0)
        ..setFloat(8 + i * 4, s?.r ?? 0)
        ..setFloat(9 + i * 4, s?.s ?? 0);
    }
    c.drawRect(Offset.zero & Size(w, h), Paint()..shader = _water);
  }

  void _ground(Canvas c, double hw, double hh, double viewR) {
    final view = Rect.fromCenter(center: Offset(camX, camY), width: hw * 2 + 60, height: hh * 2 + 60);
    final tr = [<RSTransform>[], <RSTransform>[], <RSTransform>[]], cl = [<Color>[], <Color>[], <Color>[]], imgs = [art.tuft, art.flower, art.pebble];
    c.save();
    c.clipRect(view);
    for (final (i, _) in _near) {
      final s = world.islands[i], land = _lands[i] ??= _outerLand(i), inland = _inland(s, viewR + 60);
      if (inland) {
        c.drawRect(view, land.inner);
      } else {
        c.drawPath(land.shore, Paint()..color = const Color(0x809d8c58));
        c.drawPath(land.sand, land.base);
      }
      for (final l in land.layers.skip(inland ? land.skip : 0)) {
        if (!l.box.overlaps(view)) continue;
        c.drawPath(l.path, l.fill);
        if (l.rim != null) c.drawPath(l.path, l.rim!);
      }
      for (final (r, col) in land.blobs) {
        if (r.overlaps(view)) c.drawOval(r, Paint()..color = col);
      }
      final rx = (hw / World.cellSize).ceil(), ry = (hh / World.cellSize).ceil(), cx = (camX / World.cellSize).floor(), cy = (camY / World.cellSize).floor();
      for (var a = -rx; a <= rx; a++) {
        for (var b = -ry; b <= ry; b++) {
          for (final d in land.decor[(cx + a) * 100003 + cy + b] ?? const <_Decor>[]) {
            final im = imgs[d.kind];
            tr[d.kind].add(RSTransform.fromComponents(rotation: d.rot, scale: d.s / 2, anchorX: im.width / 2, anchorY: im.height * .9, translateX: d.x, translateY: d.y));
            cl[d.kind].add(d.col);
          }
        }
      }
    }
    c.restore();
    for (final f in world.fires) {
      if (!_onScreen(f.x, f.y, hw, hh)) continue;
      c.drawCircle(Offset(f.x, f.y), 78, Paint()..color = const Color(0x805e4526));
      c.drawCircle(Offset(f.x, f.y), 46, Paint()..color = const Color(0x8c3d2c17));
    }
    // grass tufts, flowers and pebbles: one batch per kind
    for (var k = 0; k < 3; k++) {
      if (tr[k].isEmpty) continue;
      final im = imgs[k], rect = Rect.fromLTWH(0, 0, im.width * 1.0, im.height * 1.0);
      c.drawAtlas(im, tr[k], List.filled(tr[k].length, rect), cl[k], BlendMode.modulate, null, _img);
    }
    for (final l in world.lava) {
      if (_onScreen(l.x, l.y, hw + l.r, hh + l.r)) _lavaPool(c, l);
    }
    for (final l in world.loot) {
      if (l.cab > 0 || !_onScreen(l.x, l.y, hw + 160, hh + 160)) continue;
      c.drawOval(Rect.fromCenter(center: Offset(l.x, l.y + 6), width: 184, height: 124), Paint()..color = Color(l.b == 's' ? 0x2ecfe0ee : l.b == 'd' ? 0x2eb98d44 : l.b == 'l' ? 0x2e4a2a2e : 0x2e2e5a2a));
    }
    _cabinGround(c, hw, hh);
  }

  static const _lavaCols = [(1.14, Color(0xe6120a0c)), (1.0, Color(0xff8a2a0c)), (.8, Color(0xffe8561a)), (.5, Color(0xe6ffa23a)), (.22, Color(0xb3ffe08a))];

  void _lavaPool(Canvas c, Lava l, [double alpha = 1]) {
    for (final (i, (k, col)) in _lavaCols.indexed) {
      if (alpha < 1 && i == 0) continue;
      final swell = i > 1 ? 1 + math.sin(t * 1.4 + i + l.x) * .03 : 1.0;
      c.drawPath(
          Path()
            ..addPolygon([
              for (var j = 0; j < 24; j++)
                () {
                  final a = j / 24 * tau, r = l.r * k * swell * (1 + .1 * math.sin(3 * a + l.x) + .07 * math.sin(5 * a + l.y));
                  return Offset(l.x + math.cos(a) * r, l.y + math.sin(a) * r * .8);
                }()
            ], true),
          Paint()..color = col.withValues(alpha: col.a * alpha));
    }
  }

  void _lavaGlow(Canvas c, double hw, double hh) {
    for (final l in world.lava) {
      if (!_onScreen(l.x, l.y, hw + l.r * 2, hh + l.r * 2)) continue;
      if (IslandGame.darkness(world.clock) > .05) _lavaPool(c, l, IslandGame.darkness(world.clock) * .99); // it shines through the dark
      c.drawImageRect(art.glow, const Rect.fromLTWH(0, 0, 128, 128), Rect.fromCenter(center: Offset(l.x, l.y), width: l.r * 4.4, height: l.r * 3.6),
          Paint()..blendMode = BlendMode.plus..colorFilter = ColorFilter.mode(Color.fromRGBO(255, 106, 26, .3 + .06 * math.sin(t * 2 + l.x)), BlendMode.modulate));
    }
  }

  void _lootItems(Canvas c, List<_Item> items, double hw, double hh) {
    for (final l in world.loot) {
      if (!_onScreen(l.cab > 0 ? l.cx : l.x, l.cab > 0 ? l.cy : l.y, hw + 160, hh + 160)) continue;
      if (l.cab == 0) _spotItems(items, l);
      final age = l.open ? t - (_openedAt[l] ?? -1e9) : 0.0; // an opened one stays a few seconds, fades, and is gone
      void faded(Canvas c, VoidCallback draw) {
        if (age <= 5) return draw();
        c.saveLayer(Rect.fromCenter(center: Offset(l.cx, l.cy), width: 200, height: 200), Paint()..color = Color.fromRGBO(255, 255, 255, _clamp(1 - (age - 5) / 1.5, 0, 1)));
        draw();
        c.restore();
      }

      if (age > 6.5) {
        // gone
      } else if (l.kind != 'chest') {
        items.add(_Item(l.cy, (c) => faded(c, () => _pile(c, art.things['${l.kind}${l.open ? 1 : 0}']!, l.cx, l.cy, 1, .85))));
      } else if (l.tier > 0) {
        _shadowAt(c, l.cx, l.cy + 6, 1.1, .5);
        items.add(_Item(l.cy, (c) => faded(c, () {
              c.save();
              c.translate(l.cx, l.cy);
              _pic(c, art.chests[(l.tier - 1) * 2 + (l.open ? 1 : 0)], 60, 50, .5, .8);
              c.restore();
            })));
      }
      if (l.trader > 0) {
        _shadowAt(c, l.tx, l.ty + 8, .9, .5);
        items.add(_Item(l.ty, (c) {
          final im = art.spr['survivor_front']!, d = traders[l.trader]!, b = 1 + .025 * math.sin(t * 2.4 + l.seed);
          c.save();
          c.translate(l.tx, l.ty + 10);
          c.scale(2 - b, b);
          _pic(c, im, 46.0 * im.width / im.height, 46, .5, .98);
          c.restore();
          final p = _label('${d.emoji} ${d.name}', 14);
          p.paint(c, Offset(l.tx - p.width / 2, l.ty - 62));
        }));
      }
    }
  }

  TextPainter _label(String s, double size, [Color col = const Color(0xffffffff)]) =>
      _labels['$size$s${col.toARGB32()}'] ??= TextPainter(textDirection: TextDirection.ltr, text: TextSpan(text: s, style: TextStyle(color: col, fontSize: size, fontWeight: FontWeight.w800, shadows: const [Shadow(blurRadius: 3), Shadow(blurRadius: 3)])))..layout();
}

// Cabins, villages, what lies around loot spots, and the travelling vendor (public/extras.js).
part of 'island_game.dart';

class _Window {
  _Window(this.cx, this.cy, this.ix, this.iy, this.reach);
  final double cx, cy, ix, iy, reach; // i: into the cabin
  double lean = 0;
}

/// A cabin's pictures, drawn once when you first come near it.
class _CabinView {
  late final ui.Picture floor, inside, roof;
  final List<_Window> windows = [];
  final List<(double, double)> fires = [];
  double alpha = 1, chx = 0, chy = 0;
}

class _Pen {
  _Pen(this.c);
  final Canvas c;
  Paint _p(int col, double a) => Paint()..color = Color(0xff000000 | col).withValues(alpha: a);
  void rect(double x, double y, double w, double h, int col, [double a = 1]) => c.drawRect(Rect.fromLTWH(x, y, w, h), _p(col, a));
  void box(double x, double y, double w, double h, double r, int col, [double a = 1]) => c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)), _p(col, a));
  void frame(double x, double y, double w, double h, double r, double t, int col, [double a = 1]) => c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)), _p(col, a)
    ..style = PaintingStyle.stroke
    ..strokeWidth = t);
  void line(double x0, double y0, double x1, double y1, double t, int col, [double a = 1]) => c.drawLine(Offset(x0, y0), Offset(x1, y1), _p(col, a)..strokeWidth = t);
  void dot(double x, double y, double r, int col, [double a = 1]) => c.drawCircle(Offset(x, y), r, _p(col, a));
  void oval(double x, double y, double rx, double ry, int col, [double a = 1]) => c.drawOval(Rect.fromCenter(center: Offset(x, y), width: rx * 2, height: ry * 2), _p(col, a));
  void poly(List<Offset> pts, int col, [double a = 1]) => c.drawPath(Path()..addPolygon(pts, true), _p(col, a));
}

ui.Picture _record(void Function(_Pen) f) {
  final rec = ui.PictureRecorder();
  f(_Pen(Canvas(rec)));
  return rec.endRecording();
}

const _cloth = [0x8c2f39, 0x2f5d8c, 0x3d7a4a, 0x8a6a2f, 0x5b3a78];

void _furniture(_Pen g, Cabin c, _CabinView v) {
  final order = [for (final d in c.decor) if (d.kind == 'rug') d, for (final d in c.decor) if (d.kind != 'rug') d];
  for (final d in order) {
    final x = c.x + d.x, y = c.y + d.y, w = d.w, h = d.h, l = x - w / 2, t = y - h / 2;
    void shadow() => g.box(l + 4, t + 5, w, h, 4, 0, .22);
    switch (d.kind) {
      case 'rug':
        g
          ..box(l, t, w, h, 10, _cloth[d.seed % 5], .92)
          ..frame(l + 7, t + 7, w - 14, h - 14, 7, 3, 0xe8d9b0, .8)
          ..frame(l + 16, t + 16, w - 32, h - 32, 5, 1.5, 0xe8d9b0, .55);
      case 'table':
        shadow();
        g
          ..box(l, t, w, h, 5, 0x6e4420)
          ..box(l + 3, t + 3, w - 6, h - 6, 4, 0x9b6a38);
        for (var k = 1; k < 4; k++) {
          g.line(l + 5, t + k * h / 4, l + w - 5, t + k * h / 4, 1.2, 0x5a3a1c, .6);
        }
        g // a plate and a candle
          ..dot(x - w * .22, y, 7, 0xf1ebe0)
          ..dot(x - w * .22, y, 4, 0xd9cfbf)
          ..rect(x + w * .18, y - 6, 5, 9, 0xf6efd8)
          ..dot(x + w * .18 + 2.5, y - 9, 2.6, 0xffc24a);
      case 'chair':
        final bx = d.face == 1 ? -1 : d.face == 3 ? 1 : 0, by = d.face == 2 ? -1 : d.face == 0 ? 1 : 0;
        g
          ..box(x - 12, y - 11, 26, 26, 4, 0, .2)
          ..box(x - 13, y - 13, 26, 26, 4, 0x7a4a22)
          ..box(x - 9, y - 9, 18, 18, 3, 0xa56b34);
        bx != 0 ? g.box(x + bx * 12 - 3, y - 13, 6, 26, 2, 0x4a2f16) : g.box(x - 13, y + by * 12 - 3, 26, 6, 2, 0x4a2f16);
      case 'bed':
        final down = d.face == 2, py = down ? t + h - 24 : t + 8, by = down ? t + 6 : t + 28, bh = h - 34;
        shadow();
        g
          ..box(l, t, w, h, 6, 0x4a2f16)
          ..box(l + 5, t + 5, w - 10, h - 10, 5, 0xe9e4d8)
          ..box(l + 9, py, w - 18, 16, 5, 0xfff8e8)
          ..frame(l + 9, py, w - 18, 16, 5, 1, 0xcfc6b0, .9)
          ..box(l + 6, by, w - 12, bh, 4, _cloth[(d.seed >> 3) % 5]);
        for (var k = 1; k < 4; k++) {
          g.line(l + 8, by + k * bh / 4, l + w - 8, by + k * bh / 4, 1.5, 0xffffff, .35);
        }
      case 'counter': // a sink, a stove ring, a cutting board
        shadow();
        g
          ..box(l, t, w, h, 3, 0x5a3a1c)
          ..box(l + 2, t + 2, w - 4, h - 8, 3, 0xc2a67c)
          ..box(l + 14, y - 10, 34, 18, 4, 0x9fb7c4)
          ..dot(l + w - 30, y - 2, 9, 0x4a4f57)
          ..dot(l + w - 30, y - 2, 5, 0x2a2d33)
          ..box(x + 4, y - 8, 22, 12, 2, 0xd8d3c4);
      case 'fire':
        shadow();
        g.box(l, t, w, h, 3, 0x57534f);
        for (var k = 0; k < 6; k++) {
          g.line(l + k * w / 6, t, l + k * w / 6, t + h, 1.2, 0x2e2b29, .9);
        }
        g
          ..box(x - 24, y - 8, 48, 16, 3, 0x120a08)
          ..oval(x, y, 16, 5, 0xff7a1a, .9)
          ..oval(x, y, 8, 3, 0xffd27a, .9);
        v.fires.add((x, y + (d.face == 0 ? 40 : d.face == 2 ? -40 : 0)));
      case 'plant':
        final r = mulberry(d.seed + 5);
        g
          ..dot(x + 3, y + 4, 12, 0, .22)
          ..dot(x, y, 11, 0x7a4a22)
          ..dot(x, y, 8, 0x3a2412);
        for (var k = 0; k < 7; k++) {
          final a = k / 7 * tau + r(), n = 14 + r() * 6;
          g.oval(x + math.cos(a) * n * .55, y + math.sin(a) * n * .55, n * .55, 5, k.isOdd ? 0x3f8a3a : 0x56a846);
        }
    }
  }
}

_CabinView _buildCabin(Cabin c) {
  final v = _CabinView(), x = c.x, y = c.y, w = c.w, h = c.h, hw = w / 2, hh = h / 2, rng = mulberry(c.id * 7919 + 13);
  v.floor = _record((g) {
    g.rect(x - hw, y - hh, w, h, 0x8a6a3f);
    for (var q = y - hh + 14; q < y + hh; q += 14) {
      g.line(x - hw, q, x + hw, q, 1.2, 0x5a4024, .55);
    }
    for (var q = y - hh; q < y + hh; q += 14) {
      final a = x - hw + 20 + rng() * (w - 40);
      g.line(a, q, a, math.min(y + hh, q + 14), 1, 0x5a4024, .4);
    }
    void bar(double x0, double y0, double x1, double y1, double t) {
      final flat = y0 == y1;
      g.rect(x0 - (flat ? 0 : t / 2), y0 - (flat ? t / 2 : 0), x1 - x0 + (flat ? 0 : t), y1 - y0 + (flat ? t : 0), 0x4a2f16);
      for (var q = flat ? x0 : y0, e = flat ? x1 : y1; q < e - 1; q += 26) {
        final n = math.min(24.0, e - q);
        if (n < 7) continue;
        if (flat) {
          g
            ..box(q + 1, y0 - t / 2 + 2, n - 2, t - 4, 5, 0x9a6a36)
            ..box(q + 3, y0 - t / 2 + 4, n - 6, math.max(2, t / 4), 2, 0xb98349, .7);
        } else {
          g
            ..box(x0 - t / 2 + 2, q + 1, t - 4, n - 2, 5, 0x9a6a36)
            ..box(x0 - t / 2 + 4, q + 3, math.max(2, t / 4), n - 6, 2, 0xb98349, .7);
        }
      }
    }

    for (final s in c.walls.take(c.logs)) {
      final flat = s.rot == 0, n = s.len, t = s.rad == cabWall ? 22.0 : 14.0;
      flat ? bar(s.x - n, s.y, s.x + n, s.y, t) : bar(s.x, s.y - n, s.x, s.y + n, t);
    }
  });
  v.inside = _record((g) {
    // windows, clear of the doors and of where inner walls meet the outer ones
    for (final (n, len) in [(0, w), (2, w), (3, h), (1, h)]) {
      final flat = n.isEven, junc = [for (final d in c.divs) if (d.vertical == flat) d.pos], doors = [for (final d in c.doors) if (d.$1 == n) d.$2];
      for (var t = -len / 2 + 120; t < len / 2 - 90; t += 170 + rng() * 60) {
        if (doors.any((q) => (q - t).abs() < cabDoorW / 2 + 52) || junc.any((q) => (q - t).abs() < 56)) continue;
        final cx = flat ? x + t : n == 3 ? x - hw : x + hw, cy = !flat ? y + t : n == 0 ? y - hh : y + hh, lw = flat ? 46.0 : 18.0, lh = flat ? 18.0 : 46.0, l = cx - lw / 2, o = cy - lh / 2;
        v.windows.add(_Window(cx, cy, n == 3 ? 1 : n == 1 ? -1 : 0, n == 0 ? 1 : n == 2 ? -1 : 0, math.min(170, (flat ? h : w) * .55)));
        g
          ..rect(l - 3, o - 3, lw + 6, lh + 6, 0x2b1a0b)
          ..rect(l, o, lw, lh, 0xa9d8ee, .9)
          ..rect(l + 2, o + 2, flat ? lw * .45 : 5, flat ? 4 : lh * .45, 0xffffff, .35)
          ..line(cx, o, cx, o + lh, 1.6, 0x2b1a0b, .9)
          ..line(l, cy, l + lw, cy, 1.6, 0x2b1a0b, .9);
        if (flat) {
          g // shutters
            ..rect(l - 11, o - 3, 8, lh + 6, 0x6e4420)
            ..rect(l + lw + 3, o - 3, 8, lh + 6, 0x6e4420);
        } else {
          g
            ..rect(l - 3, o - 11, lw + 6, 8, 0x6e4420)
            ..rect(l - 3, o + lh + 3, lw + 6, 8, 0x6e4420);
        }
      }
    }
    _furniture(g, c, v);
    // the doors: porch with railing and steps, frame, lantern
    const pd = 72.0, pw = cabDoorW / 2 + 38;
    for (final (side, pos) in c.doors) {
      final nx = side == 1 ? 1 : side == 3 ? -1 : 0, ny = side == 2 ? 1 : side == 0 ? -1 : 0, dx = x + (side == 1 ? hw : side == 3 ? -hw : pos), dy = y + (side == 2 ? hh : side == 0 ? -hh : pos);
      Offset p(double u, double q) => Offset(dx + nx * u - ny * q, dy + ny * u + nx * q);
      void quad(double u0, double q0, double u1, double q1, int col, [double a = 1]) => g.poly([p(u0, q0), p(u1, q0), p(u1, q1), p(u0, q1)], col, a);
      void line(double u0, double q0, double u1, double q1, double t, int col, double a) => g.line(p(u0, q0).dx, p(u0, q0).dy, p(u1, q1).dx, p(u1, q1).dy, t, col, a);
      quad(8, -pw + 8, pd + 8, pw + 8, 0, .22);
      quad(6, -pw, pd, pw, 0x9a7440);
      for (var q = -pw + 11; q < pw; q += 11) {
        line(6, q, pd, q, 1.3, 0x5a4024, .7);
      }
      line(pd, -pw, pd, pw, 2.5, 0x3a2812, .9);
      line(6, -pw, pd, -pw, 2.5, 0x3a2812, .9);
      line(6, pw, pd, pw, 2.5, 0x3a2812, .9);
      quad(pd - 2, -30, pd + 16, 30, 0x7a4a22);
      quad(pd + 12, -26, pd + 28, 26, 0x8f5c2e);
      line(pd - 2, -30, pd - 2, 30, 1.5, 0x2e1c0c, .8);
      line(pd + 12, -26, pd + 12, 26, 1.5, 0x2e1c0c, .8);
      for (final (u, q) in const [(pd, -pw), (pd, pw), (8.0, -pw), (8.0, pw)]) {
        final o = p(u, q);
        g
          ..dot(o.dx + 2, o.dy + 3, 7, 0, .3)
          ..dot(o.dx, o.dy, 6, 0x4a2f16)
          ..dot(o.dx - 1, o.dy - 1, 3.2, 0x9a6a36);
      }
      quad(-12, -cabDoorW / 2, 12, cabDoorW / 2, 0xe2b469, .9);
      quad(-14, -cabDoorW / 2 - 9, 14, -cabDoorW / 2, 0x2b1a0b);
      quad(-14, cabDoorW / 2, 14, cabDoorW / 2 + 9, 0x2b1a0b);
      final o = p(14, -cabDoorW / 2 - 16);
      g
        ..dot(o.dx, o.dy, 26, 0xffd86b, .28)
        ..dot(o.dx, o.dy, 14, 0xffe08a, .45)
        ..box(o.dx - 4, o.dy - 6, 8, 12, 2, 0x3a2412)
        ..dot(o.dx, o.dy, 3, 0xffd04a);
    }
  });
  // the roof stops short on the door sides, so that doors and porches always show
  final sides = {for (final d in c.doors) d.$1}, rx0 = x - hw - 18 + (sides.contains(3) ? 38 : 0), rx1 = x + hw + 18 - (sides.contains(1) ? 38 : 0), ry0 = y - hh - 18 + (sides.contains(0) ? 38 : 0), ry1 = y + hh + 18 - (sides.contains(2) ? 38 : 0);
  final rw = rx1 - rx0, rh = ry1 - ry0, long = rw >= rh, k = .25 + (c.id % 3) * .2;
  v.chx = long ? rx0 + rw * k : (rx0 + rx1) / 2;
  v.chy = long ? (ry0 + ry1) / 2 : ry0 + rh * k;
  v.roof = _record((g) {
    g
      ..rect(rx0 + 8, ry0 + 12, rw, rh, 0, .22)
      ..rect(rx0, ry0, rw, rh, 0x7a3b22);
    for (var q = 0.0, i = 0; q < (long ? rh : rw); q += 22, i++) {
      final n = math.min(22.0, (long ? rh : rw) - q), col = i.isOdd ? 0x8a4527 : 0x6e331c;
      if (long) {
        g
          ..rect(rx0, ry0 + q, rw, n, col)
          ..line(rx0, ry0 + q, rx1, ry0 + q, 2, 0x2e140a, .7);
      } else {
        g
          ..rect(rx0 + q, ry0, n, rh, col)
          ..line(rx0 + q, ry0, rx0 + q, ry1, 2, 0x2e140a, .7);
      }
    }
    long ? g.line(rx0, (ry0 + ry1) / 2, rx1, (ry0 + ry1) / 2, 5, 0xc98a52, .9) : g.line((rx0 + rx1) / 2, ry0, (rx0 + rx1) / 2, ry1, 5, 0xc98a52, .9);
    g
      ..frame(rx0, ry0, rw, rh, 0, 3, 0x2e140a, .85)
      ..rect(v.chx - 12, v.chy - 10, 30, 30, 0, .3)
      ..rect(v.chx - 15, v.chy - 15, 30, 30, 0x6f6a68)
      ..rect(v.chx - 15, v.chy - 15, 30, 8, 0x8c8684)
      ..rect(v.chx - 9, v.chy - 9, 18, 18, 0x2a2424)
      ..line(v.chx - 15, v.chy - 1, v.chx + 15, v.chy - 1, 1.5, 0x3a3434, .8)
      ..line(v.chx, v.chy - 15, v.chx, v.chy - 1, 1.5, 0x3a3434, .8);
  });
  return v;
}

const _spotDecor = {
  'f': ['mush', 'mush', 'log', 'cairn', 'flower'],
  'd': ['bones', 'skull', 'pillar', 'dry', 'dry'],
  's': ['ice', 'ice', 'stump', 'snowm', 'cairn'],
  'l': ['cairn', 'skull', 'bones', 'cairn', 'stump'],
};

extension _CabinPictures on IslandGame {
  bool _cabinSeen(Cabin c, double hw, double hh) => (c.x - camX).abs() < hw + c.w / 2 + 130 && (c.y - camY).abs() < hh + c.h / 2 + 130;

  void _cabinGround(Canvas c, double hw, double hh) {
    final day = 1 - IslandGame.darkness(world.clock) / .74;
    for (final b in world.cabins) {
      if (!_cabinSeen(b, hw, hh)) continue;
      final v = _cabinViews[b] ??= _buildCabin(b), g = _Pen(c);
      c.drawPicture(v.floor);
      if (day > .02) {
        for (final w in v.windows) {
          // sunlight through each window: a widening shaft across the floor
          final tx = w.ix == 0 ? 1.0 : 0.0, ty = 1 - tx;
          Offset p(double u, double q) => Offset(w.cx + w.ix * u + tx * q, w.cy + w.iy * u + ty * q);
          void shaft(double a, double b, double d, double s, int col, double al) => g.poly([p(11, -a), p(11, a), p(d, b + s), p(d, -b + s)], col, al * day);
          shaft(23, 40, w.reach, w.lean, 0xffe9a0, .11);
          shaft(14, 22, w.reach * .8, w.lean * .8, 0xfff4c8, .1);
          final e = p(w.reach * .85, w.lean * .85);
          g.oval(e.dx, e.dy, 34, 34, 0xfff0b0, .07 * day);
        }
      }
      c.drawPicture(v.inside);
      for (final (i, (x, y)) in v.fires.indexed) {
        final a = .75 + math.sin(t * 7 + i) * .12 + math.sin(t * 13 + i * 2) * .08;
        g
          ..oval(x, y, 110, 70, 0xff9a3c, .14 * a)
          ..oval(x, y, 60, 38, 0xffb060, .1 * a);
      }
    }
    for (final v in world.villages) {
      if ((v.x - camX).abs() > hw + 210 || (v.y - camY).abs() > hh + 140) continue;
      final g = _Pen(c), y = v.y + 8;
      if (!v.cult) {
        g.oval(v.x, y, 190, 120, 0x8a6a34, .25);
        continue;
      }
      // scorched ground and a ring of glowing runes
      final rng = mulberry(v.seed);
      g.oval(v.x, y, 200, 130, 0x120708, .55);
      for (final (rx, ry, th, col, a) in const [(150.0, 98.0, 3.0, 0xc0301a, .65), (112.0, 73.0, 2.0, 0xff7a1a, .45)]) {
        c.drawOval(
            Rect.fromCenter(center: Offset(v.x, y), width: rx * 2, height: ry * 2),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = th
              ..color = Color(0xff000000 | col).withValues(alpha: a));
      }
      for (var i = 0; i < 12; i++) {
        final a = i / 12 * tau + rng() * .1;
        g.line(v.x + math.cos(a) * 118, y + math.sin(a) * 77, v.x + math.cos(a + .1) * 142, y + math.sin(a + .1) * 93, 2.5, 0xff6a1a, .6);
      }
    }
  }

  void _flames(Canvas c, double x, double y, double size, List<Color?> tints, int id) {
    final fl = 1 + math.sin(t * 14 + id) * .07 + math.sin(t * 23) * .04;
    for (final (i, col) in tints.indexed) {
      final s = (size - i * .1) * fl, p = Paint()..filterQuality = FilterQuality.medium;
      if (col != null) p.colorFilter = ColorFilter.mode(col, BlendMode.modulate);
      c.save();
      c.translate(x, y + 2);
      c.scale(s, s * (1 + math.sin(t * (10 + i * 4)) * .08));
      _pic(c, art.flame, 64, 96, .5, .9, p);
      c.restore();
    }
  }

  void _pile(Canvas c, ui.Image im, double x, double y, double s, double ay) {
    c.save();
    c.translate(x, y);
    c.scale(s);
    _pic(c, im, im.width / 2, im.height / 2, .5, ay);
    c.restore();
  }

  void _placeItems(Canvas c, List<_Item> items, double hw, double hh) {
    for (final b in world.cabins) {
      if (!_cabinSeen(b, hw, hh)) continue;
      for (final g in b.gates) {
        items.add(_Item(g.y, (c) => _drawStruct(c, g)));
      }
      final v = _cabinViews[b]!;
      items.add(_Item(5e8, (c) {
        if (v.alpha > .99) {
          c.drawPicture(v.roof);
          return;
        }
        c.saveLayer(Rect.fromCenter(center: Offset(b.x, b.y), width: b.w + 60, height: b.h + 60), Paint()..color = Color.fromRGBO(0, 0, 0, v.alpha));
        c.drawPicture(v.roof);
        c.restore();
      }));
    }
    for (final v in world.villages) {
      if ((v.x - camX).abs() > hw + 260 || (v.y - camY).abs() > hh + 260) continue;
      final rng = mulberry(v.seed);
      if (v.cult) {
        for (var i = 0; i < 4; i++) {
          final a = i * tau / 4 + math.pi / 4, x = v.x + math.cos(a) * 128, y = v.y + math.sin(a) * 84;
          items.add(_Item(y, (c) {
            final g = _Pen(c);
            Offset o(double dx, double dy) => Offset(x + dx, y + dy);
            g
              ..oval(x, y + 6, 16, 6, 0, .3)
              ..poly([o(-12, 4), o(-8, -46), o(0, -64), o(8, -46), o(12, 4)], 0x1c1216)
              ..poly([o(0, -64), o(8, -46), o(12, 4), o(0, 4)], 0x3a2630)
              ..line(x - 4, y - 40, x, y - 22, 2, 0xff5a1f, .85)
              ..line(x, y - 22, x - 3, y - 6, 2, 0xff5a1f, .85);
          }));
        }
        items.add(_Item(v.y, (c) {
          _pile(c, art.things['vfire']!, v.x, v.y, 1, .6);
          _flames(c, v.x, v.y, .5, const [Color(0xffc24bff), Color(0xffff4a1a)], v.id);
        }));
        continue;
      }
      final a0 = rng() * tau;
      for (var i = 0; i < 3; i++) {
        final a = a0 + i * tau / 3 + (rng() - .5) * .4, d = 110 + rng() * 25, s = .85 + rng() * .25, x = v.x + math.cos(a) * d, y = v.y + math.sin(a) * d * .8;
        items.add(_Item(y, (c) => _pile(c, art.things['tipi']!, x, y, s, .92)));
      }
      items.add(_Item(v.y, (c) {
        _pile(c, art.things['vfire']!, v.x, v.y, 1, .6);
        _flames(c, v.x, v.y, .42, const [null, null], v.id);
      }));
    }
    final v = world.vendor;
    if (v != null) _vendorItems(c, items, v, hw, hh);
  }

  /// Where the vendor is drawn: aboard, exactly where his boat is.
  Offset _vendorAt(Vendor v) {
    final f = _floats[v];
    return v.sailing && f != null ? Offset(f.x, f.y) : Offset(v.x, v.y);
  }

  void _vendorItems(Canvas c, List<_Item> items, Vendor v, double hw, double hh) {
    final f = _floats[v], bx = f?.x ?? v.bx, by = f?.y ?? v.by, at = _vendorAt(v), x = at.dx, y = at.dy;
    void him(Canvas c) {
      final cx = math.cos(v.facing), side = cx.abs() > math.sin(v.facing).abs(), im = art.spr['survivor_${side ? 'side' : math.sin(v.facing) > 0 ? 'front' : 'back'}']!;
      final b = math.sin(t * (v.walking ? 9 : 2.4)), lift = v.walking ? b.abs() * 3 : 0.0;
      c.save();
      c.translate(x, y + 10 - lift);
      if (v.walking) c.rotate(b * .05);
      c.scale(side && cx > 0 ? -1 : 1, v.walking ? 1 : 1 + .025 * b);
      _pic(c, im, 46.0 * im.width / im.height, 46, .5, .98);
      c.restore();
      final dark = IslandGame.darkness(world.clock) / .74;
      if (dark > .05) {
        final lx = x + (cx < 0 ? -15 : 15), ly = y - 8;
        c.drawCircle(Offset(lx, ly), 26, Paint()..shader = ui.Gradient.radial(Offset(lx, ly), 26, [Color.fromRGBO(255, 190, 90, .6 * dark), const Color(0x00ffbe5a)]));
        c.drawRRect(RRect.fromLTRBR(lx - 4, ly - 6, lx + 4, ly + 6, const Radius.circular(2)), Paint()..color = const Color(0xff2a1d14));
        c.drawRRect(RRect.fromLTRBR(lx - 2.5, ly - 4, lx + 2.5, ly + 4, const Radius.circular(1.5)), Paint()..color = const Color(0xffffd98a));
      }
      final p = _label('${traders[v.type]!.emoji} ${v.name}', 14);
      p.paint(c, Offset(x - p.width / 2, y - 62));
      if (v.st == VendorState.trade) {
        final e = _label('❗', 20);
        e.paint(c, Offset(x - e.width / 2, y - 88 + math.sin(t * 5) * 3));
      }
    }

    final aboard = v.sailing && f != null;
    if (f != null && _onScreen(bx, by, hw + 60, hh + 60)) {
      items.add(_Item(by - (v.sailing ? 4 : 0), (c) {
        final (bob, lean) = _sway(f, false, true);
        _boatShadow(c, DropKind.boat, f);
        c.save();
        c.translate(bx, by + bob);
        c.rotate(lean);
        _boatPic(c, DropKind.boat, f.view, f.flip, f: f, riders: aboard ? 1 : 0, draw: (_, feet) {
          c.save();
          c.translate(feet.dx - x, feet.dy - 10 - y);
          him(c);
          c.restore();
        });
        c.restore();
      }));
    }
    if (aboard || !_onScreen(x, y, hw, hh)) return;
    _shadowAt(c, x, y + 8, .9, .5);
    items.add(_Item(y, him));
  }

  /// What lies around a loot spot.
  void _spotItems(List<_Item> items, Loot l) {
    final rng = mulberry(l.seed), list = _spotDecor[l.b] ?? _spotDecor['f']!, n = 6 + (rng() * 4).floor();
    for (var i = 0; i < n; i++) {
      final a = rng() * tau, d = math.sqrt(rng()) * 70, name = list[(rng() * list.length).floor()], x = l.x + math.cos(a) * d, y = l.y + math.sin(a) * d * .75, s = .85 + rng() * .5;
      items.add(_Item(y, (c) => _pile(c, name == 'flower' ? art.flower : art.things[name]!, x, y, s, .88)));
    }
  }

  void _stepCabinViews(double dt) {
    for (final e in _cabinViews.entries) {
      final b = e.key, v = e.value, inside = b.inside(me.x, me.y, 4);
      v.alpha += ((inside ? .08 : 1) - v.alpha) * math.min(1, dt * 6);
      for (final w in v.windows) {
        var to = 0.0;
        if (inside) {
          final across = w.ix == 0 ? me.x - w.cx : me.y - w.cy, deep = (me.x - w.cx) * w.ix + (me.y - w.cy) * w.iy;
          to = _clamp(across * w.reach / math.max(deep, 50), -110, 110);
        }
        w.lean += (to - w.lean) * math.min(1, dt * 5);
      }
      if (v.alpha > .6 && hypot(v.chx - camX, v.chy - camY) < 1200 && _r.nextDouble() < dt * 2.4) _emit(_smoke, v.chx + _rnd(-4, 4), v.chy - 8, _rnd(2, 12), _rnd(-36, -22), 2.6, .08, .5, 0xd2d2d2, .3);
    }
  }

  /// Anyone brushing past a berry bush sets it rustling.
  void _rustle(double x, double y, double speed) {
    if (speed < 25) return;
    for (final r in world.resNear(x, y, 1)) {
      if (r.kind != ResKind.bush || r.hp <= 0 || hypot(r.x - x, r.y - y) > 30 || t - (_rustled[r] ?? -9) < .7) continue;
      _rustled[r] = t;
      _view(r).shake = .25;
      sound?.play('rustle', r.x - me.x, r.y - me.y);
      for (var i = 0; i < 4; i++) {
        final a = _rnd(0, tau), v = _rnd(70, 150);
        _emit(_under, r.x, r.y - 14, math.cos(a) * v, math.sin(a) * v - 70, _rnd(.45, .8), .09, .03, const [0x5fae3c, 0x7cb342, 0x4a9a3a][i % 3], 1, 260);
      }
    }
  }

  /// What the campfire you stand at needs.
  void _fireTip(Canvas c) {
    if (me.down) return;
    final f = world.fireNear(me.x, me.y, 80);
    if (f == null) return;
    final per = 15 * me.cls.feed, need = fuelMax(f.lvl) - f.fuel;
    final s = [if (need > per * .5) '🪵 ×${(need / per).ceil()} to refuel', f.lvl < fireMax ? '⬆ Level ${f.lvl + 1}: ${fireUp(f.lvl).$1.emoji} ×${fireUp(f.lvl).$2}' : 'Fire is at its highest level'].join('\n');
    final p = _label(s, 14);
    p.paint(c, Offset(f.x - p.width / 2, f.y - 78 - p.height));
  }
}

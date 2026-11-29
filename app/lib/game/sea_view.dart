// Boats, sharks, fish pools and storms; and bullets, turrets, totems and blasts.
part of 'island_game.dart';

/// Something that moves by itself, drawn between two steps of the rules.
class _Float {
  _Float(this.x, this.y, this.a, this.ph)
      : px = x,
        py = y;
  final double ph;
  double px, py, x, y, a, flip = 1, wake = 0, speed = 0, row = 0, rowing = 0; // row: where the oars are in their stroke; rowing: 0 at rest, 1 at full swing
  bool leaving = false;
}

class _Blast {
  _Blast(this.x, this.y, this.r, this.col);
  final double x, y, r;
  final Color col;
  double t = 0;
}

const _boatLen = {DropKind.boat: 106.0, DropKind.sloop: 132.0, DropKind.galleon: 166.0};


/// The rowing boat's oars, back and front: where the picture goes on the boat's, and the point it turns around.
const _oars = [(102.0, 79.0, 115.0, 100.0), (195.0, 89.0, 209.0, 111.0)];
const _oarK = 106 / 288;

extension _SeaPictures on IslandGame {
  void _beforeTick() {
    for (final f in _floats.values) {
      f.px = f.x;
      f.py = f.y;
    }
    for (final b in world.boats) {
      final f = _floats[b];
      if (f == null) continue;
      f.px = b.x;
      f.py = b.y;
    }
    final v = world.vendor, vf = v == null ? null : _floats[v];
    if (vf != null) {
      vf.px = v!.bx;
      vf.py = v.by;
    }
    for (final s in world.sharks) {
      final f = _floats[s];
      if (f == null) continue;
      f.px = s.x;
      f.py = s.y;
    }
  }

  void _stepFloats(double dt, double u) {
    _Float step(Object o, double x, double y, double a) {
      final f = _floats[o] ??= _Float(x, y, a, _rnd(0, tau)), ox = f.x, oy = f.y;
      f.x = f.px + (x - f.px) * u;
      f.y = f.py + (y - f.py) * u;
      f.a += angDiff(a, f.a) * math.min(1, dt * 8);
      if (dt > 0) f.speed += (hypot(f.x - ox, f.y - oy) / dt - f.speed) * math.min(1, dt * 6);
      final cx = math.cos(f.a);
      if (cx < -.2) f.flip = -1;
      if (cx > .2) f.flip = 1;
      return f;
    }

    for (final b in world.boats) {
      final f = step(b, b.x, b.y, b.angle), len = _boatLen[b.kind]!;
      if (f.speed > 40 && (f.wake -= dt) <= 0) {
        f.wake = .06;
        final bx = f.x - math.cos(f.a) * len * .4, by = f.y - math.sin(f.a) * len * .4;
        for (final s in const [-1.0, 1.0]) {
          _emit(_under, bx - math.sin(f.a) * s * 14, by + math.cos(f.a) * s * 14, -math.sin(f.a) * s * 22, math.cos(f.a) * s * 22, 1.1, .12, .4, 0xffffff, .4);
        }
      }
    }
    for (final b in world.boats) {
      final f = _floats[b]!;
      if (b.kind == DropKind.boat) _row(f, dt, b.riders.isNotEmpty && f.speed > 20, b.riders.length > 1);
    }
    final v = world.vendor;
    if (v != null) {
      final f = step(v, v.bx, v.by, v.ba);
      _row(f, dt, v.sailing && f.speed > 20, false);
    }
    for (final s in world.sharks) {
      final f = step(s, s.x, s.y, s.facing);
      if (s.out >= 0 && !f.leaving) {
        f.leaving = true;
        _splash(s.x, s.y, true);
      }
      if ((f.wake -= dt) <= 0) {
        f.wake = .09;
        _emit(_under, f.x - math.cos(f.a) * 46, f.y - math.sin(f.a) * 46, _rnd(-8, 8), _rnd(-8, 8), .9, .1, .35, 0xffffff, .35);
      }
    }
    if (_floats.length > world.boats.length + world.sharks.length + (v == null ? 0 : 1)) {
      final live = <Object>{...world.boats, ...world.sharks, ?v};
      _floats.removeWhere((o, _) => !live.contains(o));
    }
    _blasts.removeWhere((b) => (b.t += dt) > .5);
    final b = me.boat;
    if (b != null && b.storm) {
      if ((_boltT -= dt) <= 0) {
        _boltT = _rnd(4, 11);
        _flash = .22;
        _shake = math.max(_shake, .25);
        sound?.play('boom', 700, 400);
      }
      final hw = _size.width / zoom / 2, hh = _size.height / zoom / 2;
      for (var i = 0; i < 4; i++) {
        _emit(_over, camX + _rnd(-hw, hw), camY + _rnd(-hh, hh), -140, 520, .45, .05, .05, 0xbfd8ff, .55);
      }
      if (_r.nextDouble() < dt * 14) _emit(_under, camX + _rnd(-280, 280), camY + _rnd(-280, 280), _rnd(-30, 30), _rnd(-20, 20), 1.1, .12, .5, 0xffffff, .5);
    }
    _flash = math.max(0, _flash - dt);
    if (_r.nextDouble() < dt * 30) {
      for (final l in world.lava) {
        if (hypot(l.x - camX, l.y - camY) > 900) continue;
        final a = _rnd(0, tau), d = _rnd(0, l.r * .7);
        _emit(_over, l.x + math.cos(a) * d, l.y + math.sin(a) * d * .8, _rnd(-10, 10), _rnd(-60, -25), _rnd(.6, 1.2), .08, .01, 0xff8a30, 1);
      }
    }
  }

  void _row(_Float f, double dt, bool on, bool both) {
    f.rowing += ((on ? 1 : 0) - f.rowing) * math.min(1, dt * 6);
    if (!on) return;
    final was = f.row;
    f.row = (f.row + dt * 5.2 * _clamp(f.speed / 190, .6, 1.2)) % tau;
    if (!(was < 4.9 && f.row >= 4.9)) return; // the blades dip in
    for (final o in both ? _oars : _oars.skip(1)) {
      final dx = (o.$3 - 144) * _oarK + 14, dy = (o.$4 + 66 - 96) * _oarK * f.flip, c = math.cos(f.a), s = math.sin(f.a);
      _burst(_under, f.x + dx * c - dy * s, f.y + dx * s + dy * c, 4, 0xdff4ff, 46, .1);
    }
  }

  /// The rowing boat, with its bow to the right: one person moves the front oar, two move both.
  void _rowBoat(Canvas c, _Float? f, bool both, [Paint? p]) {
    final im = art.spr['boat_hull']!;
    _pic(c, im, im.width * _oarK, im.height * _oarK, .5, .5, p);
    for (final (i, (x, y, px, py)) in _oars.indexed) {
      final on = f == null || i == 0 && !both ? 0.0 : f.rowing, oar = art.spr['oar$i']!, ph = f?.row ?? 0;
      c.save();
      c.translate((px - 144) * _oarK, (py - 96.5) * _oarK);
      c.rotate(math.sin(ph) * .5 * on); // forward, then back through the water
      c.scale(1, 1 - math.max(0, -math.cos(ph)) * .26 * on); // out of the water on the way forward
      c.translate((x - px) * _oarK, (y - py) * _oarK);
      _pic(c, oar, oar.width * _oarK, oar.height * _oarK, 0, 0, p);
      c.restore();
    }
  }

  void _splash(double x, double y, [bool big = false]) {
    sound?.play('splash', x - me.x, y - me.y);
    _burst(_under, x, y, big ? 22 : 10, 0xdff4ff, big ? 190 : 110, .2);
  }

  void _drawPools(Canvas c, double hw, double hh) {
    for (final q in world.pools) {
      if (!_onScreen(q.x, q.y, hw, hh)) continue;
      final col = Color(const [0xff9fd8ff, 0xffc79bff, 0xffffd54f][q.kind - 1]), o = Offset(q.x, q.y);
      c.drawOval(Rect.fromCenter(center: o, width: 108, height: 68), Paint()..color = const Color(0x612fa3c9));
      for (var i = 0; i < 2; i++) {
        final ph = (t * .5 + i * .5 + q.x * .01) % 1;
        c.drawOval(Rect.fromCenter(center: o, width: 80 * (.3 + ph * .9), height: 50 * (.3 + ph * .9)), Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = col.withValues(alpha: .8 * (1 - ph)));
      }
      for (var i = 0; i < math.min(3, q.left); i++) {
        final a = t * (.7 + i * .15) + i * 2.1 + q.y, x = q.x + math.cos(a) * 26, y = q.y + math.sin(a) * 14;
        c.save();
        c.translate(x, y);
        c.rotate(math.atan2(math.cos(a) * 14, -math.sin(a) * 26));
        final p = Paint()..color = const Color(0xb30d3a52);
        c.drawOval(Rect.fromCenter(center: Offset.zero, width: 20, height: 9), p);
        c.drawPath(Path()..addPolygon([const Offset(-8, 0), Offset(-16, -5 + math.sin(t * 9 + i) * 2), Offset(-16, 5 + math.sin(t * 9 + i) * 2)], true), p);
        c.restore();
      }
      if (q.kind == 3 && _r.nextDouble() < .1) _emit(_over, q.x + _rnd(-40, 40), q.y + _rnd(-24, 24), 0, -14, .7, .1, 0, 0xffe082, 1);
    }
  }

  void _boatItems(List<_Item> items, double hw, double hh) {
    for (final b in world.boats) {
      final f = _floats[b];
      if (f != null && _onScreen(f.x, f.y, hw + 100, hh + 100)) items.add(_Item(f.y - 40, (c) => _drawBoat(c, b, f)));
    }
    for (final s in world.sharks) {
      final f = _floats[s];
      if (f != null && _onScreen(f.x, f.y, hw + 60, hh + 60)) items.add(_Item(f.y - 60, (c) => _drawShark(c, s, f)));
    }
  }

  void _drawBoat(Canvas c, Boat b, _Float f) {
    final im = art.spr[b.kind.name]!, len = _boatLen[b.kind]!, h = len * im.height / im.width, k = _clamp(b.life / b.def.life, 0, 1);
    final bob = math.sin(t * (b.storm ? 3.4 : 1.6) + f.ph) * (b.storm ? 6 : 1.5), wob = b.storm ? math.sin(t * 2.6 + f.ph) * .09 + math.sin(t * 6.1 + f.ph * 2) * .035 : 0.0;
    final p = Paint()..filterQuality = FilterQuality.medium;
    if (k < .6) p.colorFilter = ColorFilter.mode(Color.lerp(const Color(0xff7a6a5c), const Color(0xffffffff), k / .6)!, BlendMode.modulate);
    c.drawOval(Rect.fromCenter(center: Offset(f.x, f.y + 8), width: len * .95, height: len * .42), Paint()..color = const Color(0x40041a2b));
    c.save();
    c.translate(f.x, f.y + bob);
    if (b.kind == DropKind.boat) {
      c.rotate(f.a + wob);
      c.scale(1, f.flip);
      _rowBoat(c, f, b.riders.length > 1, p);
    } else {
      c.rotate(wob);
      c.scale(f.flip, 1);
      _pic(c, im, len, h, .5, .8, p);
    }
    c.restore();
    final x = f.x - math.cos(f.a) * len * .55, y = f.y - math.sin(f.a) * len * .55 + 4;
    c.drawRRect(RRect.fromLTRBR(x - 21, y - 1, x + 21, y + 6, const Radius.circular(3)), Paint()..color = const Color(0xa6000000));
    c.drawRRect(RRect.fromLTRBR(x - 20, y, x - 20 + 40 * k, y + 5, const Radius.circular(2)), Paint()..color = Color(k > .5 ? 0xff66bb6a : k > .2 ? 0xffffb74d : 0xffef5350));
  }

  void _drawShark(Canvas c, Shark s, _Float f) {
    final near = _clamp(1.6 - hypot(f.x - me.x, f.y - me.y) / 420, 0, 1), up = s.bite > 0 ? math.sin(s.bite / .4 * math.pi) : 0.0;
    final a = s.out < 0 ? 1.0 : _clamp(1 - s.out / sharkLeave, 0, 1), sway = math.sin(t * 5 + f.ph);
    c.save();
    c.translate(f.x, f.y - up * 14 - (s.out >= 0 ? math.sin(math.min(1, s.out / .8) * math.pi) * 46 : 0));
    c.rotate(f.a);
    c.scale(.62 * (1 + up * .15));
    // the body shows darkly through the water; it comes clear when it leaps to bite
    final body = Paint()..color = Color.lerp(const Color(0xff0c2c40), const Color(0xff5d7484), math.max(up, s.out >= 0 ? a : 0))!.withValues(alpha: a * math.max(up, .25 + .5 * near));
    c.drawPath(
        Path()
          ..moveTo(118, 0)
          ..cubicTo(90, -40, 20, -44, -60, -14)
          ..lineTo(-96, -6)
          ..lineTo(-140, -38 + sway * 12)
          ..lineTo(-122, sway * 8)
          ..lineTo(-140, 38 + sway * 12)
          ..lineTo(-96, 6)
          ..lineTo(-60, 14)
          ..cubicTo(20, 44, 90, 40, 118, 0)
          ..close(),
        body);
    for (final sd in const [-1.0, 1.0]) {
      c.drawPath(Path()..addPolygon([Offset(38, 26 * sd), Offset(-12, 76 * sd), Offset(0, 24 * sd)], true), body);
    }
    if (near > .2 || up > 0) {
      for (final sd in const [-1.0, 1.0]) {
        c.drawCircle(Offset(84, 18 * sd), 4, Paint()..color = Color.fromRGBO(0, 0, 0, a * .8));
      }
    }
    c.restore();
    // the fin stays upright
    c.save();
    c.translate(f.x, f.y);
    c.scale(math.cos(f.a) < 0 ? -1 : 1, 1);
    c.drawPath(Path()..moveTo(16, 4)..quadraticBezierTo(0, -14, -14, -30 * a - 2)..quadraticBezierTo(-20, -8, -18, 4)..close(), Paint()..color = Color.fromRGBO(72, 92, 106, a));
    c.drawPath(Path()..moveTo(16, 4)..quadraticBezierTo(0, -14, -14, -30 * a - 2)..quadraticBezierTo(-8, -10, 2, 4)..close(), Paint()..color = Color.fromRGBO(108, 130, 145, a));
    c.drawOval(const Rect.fromLTWH(-26, 1, 48, 7), Paint()..color = Color.fromRGBO(255, 255, 255, .45 * a));
    c.restore();
  }

  // ---- guns and abilities ----
  void _zones(Canvas c) {
    for (final z in world.zones) {
      final col = z.totem ? const Color(0xff66e08a) : const Color(0xffffe082), k = math.min(1, z.ttl);
      c.drawCircle(Offset(z.x, z.y), z.r, Paint()..color = col.withValues(alpha: .1 * k));
      c.drawCircle(Offset(z.x, z.y), z.r * (.96 + .03 * math.sin(t * 4)), Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = col.withValues(alpha: .6 * k));
      final p = _label(z.totem ? '🪘' : '🏮', 34);
      p.paint(c, Offset(z.x - p.width / 2, z.y - p.height / 2 + math.sin(t * 3) * 3));
    }
  }

  void _turretItems(List<_Item> items) {
    for (final s in world.turrets) {
      items.add(_Item(s.y, (c) {
        _shadowAt(c, s.x, s.y + 8, 1, .5);
        c.save();
        c.translate(s.x, s.y);
        c.drawPath(Path()..addPolygon(const [Offset(-14, 10), Offset(14, 10), Offset(7, -16), Offset(-7, -16)], true), Paint()..color = const Color(0xff5a626b));
        c.drawPath(Path()..addPolygon(const [Offset(-14, 10), Offset(-2, 10), Offset(-2, -16), Offset(-7, -16)], true), Paint()..color = const Color(0xff7d8791));
        c.translate(0, -20);
        c.rotate(s.angle);
        c.drawRRect(RRect.fromLTRBR(0, -4, 28, 4, const Radius.circular(3)), Paint()..color = const Color(0xff2f353b));
        c.drawCircle(Offset.zero, 10, Paint()..color = const Color(0xff9aa3ad));
        c.drawCircle(Offset.zero, 4, Paint()..color = const Color(0xffffb347));
        c.restore();
      }));
    }
  }

  void _drawBullets(Canvas c) {
    for (final b in world.bullets) {
      final o = Offset(b.x + b.vx * _acc, b.y + b.vy * _acc), m = math.max(1, hypot(b.vx, b.vy)), d = Offset(b.vx / m, b.vy / m);
      if (b.kind == 1) {
        c.drawLine(o - d * 14, o + d * 12, Paint()
          ..color = const Color(0xffc9a66b)
          ..strokeWidth = 2.5);
        c.drawLine(o + d * 10, o + d * 17, Paint()
          ..color = const Color(0xffe0e0e0)
          ..strokeWidth = 4);
      } else {
        c.drawLine(o - d * 24, o, Paint()
          ..color = const Color(0x80ffd27a)
          ..strokeWidth = 3);
        c.drawLine(o - d * 7, o, Paint()
          ..color = const Color(0xfffff3c4)
          ..strokeWidth = 4);
      }
    }
    for (final b in _blasts) {
      final u = b.t / .5;
      c.drawCircle(Offset(b.x, b.y), b.r * (1 - math.pow(1 - u, 3)), Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 14 * (1 - u) + 1
        ..color = b.col.withValues(alpha: .9 * (1 - u)));
      c.drawCircle(Offset(b.x, b.y), b.r * u, Paint()..color = b.col.withValues(alpha: .25 * (1 - u)));
    }
  }

  void _stormSky(Canvas c) {
    if (_flash > 0) {
      c.drawRect(Offset.zero & _size, Paint()..color = Color.fromRGBO(223, 234, 255, .55 * _flash / .22));
    } else if (me.boat?.storm ?? false) {
      c.drawRect(Offset.zero & _size, Paint()..color = const Color(0x5206142a));
    }
  }
}

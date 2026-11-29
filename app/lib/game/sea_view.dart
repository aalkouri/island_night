// Boats, sharks, fish pools and storms; and bullets, turrets, totems and blasts.
part of 'island_game.dart';

/// Something that moves by itself, drawn between two steps of the rules.
class _Float {
  _Float(this.x, this.y, this.a, this.ph)
      : px = x,
        py = y;
  final double ph;
  double px, py, x, y, a, flip = 1, wake = 0, speed = 0, row = 0, rowing = 0; // row: where the oars are in their stroke; rowing: 0 at rest, 1 at full swing
  // (view: how a boat is seen: 0 from the side, 1 from behind, 2 from the front)
  int view = 0, mode = 0; // a shark: 0 just a fin, 1 leaping out, 2 swimming, 3 leaping back under
  double mt = 0;
  bool splashed = false;
}

class _Blast {
  _Blast(this.x, this.y, this.r, this.col);
  final double x, y, r;
  final Color col;
  double t = 0;
}

const _boatLen = {DropKind.boat: 106.0, DropKind.sloop: 132.0, DropKind.galleon: 166.0};

/// A boat seen from one way: its picture, how tall it is drawn, where its middle is in it, the top of what is nearest to you
/// (it hides the riders from there down, so that they stand inside) and where the riders' feet are. All as parts of the picture.
class _BoatLook {
  const _BoatLook(this.pic, this.h, this.ay, this.rim, this.seats);
  final String pic;
  final double h, ay;
  final List<Offset> rim, seats;
}

const _flat1 = [Offset(0, .75), Offset(1, .75)], _flat2 = [Offset(0, .787), Offset(1, .787)], _flat3 = [Offset(0, .755), Offset(1, .755)];
const _boatLooks = {
  DropKind.boat: [
    _BoatLook('boat_hull', 71, .5, [Offset(0, .28), Offset(.1, .29), Offset(.15, .38), Offset(.22, .43), Offset(.3, .46), Offset(.42, .505), Offset(.55, .535), Offset(.7, .53), Offset(.8, .495), Offset(.9, .43), Offset(1, .36)], [Offset(.64, .76), Offset(.36, .72)]),
    _BoatLook('boat_back', 98, .55, _flat3, [Offset(.5, .91), Offset(.5, .62)]),
    _BoatLook('boat_front', 98, .5, [Offset(0, .42), Offset(.1, .5), Offset(.14, .57), Offset(.25, .655), Offset(.4, .73), Offset(.42, .69), Offset(.58, .69), Offset(.6, .73), Offset(.75, .655), Offset(.86, .57), Offset(.9, .5), Offset(1, .42)], [Offset(.5, .9), Offset(.5, .58)]),
  ],
  DropKind.sloop: [
    _BoatLook('sloop', 145, .8, [Offset(0, .67), Offset(.05, .685), Offset(.12, .71), Offset(.22, .745), Offset(.32, .76), Offset(.45, .762), Offset(.6, .74), Offset(.71, .7), Offset(.74, .66), Offset(.85, .615), Offset(.93, .58), Offset(1, .54)], [Offset(.28, .88), Offset(.68, .84), Offset(.46, .88)]),
    _BoatLook('sloop_back', 154, .74, _flat2, [Offset(.5, .91), Offset(.27, .82), Offset(.73, .82)]),
    _BoatLook('sloop_front', 154, .72, [Offset(0, .6), Offset(.06, .64), Offset(.1, .67), Offset(.2, .725), Offset(.35, .775), Offset(.45, .8), Offset(.55, .8), Offset(.65, .775), Offset(.8, .725), Offset(.9, .67), Offset(.94, .64), Offset(1, .6)], [Offset(.5, .91), Offset(.27, .83), Offset(.73, .83)]),
  ],
  DropKind.galleon: [
    _BoatLook('galleon', 182, .8, [Offset(0, .625), Offset(.27, .67), Offset(.29, .692), Offset(.43, .7), Offset(.48, .768), Offset(.7, .745), Offset(.755, .68), Offset(.91, .62), Offset(1, .54)], [Offset(.59, .87), Offset(.37, .8), Offset(.82, .775), Offset(.49, .85)]),
    _BoatLook('galleon_back', 206, .78, _flat1, [Offset(.5, .845), Offset(.26, .81), Offset(.74, .81), Offset(.5, .7)]),
    _BoatLook('galleon_front', 206, .76, [Offset(0, .63), Offset(.08, .66), Offset(.12, .71), Offset(.2, .755), Offset(.3, .775), Offset(.42, .785), Offset(.46, .745), Offset(.54, .745), Offset(.58, .785), Offset(.7, .775), Offset(.8, .755), Offset(.88, .71), Offset(.92, .66), Offset(1, .63)], [Offset(.5, .86), Offset(.25, .81), Offset(.75, .81), Offset(.5, .7)]),
  ],
};

/// The rowing boat's oars, back and front: where the picture goes on the boat's, and the point it turns around.
const _oars = [(102.0, 79.0, 115.0, 100.0), (195.0, 89.0, 209.0, 111.0)];
const _oarK = 106 / 288;

/// The same two on the far side: the point each turns around, and how much shorter it looks from here.
const _farOars = [(112.0, 12.0), (194.0, 30.0)], _farK = .8;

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
      final sn = math.sin(f.a);
      if (f.view == 0 ? cx.abs() < sn.abs() * .8 : cx.abs() <= sn.abs() * 1.25) {
        f.view = sn > 0 ? 2 : 1;
      } else {
        f.view = 0;
      }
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
      _stepShark(s, f, dt);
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
      final far = _farOars[_oars.indexOf(o)], fx = (far.$1 - 144) * _oarK + 14, fy = (far.$2 - 66 * _farK - 96) * _oarK * f.flip;
      _burst(_under, f.x + fx * c - fy * s, f.y + fx * s + fy * c, 4, 0xdff4ff, 46, .1);
    }
  }

  /// A boat around its middle, with its riders (if any) standing inside. [draw] draws the rider whose feet are at a place.
  void _boatPic(Canvas c, DropKind kind, int view, double flip, {Paint? p, _Float? f, bool both = false, int riders = 0, void Function(int i, Offset feet)? draw}) {
    final look = _boatLooks[kind]![view], im = art.spr[look.pic]!, h = look.h, w = h * im.width / im.height, side = view == 0, fx = side ? flip : 1.0;
    Offset at(Offset o) => Offset((o.dx - .5) * w, (o.dy - look.ay) * h);
    void flipped(VoidCallback f) {
      c.save();
      c.scale(fx, 1);
      f();
      c.restore();
    }

    flipped(() {
      _pic(c, im, w, h, .5, look.ay, p);
      if (kind == DropKind.boat && side) _sideOars(c, f, both, true, p);
    });
    if (riders > 0) {
      final seats = [for (var i = 0; i < math.min(riders, look.seats.length); i++) (i, at(look.seats[i]))]..sort((a, b) => a.$2.dy.compareTo(b.$2.dy));
      for (final (i, o) in seats) {
        draw!(i, Offset(o.dx * fx, o.dy));
      }
      flipped(() {
        c.clipPath(Path()..addPolygon([for (final o in look.rim) at(o), at(const Offset(1, 1.02)), at(const Offset(0, 1.02))], true));
        _pic(c, im, w, h, .5, look.ay, p);
      });
    }
    if (kind != DropKind.boat) return;
    if (side) return flipped(() => _sideOars(c, f, both, false, p));
    for (final (i, (x, y)) in (view == 1 ? const [(.13, .36), (.05, .56)] : const [(.13, .28), (.05, .47)]).indexed) {
      final on = f == null || i == 0 && !both ? 0.0 : f.rowing, oar = art.spr['oar1']!, ph = f?.row ?? 0, o = at(Offset(x, y)), fwd = view == 1 ? -1 : 1;
      for (final s in const [-1.0, 1.0]) {
        c.save();
        c.translate(-o.dx * s, o.dy);
        c.scale(s, 1);
        c.rotate(-1.15 - math.sin(ph) * .5 * on * fwd); // out to the side, forward and back through the water
        c.scale(1, 1 - math.max(0, -math.cos(ph)) * .26 * on); // out of the water on the way forward
        _pic(c, oar, oar.width * _oarK, oar.height * _oarK, .5, .2, p);
        c.restore();
      }
    }
  }

  /// The rowing boat's oars from the side, on its far or its near side: one person moves the front one, two move both.
  void _sideOars(Canvas c, _Float? f, bool both, bool far, Paint? p) {
    for (final (i, (x, y, px, py)) in _oars.indexed) {
      final on = f == null || i == 0 && !both ? 0.0 : f.rowing, oar = art.spr['oar$i']!, ph = f?.row ?? 0;
      c.save();
      c.translate(((far ? _farOars[i].$1 : px) - 144) * _oarK, ((far ? _farOars[i].$2 : py) - 96.5) * _oarK);
      c.scale(1, far ? -_farK : 1);
      c.rotate(math.sin(ph) * .5 * on); // forward, then back through the water
      c.scale(1, 1 - math.max(0, -math.cos(ph)) * .26 * on); // out of the water on the way forward
      c.translate((x - px) * _oarK, (y - py) * _oarK);
      _pic(c, oar, oar.width * _oarK, oar.height * _oarK, 0, 0, p);
      c.restore();
    }
  }

  /// What the sea does to a boat: how far it is lifted and how it leans. The rowing boat also turns a little towards where it is going.
  (double, double) _sway(_Float f, bool storm, bool small) {
    final bob = math.sin(t * (storm ? 3.4 : 1.6) + f.ph) * (storm ? 6 : 1.5), wob = storm ? math.sin(t * 2.6 + f.ph) * .09 + math.sin(t * 6.1 + f.ph * 2) * .035 : math.sin(t * 1.3 + f.ph) * .012;
    final ahead = f.view == 1 ? -math.pi / 2 : f.view == 2 ? math.pi / 2 : f.flip > 0 ? 0.0 : math.pi;
    return (bob, wob + (small ? angDiff(f.a, ahead) * .25 : 0));
  }

  void _boatShadow(Canvas c, DropKind kind, _Float f) {
    final len = _boatLen[kind]!, look = _boatLooks[kind]![f.view], im = art.spr[look.pic]!, w = look.h * im.width / im.height;
    final r = f.view == 0 ? Rect.fromCenter(center: Offset(f.x, f.y + 8), width: len * .95, height: len * .42) : Rect.fromCenter(center: Offset(f.x, f.y + (1 - look.ay) * look.h - w * .42), width: w * 1.1, height: w);
    c.drawOval(r, Paint()..color = const Color(0x40041a2b));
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
      if (f != null && _onScreen(f.x, f.y, hw + 100, hh + 160)) items.add(_Item(f.y - 40, (c) => _drawBoat(c, b, f)));
    }
    for (final s in world.sharks) {
      final f = _floats[s];
      if (f != null && _onScreen(f.x, f.y, hw + 60, hh + 60)) items.add(_Item(f.y - 60, (c) => _drawShark(c, s, f)));
    }
  }

  void _drawBoat(Canvas c, Boat b, _Float f) {
    final len = _boatLen[b.kind]!, k = _clamp(b.life / b.def.life, 0, 1);
    final (bob, lean) = _sway(f, b.storm, b.kind == DropKind.boat);
    final p = Paint()..filterQuality = FilterQuality.medium;
    if (k < .6) p.colorFilter = ColorFilter.mode(Color.lerp(const Color(0xff7a6a5c), const Color(0xffffffff), k / .6)!, BlendMode.modulate);
    final riders = [for (final id in b.riders) ...world.players.where((q) => q.id == id)];
    _boatShadow(c, b.kind, f);
    c.save();
    c.translate(f.x, f.y + bob);
    c.rotate(lean);
    _boatPic(c, b.kind, f.view, f.flip, p: p, f: f, both: riders.length > 1, riders: riders.length, draw: (i, feet) {
      final w = _who[riders[i].id];
      if (w == null) return;
      w.seat = Offset(f.x + feet.dx - w.x, f.y + bob + feet.dy - 10 - w.y); // where they are seen, from where they are
      c.save();
      c.translate(feet.dx - w.x, feet.dy - 10 - w.y);
      _drawPlayer(c, riders[i]);
      c.restore();
    });
    c.restore();
    if (me.boat == b) return; // your own boat's bar is beside you
    final x = f.view == 0 ? f.x - math.cos(f.a) * len * .55 : f.x, y = f.view == 0 ? f.y - math.sin(f.a) * len * .55 + 4 : f.y + len * .35;
    c.drawRRect(RRect.fromLTRBR(x - 21, y - 1, x + 21, y + 6, const Radius.circular(3)), Paint()..color = const Color(0xa6000000));
    c.drawRRect(RRect.fromLTRBR(x - 20, y, x - 20 + 40 * k, y + 5, const Radius.circular(2)), Paint()..color = Color(k > .5 ? 0xff66bb6a : k > .2 ? 0xffffb74d : 0xffef5350));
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
      final o = Offset(b.x + b.vx * _acc, b.y + b.vy * _acc + (b.kind == 3 ? gunUp : b.kind == 4 ? -30 : 0)), m = math.max(1, hypot(b.vx, b.vy)), d = Offset(b.vx / m, b.vy / m);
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

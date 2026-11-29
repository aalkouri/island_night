// Small things that make the game feel right: the tool in the hand, swing streaks, reloading, fog, steam and smoke, what is being set down.
part of 'island_game.dart';

const _classTool = {
  'forester': 'axe', 'marine': 'gun', 'tech': 'flare', 'scout': 'dagger', 'miner': 'pick', 'pyro': 'torch', 'guard': 'shield', 'hunter': 'bow', 'duelist': 'sword', 'engineer': 'wrench',
  'shaman': 'staff', 'berserker': 'greataxe', 'sentinel': 'lantern', 'lucky': 'clover', 'pyromancer': 'fireorb', 'warden': 'banner', 'phantom': 'twindagger', 'legend': 'blade',
};
const _toolPivot = {'shield': (16.0, -17.0), 'bow': (24.0, 0.0), 'twindagger': (12.0, 0.0), 'fireorb': (26.0, 12.0), 'clover': (25.0, 14.0), 'flare': (22.0, 12.0), 'gun': (12.0, 11.0)};

class _Slash {
  _Slash(this.x, this.y, this.a, this.spear);
  final double x, y, a;
  final bool spear;
  double t = 0;
}

class _StructView {
  _StructView(this.t, this.hp);
  double t, hp, flash = 0, puff = 0;
}

extension _Feel on IslandGame {
  /// What each class always carries (FRONTS in public/game.js), drawn around the hand.
  void _classToolPic(Canvas c, String k) {
    void line(int col, double w, double x1, double y1, double x2, double y2) => c.drawLine(
        Offset(x1, y1),
        Offset(x2, y2),
        Paint()
          ..color = Color(0xff000000 | col)
          ..strokeWidth = w
          ..strokeCap = StrokeCap.round);
    void poly(int col, List<double> p) => c.drawPath(Path()..addPolygon([for (var i = 0; i < p.length; i += 2) Offset(p[i], p[i + 1])], true), Paint()..color = Color(0xff000000 | col));
    void circ(int col, double x, double y, double r) => c.drawCircle(Offset(x, y), r, Paint()..color = Color(0xff000000 | col));
    void rect(int col, double x, double y, double w, double h) => c.drawRect(Rect.fromLTWH(x, y, w, h), Paint()..color = Color(0xff000000 | col));
    Paint pen(int col, double w) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..color = Color(0xff000000 | col);
    final (px, py) = _toolPivot[k] ?? (12.0, 16.0);
    c.translate(-px, -py);
    switch (k) {
      case 'axe':
        line(0x7b4f24, 3, 10, 18, 30, 8);
        poly(0xcfd8dc, const [26, 2, 34, 6, 30, 14]);
      case 'gun':
        rect(0x37474f, 10, 8, 22, 6);
        rect(0x90a4ae, 26, 9, 8, 4);
      case 'flare':
        circ(0xfff59d, 22, 12, 4);
      case 'dagger':
        line(0xcfd8dc, 3, 12, 14, 30, 8);
        line(0x6d4c41, 4, 10, 15, 14, 13);
      case 'pick':
        line(0x7b4f24, 3, 10, 18, 30, 6);
        poly(0x90a4ae, const [24, -2, 38, 6, 33, 11, 22, 4]);
      case 'torch':
        line(0x6d4c41, 3, 10, 18, 26, 11);
        circ(0xff6d00, 29, 9, 6);
        circ(0xffee58, 29, 9, 3);
      case 'shield':
        circ(0x546e7a, 16, -17, 11);
        c.drawCircle(const Offset(16, -17), 11, pen(0x263238, 2));
        circ(0xb0bec5, 16, -17, 5);
      case 'bow':
        c.drawArc(Rect.fromCircle(center: const Offset(24, 0), radius: 17), -1.2, 2.4, false, pen(0x8d6e63, 3));
        line(0xeeeeee, 1, 24 + 17 * math.cos(1.2), -17 * math.sin(1.2), 24 + 17 * math.cos(1.2), 17 * math.sin(1.2));
      case 'sword':
        line(0xe0e0e0, 3, 12, 16, 36, 8);
        line(0xffd54f, 3, 13, 11, 15, 20);
      case 'wrench':
        line(0x9e9e9e, 4, 10, 18, 28, 8);
        circ(0xbdbdbd, 31, 7, 6);
        circ(0x37474f, 33, 6, 2.5);
      case 'staff':
        line(0x6d4c41, 3, 6, 22, 32, -8);
        circ(0x4db6ac, 33, -9, 5);
        circ(0xe0f7fa, 32, -10, 2);
      case 'greataxe':
        line(0x5d4037, 4, 6, 22, 30, 4);
        poly(0xb0bec5, const [24, -8, 40, 0, 38, 14, 26, 10]);
        poly(0xe57373, const [26, -4, 36, 1, 35, 9, 28, 7]);
      case 'lantern':
        line(0x6d4c41, 2, 12, 16, 22, 13);
        rect(0xffee58, 22, 8, 9, 11);
        c.drawRect(const Rect.fromLTWH(22, 8, 9, 11), pen(0x5d4037, 2));
      case 'clover':
        for (final (x, y) in const [(22.0, 8.0), (28.0, 8.0), (22.0, 14.0), (28.0, 14.0)]) {
          circ(0x66bb6a, x, y, 4);
        }
        line(0x2e7d32, 2, 25, 14, 20, 20);
      case 'fireorb':
        circ(0xff5722, 26, 12, 8);
        circ(0xffab00, 26, 12, 5);
        circ(0xfff59d, 26, 12, 2.5);
      case 'banner':
        line(0xbdbdbd, 3, 14, 18, 28, -10);
        poly(0xe53935, const [28, -10, 40, -6, 30, 1]);
      case 'twindagger':
        line(0xe0e0e0, 3, 12, 15, 30, 20);
        line(0xe0e0e0, 3, 12, -15, 30, -20);
      case 'blade':
        line(0xffe082, 8, 10, 16, 38, 6);
        line(0xfff59d, 4, 10, 16, 38, 6);
        line(0xffb300, 3, 12, 11, 15, 21);
    }
  }

  /// In the hand while nothing else is.
  void _held(Canvas c, Player p, _Who w, double h, double lift, double turn, double sy) {
    final k = _classTool[p.cls.id];
    if (k == null || w.fall > 0) return;
    final side = w.view == 'side', dir = side ? -w.flip : 1.0;
    c.save();
    c.translate(w.x + (side ? dir * .15 : .27) * h, w.y + 10 - lift - .27 * h * sy);
    c.rotate(turn - .35 * dir);
    c.scale(.85 * dir, .85);
    _classToolPic(c, k);
    c.restore();
  }

  void _reloadRing(Canvas c, Player p, _Who w) {
    final g = p.gun;
    if (g == null || p.reload <= 0 || p.down) return;
    final f = _clamp(1 - p.reload / g.reloadSec, 0, 1), o = Offset(w.x, w.y + 8), a = p.facing, out = math.sin(f * math.pi), wob = math.sin(f * 22) * 2 * out;
    Paint pen(int col) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = Color(col);
    c.drawCircle(o, 24, pen(0x73000000));
    c.drawArc(Rect.fromCircle(center: o, radius: 24), -math.pi / 2, tau * f, false, pen(0xf2ffd000));
    if (g == Gun.rifle) return; // nothing on the rifle moves
    final x = w.x + math.cos(a) * (14 + out * 14) - math.sin(a) * wob, y = w.y + math.sin(a) * (14 + out * 14) + math.cos(a) * wob + 2 + out * 4;
    final mag = RRect.fromLTRBR(x - 4, y - 7, x + 4, y + 7, const Radius.circular(2)); // the magazine slides out, wobbles and snaps back in
    c.drawRRect(mag, Paint()..color = const Color(0xffb8bec6));
    c.drawRRect(mag, pen(0xd9000000)..strokeWidth = 1.5);
    c.drawRect(Rect.fromLTWH(x - 3, y - 10, 6, 3.5), Paint()..color = const Color(0xffd9a441));
  }

  void _slash(_Who w) {
    final a = w.swingA, spear = w.tool == 'spear', d = spear ? 24.0 : 16.0;
    _slashes.add(_Slash(w.x + math.cos(a) * d, w.y + math.sin(a) * d, a, spear));
    if (spear) _burst(_over, w.x + math.cos(a) * 94, w.y + math.sin(a) * 94, 5, 0xffffff, 90, .08);
  }

  void _drawSlashes(Canvas c) {
    for (final s in _slashes) {
      final u = s.t / (s.spear ? .2 : .16), al = (s.spear ? .85 : .75) * (1 - u), p = Paint()..blendMode = BlendMode.plus;
      c.save();
      c.translate(s.x, s.y);
      c.rotate(s.a);
      if (s.spear) {
        c.drawPath(Path()..addPolygon(const [Offset(0, 0), Offset(68, -3), Offset(71, 0), Offset(68, 3)], true),
            p..shader = ui.Gradient.linear(Offset.zero, const Offset(70, 0), [const Color(0x00ffffff), Color.fromRGBO(255, 255, 255, al * .7), Color.fromRGBO(255, 255, 255, al)], const [0, .7, 1]));
      } else {
        c.scale(.75 + .25 * u);
        p
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round;
        c.drawArc(Rect.fromCircle(center: Offset.zero, radius: 52), -.75, 1.5, false, p
          ..strokeWidth = 7
          ..color = Color.fromRGBO(255, 255, 255, al));
        c.drawArc(Rect.fromCircle(center: Offset.zero, radius: 44), -.6, 1.2, false, p
          ..strokeWidth = 3
          ..color = Color.fromRGBO(255, 255, 255, al * .6));
      }
      c.restore();
    }
  }

  // ---- what you have built ----
  void _stepStructViews(double dt) {
    for (final s in world.structs) {
      if (s.kind == StructKind.cwall) continue;
      final v = _sv[s] ??= _StructView(_structsSeen ? 0 : 1, s.hp);
      v.t = math.min(1, v.t + dt * 4);
      v.flash = s.hp < v.hp ? .12 : math.max(0, v.flash - dt);
      v.hp = s.hp;
      if ((s.x - camX).abs() > 900 || (s.y - camY).abs() > 900) continue;
      if (s.kind == StructKind.flame && s.firing > 0) {
        for (var i = 0; i < 3; i++) {
          final a = s.angle + _rnd(-.28, .28), sp = _rnd(230, 330);
          _emit(_over, s.x + math.cos(s.angle) * 34, s.y - 30 + math.sin(s.angle) * 34, math.cos(a) * sp, math.sin(a) * sp, _rnd(.35, .6), .12, .4, i == 0 ? 0xffe082 : 0xff7a1a, .75);
        }
      }
      if (s.kind == StructKind.pot && (v.puff -= dt) <= 0) {
        v.puff = .22;
        _emit(_smoke, s.x + _rnd(-8, 8), s.y - 34, _rnd(-6, 6), _rnd(-30, -16), 1.3, .12, .4, 0xffffff, .28);
      } else if (s.kind == StructKind.smelter && s.queue > 0 && (v.puff -= dt) <= 0) {
        v.puff = .16;
        _emit(_smoke, s.x - 16 + _rnd(-3, 3), s.y - 52, _rnd(-8, 8), _rnd(-40, -22), 1.4, .14, .45, 0x888888, .35);
        if (_r.nextBool()) _emit(_over, s.x - 16 + _rnd(-4, 4), s.y - 52, _rnd(-14, 14), _rnd(-70, -40), .6, .06, .01, 0xffb347, 1, 60);
      }
    }
    _structsSeen = true;
    if (_sv.length > world.structs.length) {
      final live = world.structs.toSet();
      _sv.removeWhere((s, _) => !live.contains(s));
    }
  }

  void _stationGlow(Canvas c, double hw, double hh) {
    for (final s in world.structs) {
      if (s.kind != StructKind.smelter || !_onScreen(s.x, s.y, hw, hh)) continue;
      final on = s.queue > 0, r = 64 * (on ? 1.2 + math.sin(t * 14) * .08 : .5);
      c.drawImageRect(art.glow, const Rect.fromLTWH(0, 0, 128, 128), Rect.fromCircle(center: Offset(s.x, s.y - 8), radius: r),
          Paint()..blendMode = BlendMode.plus..colorFilter = ColorFilter.mode(Color.fromRGBO(255, 138, 28, on ? .75 : .12), BlendMode.modulate));
    }
  }

  // ---- weather and edges ----
  void _fog(Canvas c, double w, double h) {
    final nk = IslandGame.darkness(world.clock) / .74;
    if (nk <= .05 || me.boat != null) return;
    final p = Paint()..colorFilter = ColorFilter.mode(const Color(0xff9db4dc).withValues(alpha: .07 * nk), BlendMode.modulate);
    for (var i = 0; i < 6; i++) {
      final r = math.max(w, h) * .6 * (.7 + .12 * (i % 4)), sp = .05 + .021 * i, ph = i * 1.7;
      c.drawImageRect(art.glow, const Rect.fromLTWH(0, 0, 128, 128), Rect.fromCircle(center: Offset(w / 2 + math.sin(t * sp + ph) * w * .35 - camX * .15 % 50, h / 2 + math.cos(t * sp * .8 + ph) * h * .3), radius: r), p);
    }
  }

  void _vignette(Canvas c) {
    c.save();
    c.translate(_size.width / 2, _size.height / 2);
    c.scale(_size.width * .7071, _size.height * .7071);
    c.drawRect(const Rect.fromLTRB(-.71, -.71, .71, .71), _vig);
    c.restore();
  }

  /// A tree, rock or cactus next to other ground takes on a little of its colour.
  Color? _resTint(Res r) => _tinted.putIfAbsent(r, () {
        String at(double x, double y) {
          if (hypot(x, y) < homeR) return inSnow(x, y) ? 's' : 'f';
          final i = r.isl;
          return i > 0 && inIsland(world.islands[i], x, y) ? biomeAt(world.islands[i], x, y) : '';
        }

        bool near(String want) {
          for (var k = 0; k < 8; k++) {
            final a = k * tau / 8;
            for (final d in const [65.0, 130.0]) {
              if (at(r.x + math.cos(a) * d, r.y + math.sin(a) * d) == want) return true;
            }
          }
          return false;
        }

        return switch (r.kind) {
          ResKind.pine => near('d') ? const Color(0xffe9d8ac) : null,
          ResKind.tree || ResKind.cactus => near('s') ? const Color(0xffd6e6f4) : null,
          ResKind.rock => at(r.x, r.y) == 'l' ? const Color(0xff6e5a60) : null,
          _ => null,
        };
      });

  /// The boat you are about to put in the water.
  void _boatGhost(Canvas c) {
    final (x, y) = world.boatSpot(me);
    final k = me.slots[boatSlot], ok = world.boatProblem(me) == null, cx = math.cos(me.facing), sn = math.sin(me.facing);
    final p = Paint()
      ..color = Color.fromRGBO(255, 255, 255, .55 + math.sin(t * 5) * .1)
      ..colorFilter = ColorFilter.mode(Color(ok ? 0xff8dff9a : 0xffff7a70), BlendMode.modulate);
    c.save();
    c.translate(x, y);
    _boatPic(c, k, cx.abs() >= sn.abs() ? 0 : sn > 0 ? 2 : 1, cx < 0 ? -1 : 1, p: p);
    c.restore();
  }

  // ---- a shark: just a fin until it is close, then it leaps out of the water ----
  void _sharkSplash(double x, double y, bool big) {
    sound?.play('splash', x - me.x, y - me.y);
    _burst(_under, x, y, big ? 26 : 18, 0xffffff, big ? 260 : 200, .2);
    _burst(_under, x, y, 10, 0x9fd8ef, 150, .16);
    for (var i = 0; i < (big ? 16 : 10); i++) {
      _emit(_under, x + _rnd(-30, 30), y + _rnd(-14, 14), _rnd(-80, 80), _rnd(-260, -130), _rnd(.5, .8), .15, .05, 0xffffff, .9, 520);
    }
    _ripples.addAll([(x, y, t, big), (x, y, t + .18, big)]);
  }

  void _stepShark(Shark s, _Float f, double dt) {
    f.mt += dt;
    if (s.out >= 0 && f.mode != 3) {
      f.mode = 3; // leaving: it leaps up and crashes back down
      f.mt = 0;
      f.splashed = false;
    }
    if (f.mode == 0 && (s.bite > 0 || hypot(f.x - me.x, f.y - me.y) < 380)) {
      f.mode = 1;
      f.mt = 0;
      f.splashed = false;
      _sharkSplash(f.x, f.y, false);
    }
    if (f.mode == 1) {
      if (f.mt > .64 && !f.splashed) {
        f.splashed = true;
        _burst(_under, f.x, f.y, 12, 0xffffff, 160, .14);
      }
      if (f.mt >= .75) f.mode = 2;
    } else if (f.mode == 3 && f.mt >= .64 && !f.splashed) {
      f.splashed = true;
      _sharkSplash(f.x, f.y, true);
    }
  }

  void _drawRipples(Canvas c) {
    _ripples.removeWhere((r) => t - r.$3 > 1.3);
    for (final (x, y, t0, big) in _ripples) {
      final e = t - t0;
      if (e < 0) continue;
      final r = (big ? 30 : 22) + e * (big ? 110 : 80);
      c.drawOval(Rect.fromCenter(center: Offset(x, y), width: r * 2, height: r * 1.2), Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = Color.fromRGBO(255, 255, 255, .6 * (1 - e / 1.3)));
    }
  }

  void _drawShark(Canvas c, Shark s, _Float f) {
    var sc = .74, lift = 0.0, body = 1.0, fin = 0.0;
    if (f.mode == 0) {
      body = 0;
      fin = 1;
    } else if (f.mode == 1) {
      final u = math.min(1.0, f.mt / .75), j = math.sin(u * math.pi);
      sc *= 1 + .35 * j;
      lift = -26 * j;
      body = math.min(1, u * 3);
      fin = math.max(0, 1 - u * 4);
    } else if (f.mode == 3) {
      final u = math.min(1.0, f.mt / 1.1), j = math.sin(math.min(1, u / .62) * math.pi);
      sc *= (1 + .4 * j) * (u > .55 ? math.max(.5, 1 - (u - .55) * 1.4) : 1);
      lift = -30 * j;
      body = u < .58 ? 1 : math.max(0, 1 - (u - .58) / .2);
    }
    final fast = f.speed > 20 ? 1.0 : .35;
    Paint line(double w, double a) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..color = Color.fromRGBO(255, 255, 255, a);
    if (!(f.mode == 3 && f.splashed)) {
      c.save();
      c.translate(f.x, f.y);
      c.rotate(f.a);
      for (final sd in const [-1.0, 1.0]) {
        c.drawLine(Offset(-60, 6 * sd), Offset(-150, 34 * sd), line(3, .5)); // the wake
      }
      c.restore();
    }
    if (body > .01) {
      final bounds = Rect.fromCircle(center: Offset.zero, radius: 180);
      c.save();
      c.translate(f.x, f.y + lift);
      c.rotate(f.a + math.sin(t * 6.5 + f.ph) * .035 * fast);
      c.scale(sc);
      if (body < 1) c.saveLayer(bounds, Paint()..color = Color.fromRGBO(255, 255, 255, body));
      c.drawOval(Rect.fromCenter(center: const Offset(-6, 10), width: 236, height: 52), Paint()..color = const Color(0x4d04202f));
      final edge = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xbf081620);
      // the tail
      c.save();
      c.translate(-98, 0);
      c.rotate(math.sin(t * 6.5 + f.ph - 1.1) * .34 * fast);
      c.translate(-100, -63);
      final tail = Path()
        ..moveTo(99, 60)
        ..lineTo(72, 55)
        ..lineTo(14, 2)
        ..quadraticBezierTo(26, 38, 40, 62)
        ..quadraticBezierTo(30, 96, 22, 120)
        ..lineTo(72, 69)
        ..lineTo(99, 66)
        ..close();
      c.drawPath(tail, Paint()..shader = ui.Gradient.linear(Offset.zero, const Offset(100, 0), const [Color(0xff2c4452), Color(0xff4a6677)]));
      c.drawPath(tail, edge);
      c.restore();
      c.save();
      c.rotate(math.sin(t * 6.5 + f.ph - .5) * .04 * fast);
      c.translate(-130, -60);
      final fins = Paint()..color = const Color(0xff3a5566);
      for (final m in const [1.0, -1.0]) {
        c.drawPath(Path()..addPolygon([Offset(168, 60 + 26 * m), Offset(118, 60 + 62 * m), Offset(132, 60 + 24 * m)], true), fins);
      }
      final skin = Path()
        ..moveTo(254, 60)
        ..cubicTo(238, 44, 206, 34, 160, 31)
        ..cubicTo(110, 28, 70, 38, 40, 54)
        ..lineTo(28, 60)
        ..lineTo(40, 66)
        ..cubicTo(70, 82, 110, 92, 160, 89)
        ..cubicTo(206, 86, 238, 76, 254, 60)
        ..close();
      c.drawPath(skin, Paint()..shader = ui.Gradient.linear(const Offset(0, 28), const Offset(0, 92), const [Color(0xffa9bfca), Color(0xff6a8798), Color(0xff34505f), Color(0xff6a8798), Color(0xffa9bfca)], const [0, .22, .5, .78, 1]));
      c.drawPath(skin, edge);
      final gill = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = const Color(0x7305121c);
      for (var i = 0; i < 5; i++) {
        final x = 188.0 - i * 6;
        c.drawPath(Path()..moveTo(x, 38)..quadraticBezierTo(x - 4, 43, x - 2, 49), gill);
        c.drawPath(Path()..moveTo(x, 82)..quadraticBezierTo(x - 4, 77, x - 2, 71), gill);
      }
      c.drawPath(Path()..addPolygon(const [Offset(150, 58), Offset(104, 54), Offset(112, 60), Offset(104, 66), Offset(150, 62)], true), Paint()..color = const Color(0xff2a4150));
      for (final y in const [46.0, 74.0]) {
        c.drawCircle(Offset(222, y), 3.4, Paint()..color = const Color(0xff05121a));
        c.drawCircle(Offset(221, y - 1), 1, Paint()..color = const Color(0xffffffff));
      }
      c.restore();
      if (s.bite > 0) {
        final o = math.min(1.0, s.bite * 2.2);
        c.drawOval(Rect.fromCenter(center: const Offset(128, 0), width: 18 + 22 * o, height: 10 + 34 * o), Paint()..color = const Color(0xff4a0b0b));
        for (var k = -3; k <= 3; k++) {
          final y = k * 4.2 * (.4 + o), x = k.abs() * 1.0;
          c.drawPath(Path()..addPolygon([Offset(126 + x, y - 2.2), Offset(136 - x * .6, y), Offset(126 + x, y + 2.2)], true), Paint()..color = const Color(0xfff5f5f0));
        }
      }
      c.drawArc(Rect.fromCircle(center: const Offset(120, 0), radius: 15), -1.1, 2.2, false, line(3, .55 * fast)); // the bow wave
      c.drawArc(Rect.fromCircle(center: const Offset(108, 0), radius: 26), -.9, 1.8, false, line(2, .3 * fast));
      if (body < 1) c.restore();
      c.restore();
    }
    if (fin > .01) {
      c.save();
      c.translate(f.x, f.y + math.sin(t * 3 + f.ph) * 1.5);
      c.scale(math.cos(f.a) < 0 ? -1 : 1, 1);
      c.drawPath(Path()..moveTo(16, 4)..quadraticBezierTo(0, -14, -14, -32)..quadraticBezierTo(-20, -8, -18, 4)..close(), Paint()..color = Color.fromRGBO(72, 92, 106, fin));
      c.drawPath(Path()..moveTo(16, 4)..quadraticBezierTo(0, -14, -14, -32)..quadraticBezierTo(-8, -10, 2, 4)..close(), Paint()..color = Color.fromRGBO(108, 130, 145, fin));
      c.drawOval(const Rect.fromLTWH(-26, 1, 48, 7), Paint()..color = Color.fromRGBO(255, 255, 255, .45 * fin));
      c.restore();
    }
  }
}

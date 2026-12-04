// How creatures look and move on screen (the tables are CRE in public/sprites.js).
part of 'island_game.dart';

const double gunUp = -8.5; // how high a gun is held: the middle of the player, seen from the feet up

enum _Gait { float, squish, stomp, trot, walk, hop, waddle }

class _Look {
  const _Look(this.pic, this.h, this.feet, this.gait, {this.normal = 110, this.shadow = 1, this.bar = 30, this.front = const [], this.side = const [], this.glow = 0, this.len = 0});
  final String pic;
  final double h, feet, normal, shadow, bar, glow, len; // len: seen from above, one picture that turns; else height on screen, how far below its middle the feet are, speed of a normal walk
  final _Gait gait;
  final List<(double, double)> front, side; // where the eyes glow at night, in heights from the feet
}

const _looks = {
  MobKind.alien: _Look('alien', 32, 6, _Gait.float, bar: 26, front: [(.11, .54)], side: [(-.24, .54)], glow: .07),
  MobKind.spitter: _Look('spitter', 42, 7, _Gait.squish, front: [(-.12, .38), (.13, .38)], side: [(-.33, .56)], glow: .05),
  MobKind.brute: _Look('brute', 72, 12, _Gait.stomp, normal: 70, shadow: 1.8, bar: 50, front: [(-.073, .66), (.073, .66)], side: [(-.186, .647), (-.202, .728)], glow: .04), // the green three-eyed alien bruiser
  MobKind.charger: _Look('charger', 92, 18, _Gait.trot, normal: 160, shadow: 2.6, front: [(0, .503)], side: [(-.349, .524)], glow: .08), // the boss: a teal one-eyed alien beast
  MobKind.villager: _Look('villager', 44, 10, _Gait.walk, shadow: .8, bar: 34),
  MobKind.archer: _Look('villager', 44, 10, _Gait.walk, shadow: .8, bar: 34),
  MobKind.mage: _Look('mage', 46, 10, _Gait.walk, shadow: .8, bar: 34),
  MobKind.zealot: _Look('zealot', 54, 11, _Gait.walk, normal: 70, shadow: 1, bar: 40),
  MobKind.wolf: _Look('wolf', 50, 8, _Gait.trot, normal: 150, shadow: 1.2, bar: 34),
  MobKind.boar: _Look('boar', 48, 9, _Gait.trot, normal: 130, shadow: 1.2, bar: 34),
  MobKind.rabbit: _Look('rabbit', 30, 5, _Gait.hop, shadow: .5),
  MobKind.alpha: _Look('alpha_wolf', 70, 11, _Gait.trot, normal: 150, shadow: 1.6, bar: 46, front: [(-.08, .35), (.07, .35)], side: [(-.28, .61)], glow: .06),
  MobKind.bear: _Look('bear', 68, 14, _Gait.stomp, normal: 90, shadow: 2, bar: 46),
  MobKind.mammoth: _Look('mammoth', 136, 26, _Gait.stomp, normal: 70, shadow: 3.4, bar: 70),
  MobKind.golem: _Look('golem', 124, 18, _Gait.stomp, normal: 60, shadow: 2.6, bar: 60),
  MobKind.imp: _Look('imp', 42, 7, _Gait.walk, shadow: .7, front: [(-.05, .52), (.13, .52)], glow: .05),
  MobKind.scorpion: _Look('scorpion', 30, 6, _Gait.walk, shadow: .7, len: 50),
  MobKind.salamander: _Look('salamander', 26, 6, _Gait.walk, shadow: .7, len: 52),
  MobKind.vulture: _Look('vulture', 60, 6, _Gait.float, shadow: 1, bar: 34, len: 52),
  MobKind.penguin: _Look('penguin', 34, 5, _Gait.waddle, normal: 60, shadow: .5),
};

class _MobView {
  _MobView(this.m, double ph)
      : px = m.x,
        py = m.y,
        x = m.x,
        y = m.y,
        phase = ph;
  final Mob m;
  final double phase;
  double px, py, x, y, speed = 0, walk = 0, flash = 0, age = 0, flip = 1, lift = 0;
  String view = 'front';
}

extension _MobPictures on IslandGame {
  void _stepMobViews(double dt, double u) {
    for (final m in world.mobs) {
      final v = _mv[m] ??= _MobView(m, _rnd(0, tau)), ox = v.x, oy = v.y;
      v.x = v.px + (m.x - v.px) * u;
      v.y = v.py + (m.y - v.py) * u;
      if (dt > 0) v.speed += (hypot(v.x - ox, v.y - oy) / dt - v.speed) * math.min(1, dt * 10);
      v.age += dt;
      v.flash = math.max(0, v.flash - dt);
      if (!m.air && (v.x - camX).abs() < 900 && (v.y - camY).abs() < 900) _rustle(v.x, v.y, v.speed);
      if (v.speed > 8) v.walk += dt * _clamp(v.speed / _looks[m.kind]!.normal, .7, 1.7);
      final cx = math.cos(m.facing), sn = math.sin(m.facing);
      if (v.view == 'side' ? cx.abs() < sn.abs() * .8 : cx.abs() <= sn.abs() * 1.25) {
        v.view = sn > 0 ? 'front' : 'back';
      } else {
        v.view = 'side';
      }
      if (_looks[m.kind]!.len == 0) {
        v.flip = v.view == 'side' && cx > 0 ? -1 : 1;
      } else if (cx < -.2) {
        v.flip = -1; // a turning picture: mirrored top to bottom when it heads left
      } else if (cx > .2) {
        v.flip = 1;
      }
      v.lift += ((m.air ? 1 : 0) - v.lift) * math.min(1, dt * 4);
      if (m.kind == MobKind.charger && v.speed > 90 && _r.nextDouble() < dt * 25) _emit(_under, v.x - math.cos(m.facing) * 40 + _rnd(-14, 14), v.y + 18 + _rnd(-8, 8), -math.cos(m.facing) * 30, _rnd(-14, 6), .7, .32, .8, 0xd9c79a, .45); // dust kicked up by the charge
      if (m.kind.night && world.phase != 2 && _r.nextDouble() < dt * 14) _emit(_over, v.x + _rnd(-8, 8), v.y - 8, _rnd(-10, 10), _rnd(-50, -20), .6, .12, .02, 0xffb347, .8); // burning in the sun
      if (m.kind.night && world.phase == 2 && _r.nextDouble() < dt * .12 && hypot(v.x - me.x, v.y - me.y) < 520) sound?.play('growl', v.x - me.x, v.y - me.y);
    }
    if (_mv.length > world.mobs.length) {
      final live = world.mobs.toSet();
      _mv.removeWhere((m, _) => !live.contains(m));
    }
  }

  bool _onScreen(double x, double y, double hw, double hh) => (x - camX).abs() < hw + 80 && (y - camY).abs() < hh + 120;

  void _drawMob(Canvas c, _MobView v) {
    final m = v.m, k = _looks[m.kind]!, im = art.spr[k.len > 0 ? k.pic : '${k.pic}_${v.view}']!, h = k.h, moving = v.speed > 8;
    if (k.len > 0) {
      final vul = m.kind == MobKind.vulture, wide = k.len * (vul ? .62 + .38 * v.lift : 1), b = m.bite > 0 ? math.sin(m.bite / .25 * math.pi) * 10 : 0.0;
      c.save();
      c.translate(v.x + math.cos(m.facing) * b, v.y - 46 * v.lift + math.sin(m.facing) * b);
      c.rotate(m.facing + (moving && !vul ? math.sin(t * 14 + v.phase) * .1 : 0));
      c.scale(1, v.flip * (m.air ? 1 + math.sin(t * 9 + v.phase) * .18 : 1));
      final p = Paint()..filterQuality = FilterQuality.medium;
      if (v.flash > 0) p.colorFilter = const ColorFilter.mode(Color(0xffff9a90), BlendMode.modulate);
      _pic(c, im, wide, wide * im.height / im.width, .5, .5, p);
      c.restore();
      _mobBar(c, v, k, v.y - 46 * v.lift - 40);
      return;
    }
    var sx = 1.0, sy = 1.0, lift = 0.0, rock = 0.0;
    if (k.gait == _Gait.float) {
      final b = math.sin(t * 3.2 + v.phase);
      lift = h * (.16 + .05 * b);
      sy = 1 + .03 * math.sin(t * 3.2 + v.phase + 1.2);
      sx = 2 - sy;
      if (moving) rock = .09;
    } else if (!moving) {
      final b = math.sin(t * 2.4 + v.phase);
      sy = 1 + .025 * b;
      sx = 1 - .015 * b;
    } else {
      switch (k.gait) {
        case _Gait.hop:
          final ph = (v.walk * 2.6) % 1, air = math.sin(math.pi * math.min(1, ph / .72));
          lift = air * h * .3;
          if (ph > .72) {
            final q = math.sin(math.pi * (ph - .72) / .28);
            sy = 1 - .16 * q;
            sx = 1 + .14 * q;
          } else {
            sy = 1 + .08 * air;
            sx = 1 - .05 * air;
          }
        case _Gait.squish:
          final b = math.sin(v.walk * 7);
          sx = 1 + .11 * b;
          sy = 1 - .11 * b;
          lift = math.max(0, -b) * h * .04;
        case _Gait.trot:
          final b = math.sin(v.walk * 11).abs();
          lift = b * h * .06;
          rock = math.sin(v.walk * 11) * .07;
          sy = 1 - .03 * b;
        case _Gait.stomp:
          final b = math.sin(v.walk * 6).abs();
          lift = b * h * .035;
          rock = math.sin(v.walk * 6) * .04;
          sy = 1 - .035 * (1 - b);
          sx = 1 + .02 * (1 - b);
        case _Gait.waddle:
          final b = math.sin(v.walk * 9);
          lift = b.abs() * h * .04;
          rock = b * .16;
        default:
          final b = math.sin(v.walk * 10).abs();
          lift = b * h * .06;
          rock = math.sin(v.walk * 10) * .06;
          sy = 1 - .03 * (1 - b);
      }
    }
    final bite = m.bite > 0 ? math.sin(m.bite / .25 * math.pi) * 10 : 0.0, ox = math.cos(m.facing) * bite, oy = math.sin(m.facing) * bite;
    final turn = v.view == 'side'
        ? rock * -v.flip
        : k.gait == _Gait.trot || k.gait == _Gait.hop || k.gait == _Gait.squish
            ? 0.0
            : rock * .5;
    c.save();
    c.translate(v.x + ox, v.y + k.feet - lift + oy);
    c.rotate(turn + (m.trapT > 0 ? math.sin(t * 34) * .06 : 0));
    c.scale(v.flip * sx, sy);
    Paint? p;
    if (v.flash > 0 || v.age < .4 || m.trapT > 0) {
      p = Paint()..filterQuality = FilterQuality.medium;
      if (m.trapT > 0) p.colorFilter = const ColorFilter.mode(Color(0xff8fb4ff), BlendMode.modulate);
      if (v.flash > 0) p.colorFilter = const ColorFilter.mode(Color(0xffff9a90), BlendMode.modulate);
      if (v.age < .4) p.color = Color.fromRGBO(255, 255, 255, v.age / .4);
    }
    _pic(c, im, im.width * h / im.height, h, .5, .98, p);
    c.restore();
    if (m.trapT > 0) {
      final p = _label('TRAPPED ${m.trapT.ceil()}', 15, const Color(0xffffe082));
      p.paint(c, Offset(v.x - p.width / 2, v.y + k.feet - h - 24));
    }
    if (m.kind != MobKind.charger) _mobBar(c, v, k, v.y + k.feet - h - 9 - (k.gait == _Gait.float ? h * .16 : 0));
  }

  void _mobBar(Canvas c, _MobView v, _Look k, double y) {
    final m = v.m, w = k.bar;
    if (m.stunT > 0) {
      for (var i = 0; i < 3; i++) {
        c.drawCircle(Offset(v.x + math.cos(t * 5 + i * 2.1) * 14, y - 4 + math.sin(t * 5 + i * 2.1) * 4), 2.5, Paint()..color = const Color(0xffffee58)); // seeing stars
      }
    }
    if (m.hp >= m.maxHp) return;
    c.drawRRect(RRect.fromLTRBR(v.x - w / 2, y, v.x + w / 2, y + 5, const Radius.circular(2)), Paint()..color = const Color(0x8c000000));
    c.drawRRect(RRect.fromLTRBR(v.x - w / 2, y, v.x - w / 2 + math.max(0, w * m.hp / m.maxHp), y + 5, const Radius.circular(2)), Paint()..color = const Color(0xffef5350));
  }

  /// Eyes shine through the dark: small points, so that the creature itself stays visible.
  void _eyes(Canvas c, double hw, double hh) {
    if (IslandGame.darkness(world.clock) < .1) return;
    final tr = <RSTransform>[], cl = <Color>[];
    for (final v in _mv.values) {
      final k = _looks[v.m.kind]!;
      if (k.glow == 0 || v.view == 'back' || !_onScreen(v.x, v.y, hw, hh)) continue;
      final lift = k.gait == _Gait.float ? k.h * (.16 + .05 * math.sin(t * 3.2 + v.phase)) : 0.0;
      for (final (ex, ey) in v.view == 'side' ? k.side : k.front) {
        tr.add(RSTransform.fromComponents(rotation: 0, scale: k.glow, anchorX: 64, anchorY: 64, translateX: v.x + ex * k.h * v.flip, translateY: v.y + k.feet - lift - ey * k.h));
        cl.add(Color(v.m.kind == MobKind.spitter ? 0xffffe600 : 0xffc6ff2a));
      }
    }
    if (tr.isNotEmpty) c.drawAtlas(art.glow, tr, List.filled(tr.length, const Rect.fromLTWH(0, 0, 128, 128)), cl, BlendMode.modulate, null, Paint()..blendMode = BlendMode.plus);
  }

  void _drawShots(Canvas c) {
    for (final m in world.mobs) {
      if (m.aim <= 0) continue;
      final v = _mv[m];
      if (v == null) continue;
      c.drawLine(Offset(v.x, v.y), Offset(v.x + math.cos(m.facing) * 290, v.y + math.sin(m.facing) * 290), Paint()
        ..color = Color.fromRGBO(255, 60, 60, .25 + .5 * _clamp(m.aim / (m.kind == MobKind.mage ? 1 : 1.5), 0, 1))
        ..strokeWidth = 2); // it is about to shoot along this line
    }
    for (final p in world.players) {
      final v = _who[p.id], k = _clamp(p.raised / aimSec, 0, 1);
      if (v == null || p.gun == null || p.raised <= 0 || p.down) continue;
      // a thin dashed line from the muzzle, about as long as a person is tall (half that for the pistol): the bullet itself goes farther
      final cs = math.cos(p.gunDir), sn = math.sin(p.gunDir), o = Offset(v.x, v.y + gunUp) + (p.boat == null ? Offset.zero : v.seat), from = p.gun == Gun.rifle ? 60.0 : 36.0;
      final pen = Paint()
        ..color = Color.fromRGBO(255, 244, 214, .45 + .5 * k)
        ..strokeWidth = 1;
      for (var d = 0.0; d < (p.gun == Gun.rifle ? 50 : 25); d += 9) {
        c.drawLine(o + Offset(cs, sn) * (from + d), o + Offset(cs, sn) * (from + d + 5), pen);
      }
    }
    for (final s in world.shots) {
      final x = s.x + s.vx * _acc, y = s.y + s.vy * _acc;
      if (s.fire) {
        final o = Offset(x, y), k = 1 + math.sin(t * 22 + s.vx) * .14;
        c.drawImageRect(art.glow, const Rect.fromLTWH(0, 0, 128, 128), Rect.fromCircle(center: o, radius: 54 * k), Paint()..blendMode = BlendMode.plus..colorFilter = const ColorFilter.mode(Color(0xbfff5a1f), BlendMode.modulate));
        c.drawCircle(o, 12 * k, Paint()..color = const Color(0xf2ff4a12));
        c.drawCircle(o, 8.5 * k, Paint()..color = const Color(0xffff9a2e));
        c.drawCircle(o - const Offset(1, 1), 4.5 * k, Paint()..color = const Color(0xffffe9a0));
        if (_r.nextDouble() < .5) _emit(_over, x - s.vx * .04, y - s.vy * .04, _rnd(-18, 18) - s.vx * .13, _rnd(-18, 18) - s.vy * .13, .5, .16, .02, _r.nextBool() ? 0xff7a1a : 0xffc04a, .8);
      } else if (s.glob) {
        c.drawCircle(Offset(x, y), 9, Paint()..color = const Color(0xff7cb342));
        c.drawCircle(Offset(x - 2, y - 3), 4, Paint()..color = const Color(0xffd4ff8a));
      } else {
        final a = math.atan2(s.vy, s.vx), d = Offset(math.cos(a), math.sin(a)), o = Offset(x, y);
        c.drawLine(o - d * 14, o + d * 12, Paint()
          ..color = const Color(0xffc9a66b)
          ..strokeWidth = 2.5);
        c.drawLine(o + d * 10, o + d * 17, Paint()
          ..color = const Color(0xffe0e0e0)
          ..strokeWidth = 4);
        c.drawLine(o - d * 16, o - d * 11, Paint()
          ..color = const Color(0xffd32f2f)
          ..strokeWidth = 5);
      }
    }
  }
}

// What you build: stations, walls, gates, spikes and traps (STR in public/sprites.js).
part of 'island_game.dart';

const _structArt = {
  // picture, width on screen, how far below its middle it ends
  StructKind.bench: ('bench', 72.0, 10.0), StructKind.chest: ('chest', 58.0, 8.0), StructKind.pot: ('pot', 56.0, 8.0), StructKind.smelter: ('smelter', 62.0, 10.0), StructKind.spike: ('spike_trap', 56.0, 14.0),
  StructKind.gun: ('turret_base', 50.0, 14.0), StructKind.flame: ('turret_base', 50.0, 14.0), StructKind.dish: ('dish', 108.0, 24.0),
};
const _tints = {'c': Color(0xffb08a62)}; // a cabin's

extension StructPictures on IslandGame {
  void _structPic(Canvas c, StructKind k, String mat, int rot, bool open, [Color? tint, Color? shade, double alpha = 1, double angle = 0]) {
    final p = Paint()..filterQuality = FilterQuality.medium;
    if (tint != null) {
      p
        ..color = tint.withValues(alpha: .65)
        ..colorFilter = ColorFilter.mode(tint, BlendMode.modulate);
    }
    if (shade != null) p.colorFilter = ColorFilter.mode(shade, BlendMode.modulate);
    if (alpha < 1) p.color = Color.fromRGBO(255, 255, 255, alpha);
    switch (k) {
      case StructKind.wall:
        final im = art.spr[mat == 'r' ? 'rock_wall' : mat == 'm' ? 'metal_wall' : 'wall']!;
        c.rotate(rot * math.pi / 4);
        c.translate(0, 5);
        _pic(c, im, 54, 54.0 * im.height / im.width, .5, .5, p);
      case StructKind.gate:
        final im = art.spr[mat == 'r' ? 'rock_gate' : mat == 'm' ? 'metal_gate' : 'gate']!;
        if (tint == null && shade == null && mat == 'c') p.colorFilter = ColorFilter.mode(_tints[mat]!, BlendMode.modulate);
        c.rotate(rot * math.pi / 4);
        for (final s in const [-1.0, 1.0]) {
          c.save();
          c.translate(s * (open ? 45 : 26), 0);
          c.scale(s * (open ? -.26 : -1), 1);
          _pic(c, im, 52, 52.0 * im.height / im.width, .5, .5, p);
          c.restore();
        }
      case StructKind.trap:
        _pic(c, art.trap, 40, 30, .5, .5, p);
      default:
        final (n, w, foot) = _structArt[k]!;
        final im = art.spr[n]!;
        c.translate(0, foot);
        _pic(c, im, w, w * im.height / im.width, .5, 1, p);
        if (!k.turret) break;
        final head = art.spr[k == StructKind.gun ? 'turret_gun' : 'turret_flame']!;
        c.translate(0, -foot - 30);
        c.rotate(angle);
        c.scale(1, math.cos(angle) < 0 ? -1 : 1); // (a side view: never upside down)
        _pic(c, head, 60, 33, .38, .55, p);
    }
  }

  /// What a recipe makes, as it looks in the game, fitted into a square.
  void recipePicture(Canvas c, Recipe r, double size) {
    if (!ready) return;
    c.save();
    c.translate(size / 2, size / 2);
    void fit(ui.Image im) {
      final k = size / math.max(im.width, im.height);
      _pic(c, im, im.width * k, im.height * k, .5, .5);
    }

    if (r.gear != null) {
      fit(art.spr[r.gear]!);
    } else if (r.item != null) {
      fit(art.drops[r.item]!);
    } else if (r.build == StructKind.wall || r.build == StructKind.gate) {
      c.scale(size / (r.build == StructKind.gate ? 108 : 64));
      _structPic(c, r.build!, r.mat, 0, false);
    } else if (r.build!.turret) {
      c.scale(size / 72);
      c.translate(-5, 16);
      _structPic(c, r.build!, r.mat, 0, false);
    } else {
      fit(art.spr[_structArt[r.build]!.$1]!);
    }
    c.restore();
  }

  void _drawStruct(Canvas c, Struct s) {
    c.save();
    if (s.kind == StructKind.cwall) return c.restore();
    c.translate(s.x + (s.hurtT > 1.75 ? math.sin(t * 70) * 1.5 : 0), s.y);
    final v = _sv[s], u = v?.t ?? 1.0;
    if (u < 1) c.scale(math.max(.1, 1 + 2.2 * math.pow(u - 1, 3) + 1.2 * math.pow(u - 1, 2)));
    _structPic(c, s.kind, s.mat, s.rot, s.open, null, (v?.flash ?? 0) > 0 ? const Color(0xffffaaaa) : s.broken ? const Color(0xff6b5a4a) : null, s.broken ? .7 : 1, s.angle); // a smashed door hangs dark
    c.restore();
    if (s.kind == StructKind.pot || s.queue > 0) {
      final f = 1 + math.sin(t * 13 + s.x) * .1, smelter = s.kind == StructKind.smelter;
      c.save();
      c.translate(s.x + (smelter ? 10 : 0), s.y + (smelter ? 5 : 11));
      c.scale(.16 * f, .16 / f);
      _pic(c, art.flame, 64, 96, .5, .9, Paint()..blendMode = BlendMode.plus);
      c.restore();
    }
    if (s.queue > 1) {
      final p = _label('×${s.queue}', 13, const Color(0xffffe082));
      p.paint(c, Offset(s.x - p.width / 2, s.y - 54 - p.height));
    }
    if (s.queue > 0) _bar(c, s.x, s.y - 52, 40, s.progress / smeltSec, const Color(0xffffb74d));
    if (s.hurtT > 0 && s.hp > 0 && s.hp < s.maxHp) _bar(c, s.x, s.y - 34, 34, s.hp / s.maxHp, const Color(0xffffb74d));
  }

  void _bar(Canvas c, double x, double y, double w, double f, Color col) {
    c.drawRRect(RRect.fromLTRBR(x - w / 2, y, x + w / 2, y + 5, const Radius.circular(2)), Paint()..color = const Color(0x8c000000));
    c.drawRRect(RRect.fromLTRBR(x - w / 2, y, x - w / 2 + w * _clamp(f, 0, 1), y + 5, const Radius.circular(2)), Paint()..color = col);
  }

  /// What you are about to put up: green if it can go there, red if not.
  void _ghost(Canvas c) {
    final r = placing!;
    final (x, y) = world.placeSpot(me);
    c.save();
    c.translate(x, y);
    final col = world.problem(me, r) == null ? const Color(0xff8dff9a) : const Color(0xffff7a70);
    c.drawCircle(Offset.zero, r.build!.r, Paint()..color = col.withValues(alpha: .35));
    c.drawCircle(Offset.zero, r.build!.r, Paint()..style = PaintingStyle.stroke..strokeWidth = 2.5..color = col);
    _structPic(c, r.build!, r.mat, rot, false, col, null, 1, r.build!.turret ? me.facing : 0);
    c.restore();
  }
}

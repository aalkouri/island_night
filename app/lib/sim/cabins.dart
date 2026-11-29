// Cabins: log walls, doors that shut, rooms, furniture and things to open (genCabins, cabinSegments, cabinApproach in server.js;
// test/parity_test.dart checks that they come out the same as on the website).
part of 'world.dart';

const double cabWall = 11, cabDoorW = 104, cabGap = 84;
const _cabKinds = ['cabinet', 'barrel', 'crate', 'shelf'];
final double _campClear = campR(fireMax) + 30;

/// Furniture: where its middle is from the middle of the cabin, its size, and which wall it stands against (-1: none; a chair: the way it faces).
class Decor {
  Decor(this.kind, this.x, this.y, this.w, this.h, this.seed, this.face);
  final String kind;
  final double x, y, w, h;
  final int seed, face;
  bool get solid => kind == 'table' || kind == 'bed' || kind == 'counter' || kind == 'fire';
}

/// An inner wall with an open doorway: along y (vertical) or along x, at [pos], from [a0] to [a1], the doorway at [gap].
class Divider {
  Divider(this.vertical, this.pos, this.a0, this.a1, this.gap);
  final bool vertical;
  final double pos, a0, a1, gap;
}

class Cabin {
  Cabin(this.id, this.isl, this.x, this.y, this.w, this.h);
  final int id, isl;
  final double x, y, w, h;
  final List<(int, double)> doors = []; // which side (0 top, 1 right, 2 bottom, 3 left) and how far along it
  final List<Divider> divs = [];
  final List<Decor> decor = [];
  int logs = 0; // how many of the walls are log walls: the rest is furniture
  late final List<Struct> walls = [for (final s in segments()) Struct(0, StructKind.cwall, s.$1, s.$2, rot: s.$4, len: s.$3, rad: s.$5)];
  late final List<Struct> gates = [
    for (final (side, pos) in doors)
      Struct(0, StructKind.gate, _r0(side == 1 ? x + w / 2 : side == 3 ? x - w / 2 : x + pos), _r0(side == 2 ? y + h / 2 : side == 0 ? y - h / 2 : y + pos), mat: 'c', rot: side.isEven ? 0 : 2, cab: this, side: side)
  ];
  bool inside(double px, double py, [double m = 0]) => (px - x).abs() < w / 2 + m && (py - y).abs() < h / 2 + m;

  /// The solid bars it is made of: middle, half length, turn and half thickness.
  List<(double, double, double, int, double)> segments() {
    final out = <(double, double, double, int, double)>[];
    void bars(double lo, double hi, List<(double, double)> gaps, void Function(double, double) f) {
      var from = lo;
      for (final (g, gw) in [...gaps]..sort((a, b) => a.$1.compareTo(b.$1))) {
        if (g - gw / 2 - from > 6) f(from, g - gw / 2);
        from = g + gw / 2;
      }
      if (hi - from > 6) f(from, hi);
    }

    for (final (n, len, cx, cy) in [(0, w, x, y - h / 2), (2, w, x, y + h / 2), (3, h, x - w / 2, y), (1, h, x + w / 2, y)]) {
      bars(-len / 2, len / 2, [for (final d in doors) if (d.$1 == n) (d.$2, cabDoorW)], (a, b) {
        final m = (a + b) / 2;
        out.add((_r0(n.isEven ? cx + m : cx), _r0(n.isEven ? cy : cy + m), (b - a) / 2, n.isEven ? 0 : 2, cabWall));
      });
    }
    for (final d in divs) {
      bars(d.a0, d.a1, [(d.gap, cabGap)], (a, b) {
        final m = (a + b) / 2;
        out.add((_r0(d.vertical ? x + d.pos : x + m), _r0(d.vertical ? y + m : y + d.pos), (b - a) / 2, d.vertical ? 2 : 0, cabWall - 2));
      });
    }
    logs = out.length;
    for (final d in decor) {
      if (d.solid) out.add((_r0(x + d.x), _r0(y + d.y), math.max(0, (d.w - d.h).abs() / 2), d.w >= d.h ? 0 : 2, math.min(d.w, d.h) / 2 - 1));
    }
    return out;
  }

  /// The way to one of its doors from outside: null when you can go straight at it, else the corner to go round.
  (double, double)? approach(int side, double mx, double my) {
    const m = 30, mc = 70;
    final x0 = x - w / 2, x1 = x + w / 2, y0 = y - h / 2, y1 = y + h / 2;
    final ex = [y0 - m - my, mx - x1 - m, my - y1 - m, x0 - m - mx]; // how far past each side
    (double, double) corner(int k) => [(x0 - mc, y0 - mc), (x1 + mc, y0 - mc), (x1 + mc, y1 + mc), (x0 - mc, y1 + mc)][k & 3];
    if (ex[side] > 0) return null;
    final next = (side + 1) & 3, prev = (side + 3) & 3, op = (side + 2) & 3;
    if (ex[next] > 0 || ex[prev] > 0) return corner(ex[next] >= ex[prev] ? next : side);
    if (ex[op] <= 0) return null;
    final a = corner(op), b = corner(op + 1);
    return hypot(a.$1 - mx, a.$2 - my) < hypot(b.$1 - mx, b.$2 - my) ? a : b;
  }
}

/// Four numbers in a random order: an insertion sort that tosses a coin for every comparison (as Node 26 does with the website's code).
List<int> _shuffled4(double Function() rnd) {
  final a = [0, 1, 2, 3];
  bool less() => rnd() - .5 < 0;
  for (var s = 1; s < 4; s++) {
    var l = 0, r = s;
    final v = a[s];
    while (l < r) {
      final mid = l + ((r - l) >> 1);
      less() ? r = mid : l = mid + 1;
    }
    a
      ..removeAt(s)
      ..insert(l, v);
  }
  return a;
}

typedef _Room = (double, double, double, double);

(List<Cabin>, List<Loot>) genCabins(List<Island> islands, String code, List<Loot> loot) {
  final rnd = seeded('$code@cabins2'), cabins = <Cabin>[], out = <Loot>[];
  var lid = loot.fold(0, (m, l) => math.max(m, l.id));
  double rectDist(Cabin c, double x, double y) => hypot(math.max((x - c.x).abs() - c.w / 2, 0), math.max((y - c.y).abs() - c.h / 2, 0));
  bool okSpot(int i, Cabin c) {
    final s = islands[i];
    bool bad(double x, double y) => i == 0 ? inSnow(x, y) || hypot(x, y) > homeR - 300 || hypot(x, y) < _campClear + 260 : !(inIsland(s, x, y, 160) && biomeAt(s, x, y) == 'f');
    for (final fx in const [-.5, 0.0, .5]) {
      for (final fy in const [-.5, 0.0, .5]) {
        if (bad(c.x + fx * c.w, c.y + fy * c.h)) return false;
      }
    }
    if (bad(c.x - c.w / 2 - 115, c.y) || bad(c.x + c.w / 2 + 115, c.y) || bad(c.x, c.y - c.h / 2 - 115) || bad(c.x, c.y + c.h / 2 + 115)) return false;
    if (cabins.any((o) => o.isl == i && (o.x - c.x).abs() < (o.w + c.w) / 2 + 200 && (o.y - c.y).abs() < (o.h + c.h) / 2 + 200)) return false;
    return !loot.any((l) => l.isl == i && (rectDist(c, l.x, l.y) < 220 || rectDist(c, l.cx, l.cy) < 220 || rectDist(c, l.tx, l.ty) < 220));
  }

  for (final (i, s) in islands.indexed) {
    final n = i == 0 ? 5 : s.big ? jsRound(islandFull(s)) : s.r > 2600 ? 1 : s.r > 1200 ? (rnd() < .5 ? 1 : 0) : 0, k = i == 0 ? 1.0 : math.max(.6, math.min(1.0, s.r / 2200));
    for (var m = 0; m < n; m++) {
      for (var t = 0; t < 120; t++) {
        final a = rnd() * 6.283, d = i == 0 ? _campClear + 260 + rnd() * (homeR - 560 - _campClear - 260) : math.sqrt(rnd()) * (edgeR(s, a) - 300);
        final w = _r0((400 + rnd() * 520) * k), h = _r0((320 + rnd() * 380) * k), hw = w / 2, hh = h / 2;
        final c = Cabin(cabins.length + 1, i, _r0(s.x + math.cos(a) * d), _r0(s.y + math.sin(a) * d), w, h);
        if (!okSpot(i, c)) continue;
        // a wall across the long side, and perhaps one across each half
        var rooms = <_Room>[(-hw, -hh, hw, hh)];
        final long = w >= h;
        if ((long ? w : h) >= 460) {
          final pos = _r0((rnd() - .5) * .3 * (long ? w : h)), a0 = long ? -hh : -hw, gap = _r0(a0 + 90 + rnd() * (-2 * a0 - 180));
          c.divs.add(Divider(long, pos, a0, -a0, gap));
          rooms = long ? [(-hw, -hh, pos, hh), (pos, -hh, hw, hh)] : [(-hw, -hh, hw, pos), (-hw, pos, hw, hh)];
          final next = <_Room>[];
          for (final rm in rooms) {
            final (r0, r1, r2, r3) = rm;
            final rw = r2 - r0, rh = r3 - r1;
            if ((long ? rh >= 440 : rw >= 440) && rnd() < .8) {
              if (long) {
                final py = _r0(r1 + rh * (.4 + rnd() * .2)), gp = _r0(r0 + 90 + rnd() * (rw - 180));
                c.divs.add(Divider(false, py, r0, r2, gp));
                next.addAll([(r0, r1, r2, py), (r0, py, r2, r3)]);
              } else {
                final px = _r0(r0 + rw * (.4 + rnd() * .2)), gp = _r0(r1 + 90 + rnd() * (rh - 180));
                c.divs.add(Divider(true, px, r1, r3, gp));
                next.addAll([(r0, r1, px, r3), (px, r1, r2, r3)]);
              }
              continue;
            }
            next.add(rm);
          }
          rooms = next;
        }
        // one to three doors on different sides, not where an inner wall meets the outer one
        final area = w * h, nd = area < 240000 ? 1 : area < 400000 ? 2 : 3, sides = _shuffled4(rnd);
        for (var q = 0; q < 4 && c.doors.length < nd; q++) {
          final sd = sides[q], len = sd.isEven ? w : h;
          for (var tr = 0; tr < 30; tr++) {
            final pos = _r0((rnd() - .5) * (len - cabDoorW - 120));
            if (c.divs.any((v) => v.vertical == sd.isEven && (v.pos - pos).abs() < cabDoorW / 2 + 70)) continue;
            c.doors.add((sd, pos));
            break;
          }
        }
        if (c.doors.isEmpty) c.doors.add((sides[0], 0));
        cabins.add(c);
        _furnish(c, rooms, rnd, (rm, tier, kind, p) => out.add(Loot(++lid, i, c.x, c.y, 'f', (rnd() * 1e6).floor(), tier, p.$1, p.$2, p.$1, p.$2, cab: c.id, kind: kind)));
        break;
      }
    }
  }
  return (cabins, out);
}

/// What is in each room: a theme for the furniture, then the chest and the cabinets, barrels, crates and shelves to open.
void _furnish(Cabin c, List<_Room> rooms, double Function() rnd, void Function(_Room, int, String, (double, double)) add) {
  final hw = c.w / 2, hh = c.h / 2, area = c.w * c.h;
  final doorAt = [for (final (sd, pos) in c.doors) (sd == 1 ? hw : sd == 3 ? -hw : pos, sd == 2 ? hh : sd == 0 ? -hh : pos)];
  final gapAt = [for (final v in c.divs) v.vertical ? (v.pos, v.gap) : (v.gap, v.pos)];
  final placed = <(double, double, double, double)>[];
  bool clear(double x, double y, double w, double h, [double pad = 16]) =>
      !placed.any((q) => (q.$1 - x).abs() < (q.$3 + w) / 2 + pad && (q.$2 - y).abs() < (q.$4 + h) / 2 + pad) &&
      !doorAt.any((q) => hypot(q.$1 - x, q.$2 - y) < 100 + math.max(w, h) / 2) &&
      !gapAt.any((q) => hypot(q.$1 - x, q.$2 - y) < 80 + math.max(w, h) / 2);
  (double, double)? put(_Room rm, String kind, double w, double h, int wall) {
    final (r0, r1, r2, r3) = rm;
    for (var tr = 0; tr < 60; tr++) {
      final x0 = r0 + 34 + w / 2, x1 = r2 - 34 - w / 2, y0 = r1 + 34 + h / 2, y1 = r3 - 34 - h / 2;
      if (x1 <= x0 || y1 <= y0) return null;
      var x = x0 + rnd() * (x1 - x0), y = y0 + rnd() * (y1 - y0);
      if (wall == 0) y = y0;
      if (wall == 2) y = y1;
      if (wall == 3) x = x0;
      if (wall == 1) x = x1;
      if (!clear(x, y, w, h)) continue;
      x = _r0(x);
      y = _r0(y);
      placed.add((x, y, w, h));
      c.decor.add(Decor(kind, x, y, w, h, (rnd() * 1e6).floor(), wall));
      return (x, y);
    }
    return null;
  }

  void chair(double x, double y, int face) {
    placed.add((x, y, 30, 30));
    c.decor.add(Decor('chair', _r0(x), _r0(y), 30, 30, 0, face));
  }

  double size(int r) => (rooms[r].$3 - rooms[r].$1) * (rooms[r].$4 - rooms[r].$2);
  int wall(int n) => (rnd() * n).floor();
  final order = <int>[]; // biggest room first; equal ones stay in order
  for (var r = 0; r < rooms.length; r++) {
    final at = order.indexWhere((q) => size(q) < size(r));
    order.insert(at < 0 ? order.length : at, r);
  }
  for (final (rank, ri) in order.indexed) {
    final rm = rooms[ri];
    final (r0, r1, r2, r3) = rm;
    final rw = r2 - r0, rh = r3 - r1, theme = rank == 0 ? 'living' : ['bedroom', 'kitchen', 'study'][(rank - 1 + wall(3)) % 3];
    if (rw > 150 && rh > 150) put(rm, 'rug', math.min(190, rw - 120), math.min(120, rh - 120), -1);
    switch (theme) {
      case 'living':
        put(rm, 'fire', 96, 36, wall(4));
        final t = put(rm, 'table', 120, 72, -1);
        if (t != null) {
          for (final (dx, dy, f) in const [(0.0, -58.0, 2), (0.0, 58.0, 0), (-84.0, 0.0, 1), (84.0, 0.0, 3)]) {
            if (rnd() >= .7) continue;
            final x = t.$1 + dx, y = t.$2 + dy;
            if (clear(x, y, 30, 30, 4) && x > r0 + 40 && x < r2 - 40 && y > r1 + 40 && y < r3 - 40) chair(x, y, f);
          }
        }
        put(rm, 'plant', 26, 26, wall(4));
      case 'bedroom':
        put(rm, 'bed', 74, 118, wall(2) * 2);
        if (rw > 330) put(rm, 'bed', 74, 118, wall(2) * 2);
        put(rm, 'plant', 26, 26, wall(4));
      case 'kitchen':
        put(rm, 'counter', 150, 38, wall(2) * 2);
        final t = put(rm, 'table', 90, 60, -1);
        if (t != null) {
          for (final (dy, f) in const [(-50.0, 2), (50.0, 0)]) {
            final y = t.$2 + dy;
            if (clear(t.$1, y, 30, 30, 4) && y > r1 + 40 && y < r3 - 40) chair(t.$1, y, f);
          }
        }
        put(rm, 'plant', 26, 26, wall(4));
      default:
        final t = put(rm, 'table', 104, 56, wall(4));
        if (t != null) {
          final y = t.$2 + (t.$2 > (r1 + r3) / 2 ? -46 : 46);
          if (clear(t.$1, y, 30, 30, 4)) chair(t.$1, y, y > t.$2 ? 2 : 0);
        }
        put(rm, 'plant', 26, 26, wall(4));
        put(rm, 'plant', 26, 26, wall(4));
    }
  }
  void mk(_Room rm, int tier, String kind) {
    final (r0, r1, r2, r3) = rm;
    for (var q = 0; q < 70; q++) {
      final x = r0 + 50 + rnd() * (r2 - r0 - 100), y = r1 + 50 + rnd() * (r3 - r1 - 100);
      if (!clear(x, y, 34, 34, 10)) continue;
      placed.add((x, y, 34, 34));
      return add(rm, tier, kind, (_r0(c.x + x), _r0(c.y + y)));
    }
    if (kind == 'chest') add(rm, tier, kind, (_r0(c.x + (r0 + r2) / 2), _r0(c.y + (r1 + r3) / 2)));
  }

  final first = rooms[order.length > 1 ? order[1 + wall(order.length - 1)] : order[0]]; // not the biggest room, if there is another
  mk(first, area > 380000 && rnd() < .3 ? 3 : 2, 'chest');
  if (area > 420000) mk(rooms[order[wall(order.length)]], 2, 'chest');
  final nc = math.max(3, math.min(14, 2 + (area / 45000).floor()));
  for (var q = 0; q < nc; q++) {
    mk(rooms[q % rooms.length], 1, _cabKinds[wall(4)]);
  }
}

extension Cabins on World {
  Cabin? cabinAt(double x, double y, [double m = 0]) {
    for (final c in cabins) {
      if (c.inside(x, y, m)) return c;
    }
    return null;
  }

  /// Everything that may be in the way around a place: what you built, and the cabins' walls, furniture and doors.
  Iterable<Struct> _solidsNear(double x, double y, [double m = 150]) sync* {
    yield* structs;
    for (final c in cabins) {
      if (!c.inside(x, y, m)) continue;
      yield* c.walls;
      yield* c.gates;
    }
  }

  void _stepCabins(double dt) {
    for (final c in cabins) {
      for (final g in c.gates) {
        g.hurtT = math.max(0, g.hurtT - dt);
      }
    }
  }

  /// In the morning the doors are mended; smashed ones are shut again.
  void _mendDoors() {
    for (final c in cabins) {
      for (final g in c.gates) {
        g.hp = g.maxHp;
        if (g.broken) g.open = g.broken = false;
      }
    }
  }

  /// For an enemy going for this cabin door: the corner to walk round first, if it is not on the door's side.
  (double, double)? _round(Struct wall, double x, double y) => wall.cab?.approach(wall.side, x, y);
}

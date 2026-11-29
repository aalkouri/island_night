import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:islandnight/sim/shapes.dart';
import 'package:islandnight/sim/world.dart';

void main() {
  test('dragging ACT chooses which rock or tree is worked on', () {
    final w = World('ABCD'), p = w.addPlayer();
    final two = w.res.where((r) => r.hp > 0 && r.kind == ResKind.tree && hypot(r.x, r.y) > 900 && hypot(r.x, r.y) < 2500).take(2).toList();
    for (final r in w.res) {
      if (!two.contains(r) && hypot(r.x - two[0].x, r.y - two[0].y) < 300) r.hp = 0;
    }
    for (final (near, other) in [(two[0], 0.0)]) {
      p
        ..x = near.x - 36
        ..y = near.y;
      final hp = near.hp;
      void act(double? aim, double sec) {
        p.input
          ..act = true
          ..aiming = aim != null
          ..actAiming = aim != null
          ..aim = aim ?? 0
          ..actAim = aim ?? 0;
        for (var i = 0; i < sec * 30; i++) {
          w.mobs.clear();
          w.tick(1 / 30);
        }
      }

      act(pi, 1.5);
      expect(near.hp, hp); // the other way: nothing there
      expect(cos(p.facing), closeTo(-1, .01));
      act(other, 1);
      expect(near.hp, lessThan(hp));
    }
  });
}

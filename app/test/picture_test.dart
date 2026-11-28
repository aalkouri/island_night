// Starts the real game without a screen, plays a little and draws it. With SHOTS=<folder> set, it also saves the pictures there.
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:islandnight/game/island_game.dart';
import 'package:islandnight/main.dart';
import 'package:islandnight/sim/shapes.dart';
import 'package:islandnight/sim/world.dart';

void main() {
  testWidgets('draws the camp, the night, the shore and the snow', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final g = IslandGame(code: 'ABCD'), key = GlobalKey();
    await tester.runAsync(() async {
      await tester.pumpWidget(WidgetsApp(color: const Color(0xff000000), builder: (_, _) => RepaintBoundary(key: key, child: GameScreen(game: g))));
      for (var i = 0; i < 200 && !g.ready; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    });
    expect(g.ready, isTrue);

    Future<void> shot(String name, double x, double y, double clock) async {
      g.me.x = x;
      g.me.y = y;
      g.world.clock = clock;
      for (var i = 0; i < 90; i++) {
        g.update(1 / 60);
      }
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.takeException(), isNull);
      final dir = Platform.environment['SHOTS'];
      if (dir == null) return;
      await tester.runAsync(() async {
        final im = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
        final b = await im.toByteData(format: ui.ImageByteFormat.png);
        File('$dir/$name.png').writeAsBytesSync(b!.buffer.asUint8List());
      });
    }

    final tree = g.world.res.firstWhere((r) => r.kind == ResKind.tree && hypot(r.x, r.y) < 1200 && !inSnow(r.x, r.y));
    await shot('camp_day', 90, 60, 20);
    g.act = true;
    await shot('chop', tree.x + 34, tree.y + 6, 20);
    g.act = false;
    await shot('dusk', 90, 60, 105);
    await shot('night', 200, 120, 150);
    await shot('shore', 3540, 200, 30);
    await shot('snow', 100, -1500, 30);
  });
}

import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:islandnight/game/island_game.dart';
import 'package:islandnight/guide.dart';
import 'package:islandnight/main.dart';
import 'package:islandnight/profile.dart';
import 'package:islandnight/sim/world.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('the guide stops the game for each page, once', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final p = await Profile.load(), key = GlobalKey(), g = IslandGame(code: 'ABCD', profile: p);
    expect(p.hints, isEmpty);
    await tester.runAsync(() async {
      await tester.pumpWidget(WidgetsApp(color: const Color(0xff000000), builder: (_, _) => RepaintBoundary(key: key, child: GameScreen(game: g, onLeave: () {}))));
      for (var i = 0; i < 200 && !g.ready; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    });
    Future<void> snap(String name) async {
      final dir = Platform.environment['SHOTS'];
      if (dir == null) return;
      await tester.runAsync(() async {
        final im = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
        final b = await im.toByteData(format: ui.ImageByteFormat.png);
        File('$dir/$name.png').writeAsBytesSync(b!.buffer.asUint8List());
      });
    }

    Future<Hint?> next(void Function() set) async {
      for (var i = 0; i < 420 && g.hint.value == null; i++) {
        g.world.mobs.clear();
        g.me.hp = g.me.maxHp;
        g.me.sta = g.me.staMost;
        set();
        g.update(1 / 60);
      }
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.takeException(), isNull);
      return g.hint.value;
    }

    Future<void> read() async {
      expect(g.paused, isTrue);
      await tester.tap(find.text('Got it'));
      await tester.pump();
      expect([g.hint.value, g.paused], [null, false]);
    }

    void middle() {
      g.me.x = 60;
      g.me.y = 60;
    }

    expect(await next(middle), Hint.welcome);
    await snap('guide_welcome');
    await read();
    expect(await next(() => g.me.bag[DropKind.wood] = 5), Hint.fire);
    await read();
    g.me.bag[DropKind.stone] = 5;
    expect(await next(() => g.me.bag[DropKind.wood] = 10), Hint.bench);
    await snap('guide_bench');
    await read();
    expect(await next(() => g.world.clock = 92), Hint.dusk);
    await read();
    expect(await next(() => g.me.gun = Gun.pistol), Hint.gun);
    await tester.tap(find.text('Turn the guide off'));
    await tester.pump();
    expect([p.hints, g.paused], [null, false]);
    expect((await Profile.load()).hints, isNull);
    p.guide(true);
    expect((await Profile.load()).hints, isEmpty);
    p.seeHint('welcome');
    expect((await Profile.load()).hints, {'welcome'});
  });
}

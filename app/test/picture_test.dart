// Starts the real game without a screen, plays a little and draws it. With SHOTS=<folder> set, it also saves the pictures there.
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:islandnight/game/island_game.dart';
import 'package:islandnight/game/map_view.dart';
import 'package:islandnight/main.dart';
import 'package:islandnight/picker.dart';
import 'package:islandnight/profile.dart';
import 'package:islandnight/sim/shapes.dart';
import 'package:islandnight/sim/world.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
    for (final (i, k) in MobKind.values.indexed) {
      g.world.mobs.add(Mob(9000 + i, k, 1400 + (i % 4) * 70 - 90, 300 + (i ~/ 4) * 90 - 100, 1000)..hp = 700);
    }
    g.world.shots.add(Shot(1380, 300, 5, 0, 0, 9, glob: true));
    g.pressHit(true);
    g.aim = 0;
    await shot('creatures', 1400, 330, 30);
    g.pressHit(false);
    g.me.hp = g.me.maxHp;
    await shot('creatures_night', 1400, 330, 150);
    await tester.tap(find.text('🗺️'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(MapView), findsOneWidget);
    await shot('map', 1400, 330, 30);
    await tester.tap(find.text('✕'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(MapView), findsNothing);
    // everything that can be built, and its menus
    g.world.mobs.clear();
    g.world.fireLvl = 3;
    g.world.scrapFound = true;
    for (final k in [DropKind.wood, DropKind.stone, DropKind.food, DropKind.meat, DropKind.scrap]) {
      g.me.bag[k] = bagMax;
    }
    final put = [
      Struct(9901, StructKind.bench, -110, -60), Struct(9902, StructKind.chest, 110, -60), Struct(9903, StructKind.pot, -110, 60), Struct(9904, StructKind.smelter, 110, 60)..queue = 2..progress = 4,
      for (final (i, m) in ['', 'r', 'm'].indexed) ...[Struct(9910 + i, StructKind.wall, -60 + i * 60, -150, mat: m)..hp = 60..hurtT = 9, Struct(9920 + i, StructKind.gate, -120 + i * 120, 140, mat: m)..open = i == 1],
      Struct(9930, StructKind.wall, 170, -150, rot: 2), Struct(9931, StructKind.spike, -20, 190), Struct(9932, StructKind.trap, 50, 190),
    ];
    g.world.structs.addAll(put);
    g.me.slots.addAll([DropKind.steak, DropKind.tea, DropKind.trap]);
    g.me.gear.add('spear');
    for (final (i, k) in DropKind.values.indexed) {
      g.world.drops.add(Drop(9950 + i, k, -150 + i * 25, 235));
    }
    g.craft(recipes.firstWhere((r) => r.id == 'wall'));
    g.me.facing = 0;
    g.pressHit(false);
    await shot('built', 170, 0, 20);
    await tester.tap(find.text('⟳ Turn'));
    expect(g.rot, 1);
    final before = g.world.structs.length;
    g.me.facing = 0;
    g.me.x = 200;
    g.pressAct(true);
    expect(g.world.structs.length, before + 1);
    expect(g.act, isFalse); // placing does not also chop or open something
    g.placing = null;
    Future<void> menu(String name, Struct s) async {
      g.me.x = s.x + 70;
      g.me.y = s.y;
      g.panel.value = Panel(s);
      await tester.pump();
      await shot(name, s.x + 70, s.y, 20);
      expect(g.panel.value, isNotNull);
    }

    await menu('menu_craft', put[0]);
    await menu('menu_chest', put[1]);
    await tester.tap(find.text('All').first);
    expect(put[1].items[DropKind.wood], bagMax - 6); // one wall was paid for
    await menu('menu_pot', put[2]);
    await tester.tap(find.text('Cook').first);
    await menu('menu_smelter', put[3]);
    await tester.tap(find.text('✕'));
    expect(g.panel.value, isNull);
    await tester.pump();
    final press = await tester.startGesture(tester.getCenter(find.text('ATTACK')));
    await tester.pump();
    expect(g.hit, isTrue);
    await press.moveBy(const Offset(0, -50));
    expect(g.aim, closeTo(-1.57, .05));
    await press.up();
    expect((g.hit, g.aim), (false, null));
    g.world.hurt(g.me, 9999);
    for (var i = 0; i < 200; i++) {
      g.update(1 / 60);
    }
    await shot('game_over', 1400, 330, 30);
    expect(find.text('GAME OVER'), findsOneWidget);
  });
  testWidgets('choosing a class, unlocking one, and what a run leaves behind', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final p = await Profile.load()..gems = 60, key = GlobalKey();
    ClassDef? played;
    await tester.pumpWidget(WidgetsApp(color: const Color(0xff000000), builder: (_, _) => RepaintBoundary(key: key, child: ClassPicker(profile: p, onPlay: (c) => played = c))));
    await tester.runAsync(() async {
      for (final c in classes) {
        await precacheImage(AssetImage('assets/sprites/cls_${c.id}_front.webp'), key.currentContext!);
      }
    });
    await tester.tap(find.text('⛏️ Miner'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
    final dir = Platform.environment['SHOTS'];
    if (dir != null) {
      await tester.runAsync(() async {
        final im = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
        final b = await im.toByteData(format: ui.ImageByteFormat.png);
        File('$dir/picker.png').writeAsBytesSync(b!.buffer.asUint8List());
      });
    }
    await tester.tap(find.text('Unlock for 💎 50'));
    await tester.pump();
    expect(p.gems, 10);
    await tester.tap(find.text('PLAY'));
    expect(played!.id, 'miner');
    final g = IslandGame(code: 'ABCD', cls: played, profile: p);
    g.me.gems['kills'] = 3;
    g.me.xp = 100;
    g.bank();
    g.bank(); // not counted twice
    final q = await Profile.load();
    expect([q.gems, q.xp['miner'], q.last, q.owns(classById('miner')), q.owns(classById('legend'))], [13, 100, 'miner', true, false]);
    expect(IslandGame(code: 'ABCD', cls: played, profile: q).me.staMost, greaterThan(200));
  });
}

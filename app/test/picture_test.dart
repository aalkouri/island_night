// Starts the real game without a screen, plays a little and draws it. With SHOTS=<folder> set, it also saves the pictures there.
import 'dart:io';
import 'dart:math' show cos, sin;
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:islandnight/fishing.dart';
import 'package:islandnight/game/island_game.dart';
import 'package:islandnight/game/map_view.dart';
import 'package:islandnight/main.dart';
import 'package:islandnight/picker.dart';
import 'package:islandnight/profile.dart';
import 'package:islandnight/sim/shapes.dart';
import 'package:islandnight/sim/world.dart';
import 'package:islandnight/ui.dart';
import 'package:islandnight/lobby.dart';
import 'package:islandnight/account.dart';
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
        if (!g.world.over) g.me.hp = g.me.maxHp;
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
    g.world.mobs.add(Mob(9100, MobKind.charger, 1330, 350, 1000)..trapT = 12);
    g.notice('Fire is low - bring wood!', 9);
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
      Struct(9940, StructKind.gun, -190, 20)..angle = 3.6, Struct(9941, StructKind.flame, 190, 20)..angle = .5..firing = 5, Struct(9942, StructKind.dish, -60, 60),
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
    expect(tester.getSize(find.widgetWithText(Btn, 'Rotate')), tester.getSize(find.widgetWithText(Btn, 'Done')));
    await tester.tap(find.text('Rotate'));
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
    expect(find.text('Stone Axe'), findsOneWidget);
    g.me.gear.add('axe');
    await menu('menu_craft', put[0]);
    expect(find.text('Stone Axe'), findsNothing);
    await tester.dragUntilVisible(find.text('Defensive Structures'), find.byType(Scrollable).last, const Offset(0, -150));
    await shot('menu_craft2', put[0].x + 70, put[0].y, 20);
    expect(find.text('Defensive Structures'), findsOneWidget);
    await menu('menu_chest', put[1]);
    await tester.tap(find.text('All').first);
    expect(put[1].items[DropKind.wood], bagMax - 6); // one wall was paid for
    await menu('menu_pot', put[2]);
    await tester.tap(find.text('Cook').first);
    await menu('menu_smelter', put[3]);
    await tester.tap(find.text('✕'));
    expect(g.panel.value, isNull);
    await tester.pump();
    final pull = await tester.startGesture(tester.getCenter(find.text('🛠️').evaluate().isEmpty ? find.text('ATTACK') : find.textContaining(RegExp('^(ACT|OPEN|FEED|CRAFT|CHOP|MINE|PICK|COOK|CAST|SMELT|CHEST|UPGRADE)')).first));
    await pull.moveBy(const Offset(50, 0));
    expect(g.actAim, closeTo(0, .05)); // ACT is aimed the same way
    await pull.up();
    expect((g.act, g.actAim), (false, null));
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
    expect(find.textContaining('Days survived'), findsNothing); // counted up one by one
    for (var i = 0; i < 90; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await shot('game_over2', 1400, 330, 30);
    expect(find.textContaining('Days survived'), findsOneWidget);
    expect(find.textContaining('Your gems'), findsOneWidget);
  });
  testWidgets('draws the outer islands, boats, sharks, traders and the fishing game', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final code = [for (var i = 0; i < 99; i++) 'T$i'].firstWhere((c) => 'fsdml'.split('').every((b) => World(c).islands.skip(1).any((i) => i.b == b)));
    final g = IslandGame(code: code), key = GlobalKey(), w = g.world;
    await tester.runAsync(() async {
      await tester.pumpWidget(WidgetsApp(color: const Color(0xff000000), builder: (_, _) => RepaintBoundary(key: key, child: GameScreen(game: g))));
      for (var i = 0; i < 200 && !g.ready; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    });
    Future<void> shot(String name, double x, double y, double clock, {int frames = 90, bool move = true}) async {
      if (move) {
        g.me
          ..x = x
          ..y = y
          ..isl = -1;
      }
      w.clock = clock;
      for (var i = 0; i < frames; i++) {
        g.me.hp = g.me.maxHp;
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

    g.setZoom(.6);
    for (final b in ['f', 's', 'd', 'm', 'l']) {
      final s = w.islands.firstWhere((s) => s.b == b && s.s > 0);
      final (ux, uy) = homeDir(s.x, s.y);
      await shot('isl_$b', s.x + ux * s.r * .38, s.y + uy * s.r * .38, 20); // where the forest meets the rest
      await shot('isl_${b}_in', s.x - ux * s.r * .3, s.y - uy * s.r * .3, 20);
      final a = .3, e = edgeR(s, a) - 60;
      await shot('isl_${b}_shore', s.x + cos(a) * e, s.y + sin(a) * e, 20);
    }
    g.setZoom(.85);
    final lava = w.lava.first;
    await shot('lava', lava.x + lava.r + 90, lava.y, 20);
    await shot('lava_night', lava.x + lava.r + 90, lava.y, 150);
    final l = w.loot.firstWhere((l) => l.trader == 3);
    await shot('trader', l.x, l.y + 30, 20);
    for (final t in [1, 2, 3]) {
      final c = w.loot.firstWhere((l) => l.tier == t);
      await shot('chest$t', c.cx + 40, c.cy, 20);
    }
    g.me
      ..x = l.tx + 40
      ..y = l.ty;
    g.me.bag[DropKind.scrap] = 60;
    w.mobs.clear();
    g.panel.value = Panel(null, l);
    await shot('menu_trader', l.tx + 40, l.ty, 20);
    expect(find.text('Makeshift Pistol'), findsOneWidget);
    await tester.tap(find.text('Trade').at(1));
    expect(g.me.gun, Gun.pistol);
    await tester.tap(find.text('✕'));
    await tester.pump();
    g.me.ability = true;
    g.me.facing = 0;
    g.pressHit(true);
    g.aim = 0;
    w.turrets.add(Turret(l.tx + 40, l.ty - 80, g.me.id));
    w.zones.add(Zone(true, l.tx + 40, l.ty, 200, 8));
    await shot('gun', l.tx + 40, l.ty + 60, 20);
    g.pressHit(false);
    await tester.tap(find.textContaining('🔫'));
    expect(g.me.gun, isNull);
    // with a gun in the hand, the pickaxe still comes out to mine
    g.world.nextWeapon(g.me);
    expect(g.me.gun, Gun.pistol);
    final rock = w.res.firstWhere((r) => r.kind == ResKind.rock && r.hp > 0 && r.isl == g.me.isl);
    g.me
      ..x = rock.x - 34
      ..y = rock.y + 6
      ..hp = g.me.maxHp * .6
      ..sta = 30;
    g.setZoom(1.8);
    g.pressAct(true);
    await shot('mine_gun', rock.x - 34, rock.y + 6, 20, frames: 10);
    g.pressAct(false);
    g.world.reload(g.me);
    await shot('reload', rock.x - 34, rock.y + 6, 20, frames: 24);
    // the rifle being aimed, and being reloaded
    g.me.gear.add('rifle');
    g.me
      ..gun = Gun.rifle
      ..mag[Gun.rifle] = 1
      ..bag[DropKind.ammoR] = 5
      ..reload = 0;
    for (final (n, a) in [0.0, 2.2, -1.2].indexed) {
      g.me
        ..raised = 0
        ..mag[Gun.rifle] = 1;
      g.pressHit(true);
      g.aim = a;
      await shot('rifle_aim$n', rock.x - 34, rock.y + 6, 20, frames: 24);
      expect(find.text('AIM'), findsOneWidget);
      g.pressHit(false);
      g.world.nextWeapon(g.me);
      g.me.gun = Gun.rifle;
    }
    g.me.mag[Gun.rifle] = 0;
    g.world.reload(g.me);
    await shot('rifle_reload', rock.x - 34, rock.y + 6, 20, frames: 30);
    g.me.gun = null;
    // what each class carries, from the front and from the side
    g.setZoom(1.2);
    final crowd = [for (final c in classes) w.addPlayer(c)];
    await tester.runAsync(() async {
      for (final p in crowd) {
        await g.meet(p);
      }
    });
    for (final (i, p) in crowd.indexed) {
      p
        ..x = 60 + (i % 4 - 1.5) * 75
        ..y = 170 + (i ~/ 4) * 80
        ..facing = i.isOdd ? 0 : 1.57;
    }
    await shot('carried', 60, 250, 20);
    w.players.removeWhere(crowd.contains);
    // at sea: one of each boat, a shark, pools
    var x = 0.0, y = 0.0;
    for (var a = 0.0; w.nearestShore(x, y).$2 < 900 || !w.isWater(x, y); a += .1) {
      x = cos(a) * (4500 + a * 200);
      y = sin(a) * (4500 + a * 200);
    }
    for (final (i, k) in [DropKind.boat, DropKind.sloop, DropKind.galleon].indexed) {
      w.boats.add(Boat(800 + i, k, x, y + (i - 1) * 190, i == 2 ? 3.1 : .4));
    }
    final b = w.boats[1]..life = 900;
    b.riders.add(g.me.id);
    g.me.boat = b;
    w.sharks.add(Shark(810, x + 170, y - 40, 3, b)..cd = 60);
    for (var k = 1; k < 4; k++) {
      w.pools.add(Pool(820 + k, -1, x - 130, y - 180 + k * 110, k, 3, 99));
    }
    g.me.slots.addAll([DropKind.fishc, DropKind.fishr, DropKind.fishl, DropKind.boat, DropKind.campfire]);
    await shot('sea', 0, 0, 20, frames: 30, move: false);
    w.sharks.single.bite = .2;
    await shot('shark_bite', 0, 0, 20, frames: 2, move: false);
    w.clock = 150;
    await shot('storm', 0, 0, 150, frames: 40, move: false);
    w.sharks.add(Shark(811, x - 120, y - 60, 3, b)..cd = 60);
    await shot('shark_leap', 0, 0, 20, frames: 24, move: false);
    w.sharks.clear();
    // rowing: one person moves the front oar, two move both
    final row = w.boats[0], w3 = w.boats[2];
    b.riders.clear();
    g.me
      ..boat = row
      ..sta = 30;
    final zoom = g.userZoom;
    g.setZoom(1.8);
    for (final n in [1, 2]) {
      row.riders
        ..clear()
        ..addAll([g.me.id, if (n == 2) 99]);
      g.stickAt = const Offset(100, 600);
      g.stickTo = const Offset(200, 600);
      for (var i = 0; i < 3; i++) {
        await shot('row$n$i', 0, 0, 20, frames: i == 0 ? 60 : 14, move: false);
      }
    }
    g.stickAt = g.stickTo = null;
    // every boat from four sides, alone and full, with everyone inside it
    row.riders.clear();
    final mates = [for (var i = 0; i < 3; i++) w.addPlayer(classes[i + 1])];
    await tester.runAsync(() async {
      for (final m in mates) {
        await g.meet(m);
      }
    });
    for (final (i, k) in [DropKind.boat, DropKind.sloop, DropKind.galleon].indexed) {
      final q = w.boats[i];
      w.boats
        ..clear()
        ..add(q);
      for (final (j, a) in [0.0, 1.5708, 3.1416, -1.5708].indexed) {
        final all = j == 0 || j == 1 || j == 3;
        q
          ..life = q.def.life * [1.0, .5, .9, .2][j]
          ..angle = a
          ..x = x
          ..y = y
          ..riders.clear()
          ..riders.add(g.me.id);
        g.me.boat = q;
        for (final (n, m) in mates.indexed) {
          final on = all && n + 1 < q.def.riders && j != 1;
          m
            ..hp = m.maxHp
            ..isl = -1
            ..x = on ? x : x + 9000
            ..y = y
            ..boat = on ? q : null;
          if (on) q.riders.add(m.id);
        }
        await shot('ride_${k.name}$j', 0, 0, 20, frames: 70, move: false);
      }
      w.boats
        ..clear()
        ..addAll([row, b, if (i < 2) w3]);
    }
    for (final m in mates) {
      w.players.remove(m);
    }
    row.riders.clear();
    b.riders.clear();
    g.me.boat = null;
    g.setZoom(zoom);
    // a boat is shown before it is put down
    w.boats.clear();
    g.me.facing = 0;
    g.tapSlot(g.me.slots.indexOf(DropKind.boat));
    await shot('boat_ghost', homeR + 10, 0, 20);
    expect(w.boats, isEmpty);
    g.tapSlot(g.me.slots.indexOf(DropKind.boat));
    expect(g.boatSlot, -1);
    g.tapSlot(g.me.slots.indexOf(DropKind.boat));
    g.me.facing = 0;
    g.pressAct(true);
    expect([w.boats.length, g.boatSlot, g.act], [1, -1, false]);
    w.boats.clear();
    // fishing
    g.me.gear.add('rod');
    final pool = Pool(830, 0, homeR + 60, 0, 2, 2, 99);
    w.pools.add(pool);
    g.me
      ..x = homeR - 40
      ..y = 0
      ..fishing = pool;
    g.fishing.value = pool;
    await tester.pump();
    final st = tester.state<FishingState>(find.byType(FishingView));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 33));
    }
    await shot('fishing', homeR - 40, 0, 20, frames: 4);
    st.done = .99;
    for (var i = 0; i < 400 && g.fishing.value != null; i++) {
      w.time += 1 / 30;
      st.hold = st.fish > st.zoneAt;
      await tester.pump(const Duration(milliseconds: 33));
    }
    expect(g.fishing.value, isNull);
    await tester.pump();
    expect(find.byType(FishingView), findsNothing);
    final s1 = w.islands[1];
    w.fires.add(Fire(s1.x, s1.y, 1, fuel: 120));
    await shot('camp_island_night', s1.x + 70, s1.y + 60, 150);
    await tester.tap(find.text('🗺️'));
    await tester.pump(const Duration(milliseconds: 100));
    await shot('map_islands', s1.x + 70, s1.y + 60, 20);
  });
  testWidgets('draws cabins, villages, cult camps and the vendor; saves and goes on', (tester) async {
    SharedPreferences.setMockInitialValues({'hints': <String>['off']});
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final code = ['ABCD', 'WXYZ', 'QRST', 'MNPL'].firstWhere((c) => World(c).villages.any((v) => v.cult) && World(c).villages.any((v) => !v.cult));
    final p = await Profile.load(), key = GlobalKey();
    final g = IslandGame(code: code, profile: p), w = g.world;
    var left = false;
    await tester.runAsync(() async {
      await tester.pumpWidget(WidgetsApp(color: const Color(0xff000000), builder: (_, _) => RepaintBoundary(key: key, child: GameScreen(game: g, onLeave: () => left = true))));
      for (var i = 0; i < 200 && !g.ready; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    });
    Future<void> snap(String name) async {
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

    Future<void> shot(String name, double x, double y, double clock, {int isl = 0, int frames = 90}) async {
      g.me
        ..x = x
        ..y = y
        ..isl = isl;
      w.clock = clock;
      for (var i = 0; i < frames; i++) {
        g.me.hp = g.me.maxHp;
        g.update(1 / 60);
      }
      await snap(name);
    }

    final big = [...w.cabins.where((c) => c.isl == 0)]..sort((a, b) => (b.w * b.h).compareTo(a.w * a.h));
    g.setZoom(.6);
    for (final (i, c) in big.take(3).indexed) {
      await shot('cabin_out$i', c.x, c.y + c.h / 2 + 130, 20);
      c.gates.first.open = true;
      final l = w.loot.firstWhere((l) => l.cab == c.id)..open = true;
      await shot('cabin_in$i', l.cx, l.cy + 24, 20);
    }
    await shot('cabin_night', big.first.x, big.first.y, 150);
    for (final (n, cult) in [('village', false), ('cult', true)]) {
      final v = w.villages.firstWhere((v) => v.cult == cult);
      w.mobs.clear();
      for (var i = 0; i < 4; i++) {
        w.mobs.add(Mob(9000 + i, [cult ? MobKind.mage : MobKind.archer, cult ? MobKind.zealot : MobKind.villager][i % 2], v.x - 100 + i * 60, v.y - 90, 200, isl: v.isl)..aim = i == 0 ? .9 : 0);
      }
      w.shots.add(Shot(v.x + 60, v.y + 60, 10, 0, 0, 9, fire: true));
      await shot('${n}_day', v.x, v.y + 140, 20, isl: v.isl, frames: 45);
    }
    w.mobs.clear();
    for (final b in ['s', 'd', 'l', 'f']) {
      final l = w.loot.where((l) => l.cab == 0 && l.b == b).firstOrNull;
      if (l != null) await shot('spot_$b', l.x, l.y + 60, 20, isl: l.isl);
    }
    g.setZoom(.85);
    w
      ..night = 3
      ..clock = 11;
    for (var i = 0; i < 30; i++) {
      w.tick(1 / 30);
      if (w.vendor == null) await shot('vendor0', 0, 120, 11, frames: 2);
    }
    for (var i = 0; i < 4000 && w.vendor!.st == VendorState.sailIn; i++) {
      w.tick(1 / 30);
      final v = w.vendor!;
      if (hypot(v.bx - v.sx, v.by - v.sy) < 300) await shot('vendor_boat', v.sx - cos(v.sa) * 100, v.sy - sin(v.sa) * 100, 20, frames: 60);
    }
    for (var i = 0; i < 4000 && w.vendor!.st == VendorState.walkIn; i++) {
      g.me
        ..x = 0
        ..y = 120;
      w.tick(1 / 30);
    }
    expect(w.vendor!.st, VendorState.trade);
    await shot('vendor_camp', w.vendor!.x + 50, w.vendor!.y + 20, 60, frames: 20);
    // the menu, saving, and going on
    g.me.bag[DropKind.wood] = 9;
    await tester.tap(find.text('☰'));
    await tester.pump();
    await tester.tap(find.text('👥 Make this game multiplayer'));
    await tester.pump();
    expect(find.textContaining('friends will be able to join'), findsOneWidget);
    await tester.tap(find.text('🎮 Controls'));
    await snap('menu_pause');
    expect(g.paused, isTrue);
    await tester.tap(find.text('💾 Save game'));
    await tester.pump();
    await tester.tap(find.text('✕'));
    await tester.pump();
    expect(g.paused, isFalse);
    await tester.tap(find.text('☰'));
    await tester.pump();
    await tester.ensureVisible(find.text('Save and leave'));
    await tester.pump();
    await tester.tap(find.text('Save and leave'));
    expect(left, isTrue);
    var q = await Profile.load();
    expect(q.saved!['day'], 3);
    var plays = 0, goes = 0;
    q.rename('  Amy <3 the Brave One');
    expect([q.name, q.shownName], ['Amy 3 the Br', 'Amy 3 the Br']);
    await tester.pumpWidget(WidgetsApp(color: const Color(0xff000000), builder: (_, _) => RepaintBoundary(key: key, child: LobbyPage(profile: q, onPlay: (_) => plays++, onContinue: () => goes++))));
    await snap('picker_saved');
    await tester.tap(find.text('Got it')); // today's quests
    await tester.pump();
    await tester.tap(find.textContaining('Continue:'));
    expect(goes, 1);
    await tester.ensureVisible(find.text('NEW GAME'));
    await tester.pump();
    await tester.tap(find.text('NEW GAME'));
    await tester.pump();
    await snap('picker_sure');
    expect(plays, 0);
    await tester.tap(find.text('New game'));
    expect(plays, 1);
    final again = IslandGame.load(q.saved!, profile: q);
    expect([again.world.code, again.world.night, again.me.bag[DropKind.wood], again.me.cls.id], [code, 3, 9, g.me.cls.id]);
    expect(again.explored.cells.length, greaterThan(20));
    // a lost run is not kept
    await tester.runAsync(() async {
      await tester.pumpWidget(WidgetsApp(color: const Color(0xff000000), builder: (_, _) => GameScreen(game: again)));
      for (var i = 0; i < 200 && !again.ready; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    });
    again.world.hurt(again.me, 9999);
    for (var i = 0; i < 30; i++) {
      again.update(1 / 60);
    }
    q = await Profile.load();
    expect([q.saved, q.best], [null, 2]);
  });
  testWidgets('choosing a class, unlocking one, and what a run leaves behind', (tester) async {
    SharedPreferences.setMockInitialValues({'hints': <String>['off']});
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final p = await Profile.load()..gems = 60, key = GlobalKey();
    var done = 0;
    final played = classById('miner');
    await tester.pumpWidget(WidgetsApp(color: const Color(0xff000000), builder: (_, _) => RepaintBoundary(key: key, child: ClassPicker(profile: p, onDone: () => done++))));
    await tester.runAsync(() async {
      for (final c in classes) {
        await precacheImage(AssetImage('assets/sprites/cls_${c.id}_front.webp'), key.currentContext!);
      }
    });
    await tester.pump(const Duration(milliseconds: 100));
    Future<void> snap(String n) async {
      final dir = Platform.environment['SHOTS'];
      if (dir == null) return;
      await tester.runAsync(() async {
        final im = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
        final b = await im.toByteData(format: ui.ImageByteFormat.png);
        File('$dir/$n.png').writeAsBytesSync(b!.buffer.asUint8List());
      });
    }

    await snap('picker_tiers');
    await tester.dragUntilVisible(find.text('⛏️ Miner'), find.byType(Scrollable).last, const Offset(0, -150));
    await tester.pump();
    await tester.tap(find.text('⛏️ Miner'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
    await snap('picker');
    await tester.tap(find.text('Buy'));
    await tester.pump();
    expect([p.gems, p.last, done], [10, 'miner', 1]);
    await tester.drag(find.byType(Scrollable).last, const Offset(0, -700));
    await tester.pump();
    await tester.tap(find.textContaining('🔒 120 💎').first, warnIfMissed: false);
    await tester.pump();
    expect(find.text('Buy'), findsNothing); // not enough diamonds
    final g = IslandGame(code: 'ABCD', cls: played, profile: p);
    g.me.gems['kills'] = 3;
    g.me.xp = 100;
    g.bank();
    g.bank(); // not counted twice
    final q = await Profile.load();
    expect([q.gems, q.xp['miner'], q.last, q.owns(classById('miner')), q.owns(classById('legend'))], [13, 100, 'miner', true, false]);
    expect(IslandGame(code: 'ABCD', cls: played, profile: q).me.staMost, greaterThan(200));
  });
  testWidgets('signing in by emailed code: progress goes to the account, and comes back', (tester) async {
    SharedPreferences.setMockInitialValues({'profile': '{"gems":70,"owned":["miner"],"xp":{"miner":50},"last":"miner","best":4}'});
    tester.view.physicalSize = const Size(1220, 2712);
    tester.view.devicePixelRatio = 2.8125;
    addTearDown(tester.view.reset);
    final calls = <String>[], real = Account.post;
    Map<String, dynamic>? stored;
    var auth = true;
    Account.post = (path, b) async {
      calls.add(path);
      if (path.endsWith('start')) return {'ok': true};
      if (path.endsWith('verify')) return b['code'] == '123456' ? {'ok': true, 'email': 'a@b.co', 'token': 'tok'} : {'ok': false, 'err': 'Wrong code.'};
      if (path.endsWith('google')) return {'ok': false, 'err': 'Google says no.'};
      if (path.endsWith('app/profile')) {
        if (!auth) return {'ok': false, 'err': 'auth'};
        if (b['put'] != null) stored = (b['put'] as Map).cast<String, dynamic>();
        return {'ok': true, 'app': stored, 'inf': false};
      }
      return {'ok': true};
    };
    addTearDown(() => Account.post = real);
    final p = await Profile.load(), key = GlobalKey();
    Future<void> snap(String n) async {
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.takeException(), isNull);
      final dir = Platform.environment['SHOTS'];
      if (dir == null) return;
      await tester.runAsync(() async {
        for (final a in ['bg_tall', 'panel', 'field', 'play', 'classbtn', 'logo', 'atom', 'diamond']) {
          await precacheImage(a == 'panel' ? const ExactAssetImage('assets/ui/panel.webp', scale: 2) : a == 'field' ? const ExactAssetImage('assets/ui/field.webp', scale: 3.5) : a == 'classbtn' ? const ExactAssetImage('assets/ui/classbtn.webp', scale: 3) : AssetImage('assets/ui/$a.webp') as ImageProvider, key.currentContext!);
        }
      });
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(() async {
        final im = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
        final b = await im.toByteData(format: ui.ImageByteFormat.png);
        File('$dir/$n.png').writeAsBytesSync(b!.buffer.asUint8List());
      });
    }

    await tester.pumpWidget(WidgetsApp(
      color: const Color(0xff000000),
      builder: (_, _) => RepaintBoundary(key: key, child: TitleScreens(profile: p, onPlay: (_) {})),
    ));
    await snap('front');
    expect(tester.getTopLeft(find.text('SINGLE PLAYER')).dy - tester.getBottomLeft(find.bySemanticsLabel('Island Night')).dy, greaterThan(200)); // the logo stands apart, at the top
    expect([find.byType(Field).evaluate().length, find.byType(GoogleBtn).evaluate().length], [0, 0]);
    await tester.tap(find.text('SINGLE PLAYER')); // no account needed
    await tester.pump();
    expect([find.byType(LobbyPage).evaluate().length, p.signedIn, p.gems], [1, false, 70]);
    expect(find.text('Got it'), findsOneWidget); // the quests pop up, once a day
    await snap('quests');
    await tester.tap(find.text('Got it'));
    await snap('lobby_guest');
    await tester.tap(find.text('‹ Back'));
    await tester.pump();
    await tester.tap(find.text('MULTIPLAYER'));
    await tester.pump();
    await snap('login');
    await tester.tap(find.text('Switch to single player'));
    await tester.pump();
    expect([find.byType(LobbyPage).evaluate().length, find.text('Single player').evaluate().length], [1, 1]);
    await tester.tap(find.text('‹ Back'));
    await tester.pump();
    await tester.tap(find.text('MULTIPLAYER'));
    await tester.pump();
    expect(tester.getTopLeft(find.byType(GoogleBtn)).dy - tester.getBottomLeft(find.bySemanticsLabel('Island Night')).dy, greaterThan(60));
    var google = 0;
    Account.google = () async => google++ == 0 ? null : 'bad';
    for (final says in ['Google sign-in was cancelled.', 'Google says no.']) {
      await tester.tap(find.text('Sign in with Google'));
      await tester.pump();
      await tester.pump();
      expect([p.signedIn, find.text(says).evaluate().length], [false, 1]);
    }
    await tester.tap(find.text('EMAIL ME A CODE'));
    await tester.pump();
    expect(find.text('Enter your email address.'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('email')), 'a@b.co');
    await tester.tap(find.text('EMAIL ME A CODE'));
    await tester.pump();
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('code')), '999999');
    await tester.tap(find.text('VERIFY & PLAY'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Wrong code.'), findsOneWidget);
    await snap('login_code');
    await tester.enterText(find.byKey(const ValueKey('code')), '123456');
    await tester.tap(find.text('VERIFY & PLAY'));
    for (var i = 0; i < 6; i++) {
      await tester.pump();
    }
    expect([p.signedIn, p.gems, p.owns(classById('miner')), stored!['gems']], [true, 70, true, 70]); // the guest's progress came along
    expect([find.byType(LobbyPage).evaluate().length, find.text('Multiplayer').evaluate().length], [1, 1]); // straight to your character
    await tester.tap(find.text('Got it'));
    await tester.pump();
    await tester.tap(find.text('‹ Back'));
    await tester.pump();
    await tester.tap(find.text('MULTIPLAYER')); // already signed in: not asked again
    await tester.pump();
    expect([find.byType(LobbyPage).evaluate().length, find.byType(LoginPage).evaluate().length], [1, 0]);
    await tester.enterText(find.byType(Field), 'Amelia');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await snap('lobby');
    expect(find.text('Switch to single player'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 170));
    await snap('lobby2');
    expect(p.name, 'Amelia');
    await tester.pump(const Duration(seconds: 4)); // sent a moment later
    expect(stored!['name'], 'Amelia');
    p.signOut();
    await tester.pump();
    expect([p.gems, p.signedIn, find.byType(LoginPage).evaluate().length], [0, false, 1]);
    stored!['gems'] = 500; // played on another phone meanwhile
    stored!['at'] = DateTime.now().millisecondsSinceEpoch + 9999999;
    await p.signIn('a@b.co', 'tok');
    expect([p.gems, p.name, p.best], [500, 'Amelia', 4]);
    final g = IslandGame(code: 'ABCD', profile: p);
    expect([g.me.name, g.me.best], ['Amelia', 4]);
    auth = false;
    await p.sync();
    expect([p.signedIn, p.message], [false, 'Your session expired. Please sign in again.']);
    await tester.pump();
    expect(find.byType(LoginPage), findsOneWidget);
  });
}

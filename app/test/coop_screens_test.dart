import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart' hide Table;
import 'package:flutter_test/flutter_test.dart';
import 'package:islandnight/account.dart';
import 'package:islandnight/coop.dart';
import 'package:islandnight/game/island_game.dart';
import 'package:islandnight/lobby.dart';
import 'package:islandnight/main.dart';
import 'package:islandnight/profile.dart';
import 'package:islandnight/sim/world.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'coop_test.dart' hide main;

void main() {
  final key = GlobalKey();
  Future<void> snap(WidgetTester tester, String name) async {
    final dir = Platform.environment['SHOTS'];
    if (dir == null) return;
    await tester.runAsync(() async {
      final im = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
      final b = await im.toByteData(format: ui.ImageByteFormat.png);
      File('$dir/$name.png').writeAsBytesSync(b!.buffer.asUint8List());
    });
  }

  Widget frame(Widget w) => WidgetsApp(color: const Color(0xff000000), builder: (_, _) => RepaintBoundary(key: key, child: w));
  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'token': 't', 'email': 'a@b.cd', 'hints': ['off']});
    Account.post = (_, _) async => {'ok': false, 'err': 'offline'};
  }

  Future<void> load(WidgetTester tester, IslandGame g) async {
    await tester.runAsync(() async {
      await tester.pumpWidget(frame(GameScreen(key: ObjectKey(g), game: g, onLeave: () {})));
      for (var i = 0; i < 200 && !g.ready; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    });
    expect(g.ready, isTrue);
  }

  testWidgets('hosting from the menu, and a guest shows up', (tester) async {
    phone(tester);
    final p = (await tester.runAsync(Profile.load))!, relay = Relay(), g = IslandGame(code: 'ABCD', profile: p);
    await load(tester, g);
    g.openRoom(relay.open);
    await tester.pump();
    for (var i = 0; i < 8; i++) {
      g.update(1 / 30);
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect([g.host!.open, g.shared, g.hud.value.room], [true, false, '👥 WXYZ · 1/4']);
    final c = CoopGuest('wxyz', 'x', name: 'Ann', cls: classes.last, xp: {}, best: 3, connect: relay.open);
    var why = '?';
    c.join().then((s) => why = s);
    for (var i = 0; i < 40; i++) {
      g.world.mobs.clear();
      g.update(1 / 30);
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect([why, g.shared, g.world.players.length], ['', true, 2]);
    final ann = Phone(c), q = g.world.players.last;
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30))); // their picture
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(g.art.spr['cls_${classes.last.id}_front'], isNotNull);
    g.me
      ..x = 60
      ..y = 70;
    c.me
      ..x = 110
      ..y = 70;
    for (var i = 0; i < 60; i++) {
      g.world.mobs.clear();
      ann.frame();
      g.update(1 / 30);
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(tester.takeException(), isNull);
    expect(q.x, closeTo(110, 2));
    await snap(tester, 'coop_host');
    // the menu does not stop a game that friends play in
    await tester.tap(find.text('☰'));
    await tester.pump();
    expect(g.paused, isFalse);
    expect(find.text('Room code: WXYZ'), findsOneWidget);
    await snap(tester, 'coop_menu');
    q
      ..hp = 0
      ..down = true;
    for (var i = 0; i < 6; i++) {
      ann.frame();
      g.update(1 / 30);
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(c.me.down, isTrue);
    await tester.ensureVisible(find.text('Stop multiplayer'));
    await tester.tap(find.text('Stop multiplayer'));
    await tester.pump();
    expect([g.host, g.world.players.length, g.world.away.length], [null, 1, 1]);
    c.leave();
    g.update(1 / 30);
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets('being a guest, until the host goes', (tester) async {
    phone(tester);
    final p = (await tester.runAsync(Profile.load))!, t = Table();
    p.saved = {'cls': 'x', 'day': 9};
    t.host.start();
    await tester.pump();
    final c = CoopGuest('WXYZ', 'a', name: 'Ann', cls: classes.first, xp: p.xp, best: 0, connect: t.relay.open);
    c.join();
    Future<void> run(int n, [IslandGame? g]) async {
      for (var i = 0; i < n; i++) {
        t.w.mobs.clear();
        t.w.tick(1 / 30);
        t.host
          ..tell(t.w.events)
          ..step(1 / 30);
        t.w.events.clear();
        g?.update(1 / 30);
        await tester.pump(const Duration(milliseconds: 16));
      }
    }

    await run(20);
    final g = IslandGame.guest(c, profile: p);
    await load(tester, g);
    final q = t.w.players.last;
    q.bag[DropKind.wood] = 27;
    q.gems['finds'] = 4;
    t.me
      ..x = q.x + 40
      ..y = q.y + 20
      ..name = 'Bob';
    await run(60, g);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    g.craft(recipes.firstWhere((r) => r.id == 'spear'));
    await run(30, g);
    expect(tester.takeException(), isNull);
    expect([g.hud.value.bag[DropKind.wood], g.shared], [27, true]);
    await snap(tester, 'coop_guest');
    t.me
      ..hp = 0
      ..down = true;
    await run(8, g);
    g.pressAct(true);
    await run(60, g);
    expect(g.hud.value.toast, startsWith('Helping Bob up'));
    await snap(tester, 'coop_revive');
    g.pressAct(false);
    q
      ..hp = 0
      ..down = true;
    t.me.down = false;
    await run(8, g);
    expect(g.hud.value.banner, contains('You are down'));
    await snap(tester, 'coop_down');
    for (var i = 0; i < 70; i++) {
      g.update(1 / 30);
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(g.hud.value.banner, 'Waiting for the host...');
    t.relay.ctl(t.relay.guests.values.first, {'t': 'end', 'm': 'The host has left the game.'});
    await tester.pump();
    g.update(1 / 30);
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.textContaining('The host has left the game.'), findsOneWidget);
    g.save();
    expect([p.gems, p.saved!['day']], [4, 9]); // diamonds are kept; their own saved game is left alone
    t.host.close();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets('the multiplayer lobby', (tester) async {
    phone(tester);
    final p = (await tester.runAsync(Profile.load))!;
    p.quests.shown = true;
    p.saved = {'cls': classes.first.id, 'day': 4};
    final hosted = <ClassDef?>[], codes = <String>[];
    await tester.pumpWidget(frame(LobbyPage(
      profile: p,
      multi: true,
      onPlay: (_) => fail('not alone'),
      onContinue: () => fail('not alone'),
      onHost: hosted.add,
      onJoin: (_, c) async {
        codes.add(c);
        return 'There is no game with that code.';
      },
    )));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
    await tester.pump();
    await tester.ensureVisible(find.text('JOIN'));
    await tester.tap(find.text('JOIN'));
    await tester.pump();
    expect(find.textContaining('Type the 4 letters'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('room')), 'abcd');
    await tester.ensureVisible(find.text('JOIN'));
    await tester.tap(find.text('JOIN'));
    await tester.pump();
    expect(codes, ['ABCD']);
    expect(find.text('There is no game with that code.'), findsOneWidget);
    await snap(tester, 'coop_lobby');
    await tester.ensureVisible(find.textContaining('Host saved game'));
    await tester.tap(find.textContaining('Host saved game'));
    await tester.ensureVisible(find.text('HOST NEW GAME'));
    await tester.tap(find.text('HOST NEW GAME'));
    await tester.pump();
    await tester.tap(find.text('New game'));
    expect(hosted, [null, classes.first]);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });
}

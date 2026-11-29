import 'package:flutter_test/flutter_test.dart';
import 'package:islandnight/profile.dart';
import 'package:islandnight/quests.dart';
import 'package:islandnight/sim/world.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('three quests a day, 1 to 5 diamonds, and they change', () {
    final seen = <String>{};
    for (var i = 0; i < 60; i++) {
      final l = questsOf(questDay(DateTime(2026, 12, 1 + i)));
      expect(l.length, 3);
      expect(l.every((q) => q.gems >= 1 && q.gems <= 5), isTrue);
      expect(l[0].gems < l[2].gems, isTrue);
      seen.addAll(l.map((q) => q.id));
    }
    expect(seen.length, 19); // every one of them comes up
  });
  test('quests are counted, paid once, kept, and start again the next day', () async {
    SharedPreferences.setMockInitialValues({});
    final p = await Profile.load(), q = p.quests.list.first;
    expect([p.newQuests(), p.newQuests()], [true, false]);
    expect(p.did(q.count, q.n - 1), isEmpty);
    expect((await Profile.load()).quests.n.first, q.n - 1);
    expect(p.did(q.count, 5).map((e) => e.id), contains(q.id));
    final got = p.gems;
    expect(got, greaterThanOrEqualTo(q.gems));
    p.did(q.count, 1);
    expect(p.quests.n.first, q.n);
    expect((await Profile.load()).gems, p.gems);
    expect(p.quests.turn(DateTime.now().add(const Duration(days: 1))), isTrue);
    expect([p.quests.n, p.quests.shown], [[0, 0, 0], false]);
  });
  test('playing counts towards quests', () {
    final w = World('QUES'), a = w.addPlayer();
    a
      ..x = 60
      ..y = 0
      ..bag[DropKind.wood] = 9;
    w.fires.first.fuel = 20;
    w.drops.add(Drop(900, DropKind.stone, 62, 0));
    w.tick(1 / 30);
    a.input.act = true;
    w.tick(1 / 30);
    final did = [for (final e in w.events.whereType<DidEv>()) e.what];
    expect(did, containsAll(['stone', 'feed']));
  });
}

// Three quests a day, the same for everyone: an easy one, a harder one and a hard one, for up to 5 diamonds each.
import 'dart:math' as math;
import 'package:flutter/widgets.dart';
import 'profile.dart';
import 'sim/shapes.dart';
import 'ui.dart';

class Quest {
  const Quest(this.id, this.emoji, this.text, this.count, this.n, this.gems);
  final String id, emoji, text, count; // count: what is counted
  final int n, gems;
}

const _easy = [
  Quest('wood', '🪵', 'Pick up 40 wood', 'wood', 40, 1),
  Quest('stone', '🪨', 'Pick up 30 rocks', 'stone', 30, 1),
  Quest('food', '🍓', 'Pick up 20 berries', 'food', 20, 1),
  Quest('feed', '🔥', 'Feed a campfire 10 times', 'feed', 10, 1),
  Quest('hunt', '🐇', 'Hunt 4 animals', 'prey', 4, 1),
  Quest('cook', '🍲', 'Cook 3 dishes', 'cook', 3, 1),
];
const _medium = [
  Quest('aliens', '👾', 'Defeat 15 aliens', 'alien', 15, 3),
  Quest('chests', '📦', 'Search 5 chests or cabinets', 'loot', 5, 2),
  Quest('nights2', '🌅', 'Survive 2 nights', 'night', 2, 3),
  Quest('scrap', '🔩', 'Pick up or find 25 scrap', 'scrap', 25, 2),
  Quest('fish', '🐟', 'Catch 3 fish from pools', 'fish', 3, 3),
  Quest('level', '🔥', 'Level up a campfire 3 times', 'level', 3, 2),
  Quest('build', '🚧', 'Build 10 walls or gates', 'wall', 10, 2),
];
const _hard = [
  Quest('nights5', '🌅', 'Survive 5 nights', 'night', 5, 5),
  Quest('aliens50', '👾', 'Defeat 50 aliens', 'alien', 50, 5),
  Quest('beasts', '🐺', 'Defeat 8 wolves or bears', 'beast', 8, 4),
  Quest('island', '🏝️', 'Light a campfire on another island', 'camp', 1, 5),
  Quest('trade', '🤝', 'Make 3 trades', 'trade', 3, 4),
  Quest('raiders', '🏹', 'Defeat 6 villagers', 'raider', 6, 4),
];

/// The day a set of quests belongs to, on this phone's calendar.
String questDay(DateTime t) => '${t.year}-${'${t.month}'.padLeft(2, '0')}-${'${t.day}'.padLeft(2, '0')}';

List<Quest> questsOf(String day) {
  final r = seeded('$day#quests');
  return [for (final l in [_easy, _medium, _hard]) l[math.min(l.length - 1, (r() * l.length).floor())]];
}

/// How far today's quests have come, for one account.
class Quests {
  String day = '';
  bool shown = false; // the window has popped up today
  List<int> n = [0, 0, 0];
  List<Quest> get list => questsOf(day);
  bool done(int i) => n[i] >= list[i].n;

  /// A new day: new quests.
  bool turn(DateTime now) {
    final d = questDay(now);
    if (d == day) return false;
    day = d;
    shown = false;
    n = [0, 0, 0];
    return true;
  }

  /// Counts something; gives the quests that are finished by it.
  List<Quest> count(String what, int k) {
    final out = <Quest>[];
    for (final (i, q) in list.indexed) {
      if (q.count != what || done(i)) continue;
      n[i] = math.min(q.n, n[i] + k);
      if (done(i)) out.add(q);
    }
    return out;
  }

  Map<String, dynamic> toJson() => {'day': day, 'shown': shown, 'n': n};
  void read(Map<String, dynamic>? m) {
    day = m?['day'] as String? ?? '';
    shown = m?['shown'] as bool? ?? false;
    n = ((m?['n'] as List?) ?? const [0, 0, 0]).cast<int>().toList();
    if (n.length != 3) n = [0, 0, 0];
  }
}

/// Today's quests, in the window that pops up once a day.
class QuestList extends StatelessWidget {
  const QuestList({super.key, required this.profile});
  final Profile profile;

  @override
  Widget build(BuildContext context) {
    final q = profile.quests;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      for (final (i, d) in q.list.indexed)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Row(children: [
            SizedBox(width: 38, child: Text(q.done(i) ? '✅' : d.emoji, style: bold.copyWith(fontSize: 24))),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(d.text, style: bold.copyWith(fontSize: 15, color: q.done(i) ? const Color(0xff9fe8b0) : null)),
                const SizedBox(height: 3),
                QuestBar(q.n[i], d.n),
              ]),
            ),
            SizedBox(width: 58, child: Text('💎 ${d.gems}', textAlign: TextAlign.right, style: bold.copyWith(fontSize: 17, color: const Color(0xff7fe9ff)))),
          ]),
        ),
    ]);
  }
}

class QuestBox extends StatelessWidget {
  const QuestBox({super.key, required this.profile});
  final Profile profile;

  @override
  Widget build(BuildContext context) {
    final q = profile.quests;
    return Container(
      width: 136,
      padding: const EdgeInsets.fromLTRB(9, 8, 9, 10),
      decoration: BoxDecoration(color: const Color(0xd910243a), borderRadius: BorderRadius.circular(12), border: Border.all(color: gold, width: 1.5)),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        FittedBox(fit: BoxFit.scaleDown, child: Text('📜 Daily quests', style: bold.copyWith(fontSize: 14, color: gold))),
        for (final (i, d) in q.list.indexed) ...[
          const SizedBox(height: 9),
          Row(children: [
            Expanded(child: Text(q.done(i) ? '✅' : d.emoji, style: bold.copyWith(fontSize: 17))),
            Text('💎 ${d.gems}', style: bold.copyWith(fontSize: 13, color: const Color(0xff7fe9ff))),
          ]),
          Text(d.text, style: bold.copyWith(fontSize: 12.5, height: 1.2, color: q.done(i) ? const Color(0xff9fe8b0) : null)),
          const SizedBox(height: 3),
          QuestBar(q.n[i], d.n),
        ],
      ]),
    );
  }
}

/// How far one has come.
class QuestBar extends StatelessWidget {
  const QuestBar(this.n, this.of, {super.key});
  final int n, of;

  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(
          child: Container(
            height: 7,
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(color: const Color(0x66000000), borderRadius: BorderRadius.circular(4)),
            child: FractionallySizedBox(widthFactor: n / of, child: Container(decoration: BoxDecoration(color: n >= of ? const Color(0xff5fd07f) : gold, borderRadius: BorderRadius.circular(4)))),
          ),
        ),
        Padding(padding: const EdgeInsets.only(left: 5), child: Text('$n/$of', style: bold.copyWith(fontSize: 11))),
      ]);
}

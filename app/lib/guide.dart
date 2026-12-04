// The guide for new players: each page comes up once, when it first matters, and the game waits while it is read.
import 'package:flutter/widgets.dart';
import 'game/island_game.dart';
import 'sim/shapes.dart';
import 'sim/world.dart';
import 'ui.dart';

enum Hint {
  welcome('🏝️', 'Welcome to Island Night', [
    ('🎯', 'Survive as many nights as you can. Aliens come when it gets dark.'),
    ('👆', 'Drag anywhere on the left side to walk. Push past the ring to run.'),
    ('🔥', 'The campfire is your home. Its light heals you, and aliens do not like it.'),
    ('⏳', 'You start in the morning. Gather wood and stone while it is light.'),
  ]),
  gather('🪓', 'Gathering', [
    ('🌲', 'Stand next to a tree, rock or berry bush and hold ACT.'),
    ('🪵', 'Walk over what falls on the ground to pick it up. The top of the screen shows what you carry.'),
    ('↗️', 'Drag ACT to choose which tree or rock to hit.'),
  ]),
  fire('🔥', 'Feed the fire', [
    ('🪵', 'Stand at the campfire and press ACT to burn your wood. The 🔥 at the top shows how much is left.'),
    ('⚠️', 'If it goes out at night, nothing keeps the aliens away.'),
    ('🪨', 'When it is full, ACT uses rocks to level it up (gold from level 10): a wider circle that holds more wood.'),
  ]),
  bench('🛠️', 'Build a Crafting Bench', [
    ('✅', 'You have enough for one: 10 wood and 5 rocks.'),
    ('🛠️', 'Inside the circle of the fire, tap 🛠️ and choose Crafting Bench.'),
    ('📍', 'Turn to a free spot and press PLACE.'),
  ]),
  craft('⚒️', 'Now you can craft', [
    ('🪓', 'A Stone Axe and a Stone Pickaxe make gathering faster. A Wooden Spear hits harder.'),
    ('🍲', 'A Cooking Pot turns berries and meat into food that heals you.'),
    ('🚧', 'Walls and gates keep aliens out while you build up your camp.'),
  ]),
  tired('💨', 'Stamina', [
    ('🟡', 'The bar next to you is stamina. Running, chopping and swinging use it up.'),
    ('😮‍💨', 'Stop for a moment to get it back. It comes back much faster by the fire.'),
  ]),
  hurt('❤️', 'You are hurt', [
    ('🔥', 'Stand by a burning campfire to heal slowly.'),
    ('🧃', 'Cook food in a Cooking Pot, then tap it in your item slots to heal right away.'),
    ('🏃', 'Run away if you have to. If you go down, the game is over, unless a friend helps you up.'),
  ]),
  dusk('🌇', 'It is getting dark', [
    ('🏃', 'Go back to the campfire now.'),
    ('🪵', 'Fill the fire with wood. It burns faster at night.'),
    ('👾', 'Aliens come from the sea in 30 seconds.'),
  ]),
  fight('⚔️', 'Fight', [
    ('⚔️', 'Hold ATTACK to keep hitting. It goes for the nearest enemy.'),
    ('↗️', 'Drag ATTACK to choose the direction yourself.'),
    ('🌅', 'Aliens burn when the sun comes up. Hold out until then.'),
  ]),
  day2('🌅', 'You survived the night', [
    ('💎', 'Each day you survive earns diamonds. Use them for new characters.'),
    ('👾', 'Every night is harder. On every fifth night villagers raid the camp.'),
    ('🧭', 'Explore: cabins and chests hold metal scrap, and other islands have traders. Craft a Boat to get there.'),
    ('🗺️', 'Tap 🗺️ for the map. It fills in as you explore.'),
  ]),
  cabin('🏚️', 'A cabin', [
    ('🚪', 'Press ACT at the door to open or close it.'),
    ('📦', 'Press ACT at chests and furniture inside to search them.'),
    ('👾', 'Aliens can smash the door, so it is not safe for long.'),
  ]),
  trader('🧳', 'A trader', [
    ('🤝', 'Press ACT next to a trader to see what they sell.'),
    ('🎒', 'You pay with what you carry: scrap, gold ore, pelts and so on.'),
  ]),
  boat('⛵', 'Your boat', [
    ('🌊', 'Walk to the shore, face the sea, tap the boat in your item slots and press PLACE.'),
    ('🧭', 'Press ACT to get in and drag to steer. ACT near land gets you out.'),
    ('🦈', 'Watch for shark fins, and do not be at sea at night: storms wear the boat out.'),
  ]),
  gun('🔫', 'Your first gun', [
    ('🎯', 'Press AIM and the gun fires after 2 seconds. Drag it to aim.'),
    ('🔁', 'Tap the weapon button to change weapon. Hold it to reload.'),
  ]);

  const Hint(this.emoji, this.title, this.lines);
  final String emoji, title;
  final List<(String, String)> lines;

  /// Whether this page is worth showing right now.
  bool due(World w, Player p, double played) {
    bool near(double x, double y, double d) => hypot(p.x - x, p.y - y) < d;
    final built = w.structs.any((s) => s.kind == StructKind.bench), day = w.phase == 0;
    return switch (this) {
      welcome => played > .8,
      gather => day && w.resNear(p.x, p.y).any((r) => r.hp > 0 && near(r.x, r.y, 85)),
      fire => p.bag[DropKind.wood]! >= 5,
      Hint.bench => !built && p.bag[DropKind.wood]! >= 10 && p.bag[DropKind.stone]! >= 5,
      craft => built,
      tired => p.sta < p.staMost * .4,
      hurt => p.hp < p.maxHp * .6,
      dusk => w.phase == 1,
      fight => w.mobs.any((m) => m.kind.night && m.hp > 0 && near(m.x, m.y, 420)),
      day2 => w.night > 1 && day,
      cabin => w.cabins.any((c) => near(c.x, c.y, c.w / 2 + c.h / 2 + 60)),
      trader => w.loot.any((l) => l.trader > 0 && near(l.tx, l.ty, 260)),
      boat => p.slots.any((k) => boatDefs.containsKey(k)),
      gun => p.gun != null,
    };
  }

  /// Comes up even when another page has only just been read.
  bool get urgent => this == dusk || this == fight || this == hurt;
}

class GuidePage extends StatelessWidget {
  const GuidePage({super.key, required this.hint, required this.onDone, required this.onSkip});
  final Hint hint;
  final VoidCallback onDone, onSkip;

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {}, // only the buttons close it
        child: Container(
          color: const Color(0xb3000000),
          child: SafeArea(
            child: Center(
              child: Container(
                margin: const EdgeInsets.all(16),
                constraints: BoxConstraints(maxWidth: 440, maxHeight: MediaQuery.sizeOf(context).height * .86),
                decoration: BoxDecoration(color: const Color(0xff10243a), borderRadius: BorderRadius.circular(18), border: Border.all(color: gold, width: 2)),
                child: ListView(shrinkWrap: true, padding: const EdgeInsets.all(18), children: [
                  Text(hint.emoji, textAlign: TextAlign.center, style: bold.copyWith(fontSize: 46)),
                  const SizedBox(height: 4),
                  Text(hint.title, textAlign: TextAlign.center, style: bold.copyWith(fontSize: 22, color: gold)),
                  const SizedBox(height: 12),
                  for (final (e, s) in hint.lines)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 11),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        SizedBox(width: 38, child: Text(e, style: bold.copyWith(fontSize: 21))),
                        Expanded(child: Text(s, style: bold.copyWith(fontSize: 15, height: 1.35, fontWeight: FontWeight.w600))),
                      ]),
                    ),
                  const SizedBox(height: 4),
                  Btn('Got it', onDone, size: 18, pad: const EdgeInsets.symmetric(vertical: 13)),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onSkip,
                    child: Padding(padding: const EdgeInsets.fromLTRB(8, 14, 8, 2), child: Text('Turn the guide off', textAlign: TextAlign.center, style: bold.copyWith(fontSize: 13, color: const Color(0xb3ffffff)))),
                  ),
                ]),
              ),
            ),
          ),
        ),
      );
}

/// Watches a game and brings the pages up.
class Guide {
  double _wait = 0;

  void step(IslandGame g, double dt) {
    final p = g.profile, me = g.me;
    if (p == null || p.hints == null || g.hint.value != null) return;
    _wait -= dt;
    if (me.down || g.world.over || g.panel.value != null || g.fishing.value != null || g.placing != null || g.boatSlot >= 0) return;
    for (final h in Hint.values) {
      if (p.hints!.contains(h.name) || _wait > 0 && !h.urgent || !h.due(g.world, me, g.t)) continue;
      p.seeHint(h.name);
      _wait = 5;
      g.releaseAll();
      g.hint.value = h;
      return;
    }
  }
}

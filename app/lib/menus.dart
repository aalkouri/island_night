// The menus of the crafting bench, the chest, the cooking pot, the smelter and the traders.
import 'dart:async';
import 'package:flutter/widgets.dart';
import 'game/island_game.dart';
import 'sim/world.dart';
import 'ui.dart';

class StationMenu extends StatelessWidget {
  const StationMenu({super.key, required this.g, required this.panel});
  final IslandGame g;
  final Panel panel;

  World get w => g.world;
  Player get me => g.me;
  void _close() => g.panel.value = null;

  /// What something costs and how much of it you have, red where it is not enough.
  Widget _cost(Map<DropKind, int> cost) => Wrap(spacing: 10, children: [
        for (final e in cost.entries) IconText('${e.key.emoji} ${w.pool(me, e.key)}/${e.value}', style: bold.copyWith(fontSize: 13, color: w.pool(me, e.key) < e.value ? const Color(0xffff8a80) : const Color(0xffb9f6ca))),
      ]);

  @override
  Widget build(BuildContext context) {
    final s = panel.station, l = panel.trader;
    final (title, rows) = l != null
        ? ('${traders[l.trader]?.emoji ?? ''} ${traders[l.trader]?.name ?? ''}', _trader(l))
        : panel.crafting
        ? ('🛠️ Crafting', _craft())
        : switch (s!.kind) {
            StructKind.chest => ('📦 Storage Chest', _chest(s)),
            StructKind.pot => ('🍲 Cooking Pot', _pot(s)),
            _ => ('⚒️ Smelter', _smelter(s)),
          };
    final bench = w.structs.where((q) => q.kind == StructKind.bench && w.near(me, q)).firstOrNull, apart = s ?? (l == null ? bench : null);
    String stock(List<DropKind> k) => '${k.map((k) => '${k.emoji} ${w.pool(me, k)}').join('   ')}   (chests incl.)';
    final have = l != null
        ? [for (final k in DropKind.values) if ((me.bag[k] ?? 0) > 0) '${k.emoji} ${me.bag[k]}'].join('   ')
        : panel.crafting
        ? stock([DropKind.wood, DropKind.stone, if (w.scrapFound) DropKind.scrap])
        : switch (s!.kind) {
            StructKind.pot => stock(const [DropKind.food, DropKind.meat, DropKind.fish1, DropKind.fish2, DropKind.fish3]),
            StructKind.smelter => '${stock(const [DropKind.stone])}   Room for ${smeltQueue - s.queue} more',
            _ => '',
          };
    return Sheet(title: title, onClose: _close, children: [
      ValueListenableBuilder(valueListenable: g.hud, builder: (_, h, _) => h.toast.isEmpty ? const SizedBox.shrink() : Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(h.toast, style: bold.copyWith(color: gold)))),
      if (have.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 8), child: IconText(have, style: bold.copyWith(fontSize: 14))),
      ...rows,
      if (apart != null) _Dismantle(() {
        g.order('dismantle', [apart.id], (r) => g.done(r, 'levelup'));
        _close();
      }),
    ]);
  }

  Widget _divider(String s) => Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 10),
        child: Row(children: [
          Text(s, style: bold.copyWith(fontSize: 16, color: gold)),
          const SizedBox(width: 10),
          Expanded(child: Container(height: 2, color: const Color(0x66ffd000))),
        ]),
      );

  List<Widget> _craft() {
    final fire = w.campAt(me.x, me.y), camp = fire != null, bench = fire != null && w.benchIn(fire);
    bool shown(Recipe r) => !me.gear.contains(r.gear) && (r.id == 'bench' ? !bench : (!camp || bench) && (r.scrap == 0 || w.scrapFound) && (fire == null || !w.atMost(fire, r))); // a tool you have made leaves the list
    Widget row(Recipe r) => MenuRow(
          icon: CustomPaint(size: const Size(40, 40), painter: _Picture(g, r)),
          name: r.name,
          about: r.about,
          extra: _cost(r.cost),
          button: Btn(r.build != null ? 'Place' : 'Craft', () {
            // for something you place, where it can go is checked when you put it down
            final why = !camp ? 'Stand inside the camp to craft.' : !bench && r.id != 'bench' ? 'Build a crafting bench in this camp first.' : !w.canPay(me, r.cost) ? 'Not enough materials (your bag plus the chests).' : null;
            why == null ? g.craft(r) : g.say((ok: false, msg: why));
          }, on: camp && (bench || r.id == 'bench') && w.canPay(me, r.cost)),
        );
    return [
      if (!camp)
        Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('Stand inside the camp to craft.', style: bold.copyWith(color: const Color(0xffff8a80))))
      else if (!bench)
        Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('Place a Crafting Bench first: it unlocks everything else.', style: bold.copyWith(color: gold))),
      for (final section in recipeSections) ...[
        if (recipes.any((r) => r.section == section && shown(r))) _divider(section),
        for (final r in recipes)
          if (r.section == section && shown(r)) row(r),
      ],
    ];
  }

  List<Widget> _trader(Loot l) => [
        Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('${traders[l.trader]?.about ?? ''} You pay with what is in your bag.', style: bold.copyWith(fontWeight: FontWeight.w500))),
        if (w.offers(me, l).every((o) => w.hasOffer(me, o)))
          Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Text(l.trader == 5 ? 'Your ability is already unlocked for this game.' : 'You have bought everything here.', style: bold.copyWith(fontWeight: FontWeight.w500))),
        for (final o in w.offers(me, l).where((o) => !w.hasOffer(me, o))) // what you can only have once leaves the list
          MenuRow(
            emoji: o.emoji,
            name: o.name,
            about: o.about,
            extra: Wrap(spacing: 10, children: [
              for (final e in o.cost.entries) IconText('${e.key.emoji} ${me.bag[e.key]}/${e.value}', style: bold.copyWith(fontSize: 13, color: me.bag[e.key]! < e.value ? const Color(0xffff8a80) : const Color(0xffb9f6ca))),
            ]),
            button: Btn('Trade', () {
              if (!w.canAfford(me, o)) return g.say((ok: false, msg: "You can't afford that yet."));
              g.order('trade', [l.id, o.id], (r) {
                g.done(r, 'cook');
                if (r.ok && o.id == 'ability') _close();
              });
            }, on: w.canAfford(me, o)),
          ),
      ];

  List<Widget> _chest(Struct s) => [
        for (final k in chestTakes)
          MenuRow(
            emoji: k.emoji,
            name: '${s.items[k] ?? 0} in the chest',
            about: 'You carry ${me.bag[k]}',
            button: Row(mainAxisSize: MainAxisSize.min, children: [
              Btn('+10', () => g.order('deposit', [s.id, k.index, 10]), on: me.bag[k]! > 0),
              const SizedBox(width: 6),
              Btn('All', () => g.order('deposit', [s.id, k.index, bagMax]), on: me.bag[k]! > 0),
            ]),
          ),
        Text('Crafting, cooking and smelting use what is in here by themselves.', style: bold.copyWith(fontSize: 12, color: const Color(0xb3ffffff))),
      ];

  List<Widget> _pot(Struct s) => [
        for (final e in foods.entries) MenuRow(emoji: e.key.emoji, name: e.key.title, about: '${e.key == DropKind.juice || e.key == DropKind.tea ? 'Drink' : 'Meal'} · ${e.key.about}', extra: _cost(e.value), button: Btn('Cook', () => g.order('cook', [s.id, e.key.index], g.say), on: w.canPay(me, e.value))),
        Text('Dishes pop out in front of the pot. Walk over one to take it, then tap it in your slots.', style: bold.copyWith(fontSize: 12, color: const Color(0xb3ffffff))),
      ];

  List<Widget> _smelter(Struct s) => [
        MenuRow(
          emoji: '🔩',
          name: '$smeltCost rocks → 1 metal scrap',
          about: s.queue == 0 ? 'Takes ${smeltSec.round()} seconds.' : 'Smelting: ${s.queue} to go (${(smeltSec - s.progress).ceil()} s for this one)',
          extra: _cost(const {DropKind.stone: smeltCost}),
          button: Row(mainAxisSize: MainAxisSize.min, children: [
            Btn('1', () => g.order('smelt', [s.id, 1], g.say), on: s.queue < smeltQueue && w.pool(me, DropKind.stone) >= smeltCost),
            const SizedBox(width: 6),
            Btn('Fill', () => g.order('smelt', [s.id, smeltQueue], g.say), on: s.queue < smeltQueue && w.pool(me, DropKind.stone) >= smeltCost),
          ]),
        ),
      ];
}

class _Picture extends CustomPainter {
  _Picture(this.g, this.r);
  final IslandGame g;
  final Recipe r;

  @override
  void paint(Canvas canvas, Size size) => g.recipePicture(canvas, r, size.width);

  @override
  bool shouldRepaint(_Picture old) => old.r != r;
}

/// Asks once more before it takes the station apart.
class _Dismantle extends StatefulWidget {
  const _Dismantle(this.onYes);
  final VoidCallback onYes;

  @override
  State<_Dismantle> createState() => _DismantleState();
}

class _DismantleState extends State<_Dismantle> {
  bool _sure = false;
  Timer? _back;

  void _ask() {
    setState(() => _sure = true);
    _back = Timer(const Duration(seconds: 3), () => setState(() => _sure = false));
  }

  @override
  void dispose() {
    _back?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Align(
          child: Btn(_sure ? 'Tap again: take it apart' : 'Dismantle', _sure ? widget.onYes : _ask, red: _sure, on: _sure, size: 13),
        ),
      );
}

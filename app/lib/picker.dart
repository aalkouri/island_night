// Choosing a class: they come in tiers, and the higher ones are bought with diamonds (the same prices as on the website).
import 'package:flutter/widgets.dart';
import 'profile.dart';
import 'sim/world.dart';
import 'ui.dart';

class DiamondBar extends StatelessWidget {
  const DiamondBar(this.n, {super.key, this.word = true});
  final int n;
  final bool word;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Image.asset('assets/ui/diamond.webp', height: 20),
        const SizedBox(width: 5),
        Text(word ? '$n Diamonds' : '$n', style: bold.copyWith(fontSize: 16, color: const Color(0xff7fe9ff))),
      ]);
}

class ClassPicker extends StatefulWidget {
  const ClassPicker({super.key, required this.profile, required this.onDone});
  final Profile profile;
  final VoidCallback onDone;

  @override
  State<ClassPicker> createState() => _ClassPickerState();
}

class _ClassPickerState extends State<ClassPicker> {
  static const _tiers = [(0, 'Unlocked'), (50, 'Tier 1 · 50 💎'), (120, 'Tier 2 · 120 💎'), (250, 'Tier 3 · 250 💎'), (400, 'Tier 4 · 400 💎')];
  ClassDef? _buying;
  Profile get p => widget.profile;

  void _pick(ClassDef c) {
    p.pick(c);
    widget.onDone();
  }

  Widget _card(ClassDef c) {
    final mine = p.owns(c), on = mine && c.id == p.last;
    return GestureDetector(
      onTap: () => mine ? _pick(c) : setState(() => _buying = c),
      child: Opacity(
        opacity: mine ? 1 : .8,
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: on ? const Color(0xff274a6d) : const Color(0xff14304a), borderRadius: BorderRadius.circular(12), border: Border.all(color: on ? gold : const Color(0x00000000), width: 2)),
          child: Column(children: [
            SizedBox(height: 68, child: Image.asset('assets/sprites/cls_${c.id}_front.webp', fit: BoxFit.contain, filterQuality: FilterQuality.medium)),
            const SizedBox(height: 4),
            FittedBox(
              child: Row(children: [
                Text('${c.emoji} ${c.name}', style: bold.copyWith(fontSize: 15)),
                if (mine) Text('  Lv ${p.level(c)}', style: bold.copyWith(fontSize: 12, color: const Color(0xffffd54f))),
              ]),
            ),
            const SizedBox(height: 2),
            Text(c.about, textAlign: TextAlign.center, style: bold.copyWith(fontSize: 12, fontWeight: FontWeight.w500)),
            const SizedBox(height: 4),
            Text('❤️${c.hp.round()}  ⚔️${c.dmg.round()}  👟${c.spd.round()}', style: bold.copyWith(fontSize: 11, fontWeight: FontWeight.w500, color: const Color(0xb3ffffff))),
            const SizedBox(height: 6),
            Text(on ? '✔ Selected' : mine ? 'Tap to select' : '🔒 ${c.price} 💎', style: bold.copyWith(fontSize: 13, color: mine ? const Color(0xff7fe9ff) : gold)),
            const SizedBox(height: 4),
            Text.rich(
              TextSpan(children: [
                TextSpan(text: '🔒 ${c.ability.emoji} ${c.ability.name}', style: const TextStyle(fontWeight: FontWeight.w800)),
                TextSpan(text: ' · ${c.ability.cd.round()}s\n${c.ability.about}'),
              ]),
              style: bold.copyWith(fontSize: 11, fontWeight: FontWeight.w500, color: const Color(0xffcfd8dc)),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _buy(ClassDef c) {
    final need = c.price - p.gems;
    return Sheet(title: '${c.emoji} ${c.name}', onClose: () => setState(() => _buying = null), children: [
      Text(c.about, style: bold.copyWith(fontWeight: FontWeight.w500)),
      const SizedBox(height: 12),
      Text('Price: ${c.price} 💎\nYou have: ${p.gems} 💎', style: bold),
      if (need > 0) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Need $need more 💎 (earn them by surviving nights)', style: bold.copyWith(color: const Color(0xffff8a80)))),
      const SizedBox(height: 14),
      Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
        if (need <= 0)
          Btn('Buy', () {
            if (p.buy(c)) _pick(c);
          }),
        Btn('Cancel', () => setState(() => _buying = null), red: true),
      ]),
    ]);
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: const Color(0xff06101c),
        child: ListenableBuilder(
          listenable: p,
          builder: (_, _) => Stack(fit: StackFit.expand, children: [
            SafeArea(
              child: Column(children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                  child: Row(children: [
                    Expanded(child: Text('Choose Classes', style: bold.copyWith(fontSize: 18))),
                    DiamondBar(p.gems, word: false),
                    const SizedBox(width: 14),
                    Btn('Done', widget.onDone),
                  ]),
                ),
                Expanded(
                  child: ListView(padding: const EdgeInsets.fromLTRB(12, 0, 12, 24), children: [
                    for (final (price, title) in _tiers) ...[
                      Padding(padding: const EdgeInsets.fromLTRB(2, 12, 2, 8), child: Text(title, style: bold.copyWith(color: gold))),
                      for (final (i, a) in classes.where((c) => c.price == price).indexed)
                        if (i.isEven)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: IntrinsicHeight(
                              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                                Expanded(child: _card(a)),
                                const SizedBox(width: 10),
                                Expanded(child: _card(classes.where((c) => c.price == price).elementAt(i + 1))),
                              ]),
                            ),
                          ),
                    ],
                  ]),
                ),
              ]),
            ),
            if (_buying case final c?) _buy(c),
          ]),
        ),
      );
}

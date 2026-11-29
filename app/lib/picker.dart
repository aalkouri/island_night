// The first screen: choose a class and play.
import 'package:flutter/widgets.dart';
import 'profile.dart';
import 'sim/world.dart';
import 'ui.dart';

class ClassPicker extends StatefulWidget {
  const ClassPicker({super.key, required this.profile, required this.onPlay, this.onContinue});
  final Profile profile;
  final ValueChanged<ClassDef> onPlay;
  final VoidCallback? onContinue;

  @override
  State<ClassPicker> createState() => _ClassPickerState();
}

class _ClassPickerState extends State<ClassPicker> {
  late ClassDef _c = widget.profile.owns(classById(widget.profile.last)) ? classById(widget.profile.last) : classes.first;

  bool _sure = false; // asking whether to give up the saved game

  void _play() {
    widget.profile.pick(_c);
    widget.onPlay(_c);
  }

  String _about(Map<String, dynamic> s) {
    final c = classById('${s['cls']}');
    return '${c.emoji} ${c.name}, day ${s['day']}';
  }

  Widget _card(ClassDef c) {
    final p = widget.profile, mine = p.owns(c), on = c == _c;
    return GestureDetector(
      onTap: () => setState(() => _c = c),
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(color: on ? const Color(0xff27507a) : const Color(0xff10243a), borderRadius: BorderRadius.circular(14), border: Border.all(color: on ? gold : const Color(0x40ffffff), width: on ? 3 : 1)),
        child: Column(children: [
          Expanded(child: Opacity(opacity: mine ? 1 : .45, child: Image.asset('assets/sprites/cls_${c.id}_front.webp', fit: BoxFit.contain, filterQuality: FilterQuality.medium))),
          const SizedBox(height: 4),
          FittedBox(child: Text('${c.emoji} ${c.name}', style: bold.copyWith(fontSize: 13))),
          Text(mine ? 'Level ${p.level(c)}' : '💎 ${c.price}', style: bold.copyWith(fontSize: 12, color: mine ? const Color(0xffb9f6ca) : gold)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        _page(),
        if (_sure && widget.profile.saved != null)
          Sheet(title: 'Start a new game?', onClose: () => setState(() => _sure = false), children: [
            Text('Your saved game (${_about(widget.profile.saved!)}) will be replaced. You keep your diamonds and levels.', style: bold),
            const SizedBox(height: 14),
            Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [Btn('New game', _play, red: true), Btn('Keep it', () => setState(() => _sure = false))]),
          ]),
      ]);

  Widget _page() => Container(
        decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xff1b2f4a), Color(0xff060d18)])),
        child: SafeArea(
          child: ListenableBuilder(
            listenable: widget.profile,
            builder: (_, _) {
              final p = widget.profile, mine = p.owns(_c), rich = p.gems >= _c.price;
              return Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                child: Column(children: [
                  Row(children: [
                    Expanded(child: FittedBox(alignment: Alignment.centerLeft, fit: BoxFit.scaleDown, child: Text('ISLAND NIGHT', style: bold.copyWith(fontSize: 28, letterSpacing: 2, color: const Color(0xffffc266))))),
                    const SizedBox(width: 12),
                    if (p.best > 0) Text('🏆 ${p.best} day${p.best == 1 ? '' : 's'}   ', style: bold.copyWith(fontSize: 16)),
                    Text('💎 ${p.gems}', style: bold.copyWith(fontSize: 20)),
                  ]),
                  const SizedBox(height: 10),
                  Expanded(
                    child: GridView.extent(maxCrossAxisExtent: 120, mainAxisSpacing: 8, crossAxisSpacing: 8, childAspectRatio: .8, padding: EdgeInsets.zero, children: [for (final c in classes) _card(c)]),
                  ),
                  const SizedBox(height: 10),
                  Text('${_c.emoji} ${_c.name}', style: bold.copyWith(fontSize: 18)),
                  Text(_c.about, textAlign: TextAlign.center, style: bold.copyWith(fontWeight: FontWeight.w500)),
                  const SizedBox(height: 4),
                  Text('${_c.ability.emoji} ${_c.ability.name}: ${_c.ability.about}', textAlign: TextAlign.center, style: bold.copyWith(fontSize: 12, fontWeight: FontWeight.w500, color: const Color(0xffbfe3ff))),
                  const SizedBox(height: 10),
                  if (p.saved case final s? when widget.onContinue != null) ...[
                    SizedBox(width: 300, child: Btn('Continue: ${_about(s)}', widget.onContinue!, size: 18, pad: const EdgeInsets.symmetric(vertical: 13))),
                    const SizedBox(height: 8),
                  ],
                  SizedBox(
                    width: 300,
                    child: mine
                        ? Btn(p.saved == null ? 'PLAY' : 'NEW GAME', () => p.saved == null || widget.onContinue == null ? _play() : setState(() => _sure = true), size: 22, pad: const EdgeInsets.symmetric(vertical: 14))
                        : Btn(rich ? 'Unlock for 💎 ${_c.price}' : 'Needs 💎 ${_c.price}', () => p.buy(_c), on: rich, size: 18, pad: const EdgeInsets.symmetric(vertical: 14)),
                  ),
                ]),
              );
            },
          ),
        ),
      );
}

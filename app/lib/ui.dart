// Shared looks: text, buttons and the window that menus open in.
import 'package:flutter/widgets.dart';
import 'sim/world.dart' show DropKind;

const bold = TextStyle(color: Color(0xffffffff), fontSize: 14, fontWeight: FontWeight.w800, decoration: TextDecoration.none, shadows: [Shadow(blurRadius: 3), Shadow(blurRadius: 3)]);
const gold = Color(0xffffd000);

/// A text in which gold ore is the rock icon, coloured gold (there is no such emoji).
class IconText extends StatelessWidget {
  const IconText(this.text, {super.key, required this.style});
  final String text;
  final TextStyle style;

  static const _gold = ColorFilter.matrix([.45, .95, .15, 0, 25, .33, .72, .11, 0, 8, .06, .13, .02, 0, 0, 0, 0, 0, 1, 0]);

  @override
  Widget build(BuildContext context) {
    final parts = text.split(DropKind.gold.emoji);
    if (parts.length == 1) return Text(text, style: style);
    return Text.rich(
      TextSpan(children: [
        for (final (i, s) in parts.indexed) ...[
          if (i > 0)
            WidgetSpan(
              alignment: PlaceholderAlignment.baseline,
              baseline: TextBaseline.alphabetic,
              child: ColorFiltered(colorFilter: _gold, child: Text(DropKind.stone.emoji, style: style.copyWith(shadows: const []))),
            ),
          TextSpan(text: s),
        ],
      ]),
      style: style,
    );
  }
}

class Btn extends StatelessWidget {
  const Btn(this.text, this.onTap, {super.key, this.on = true, this.red = false, this.size = 15, this.pad = const EdgeInsets.symmetric(horizontal: 14, vertical: 10)});
  final String text;
  final VoidCallback? onTap;
  final bool on, red; // not on: greyed out, but a tap still says why it does not work
  final double size;
  final EdgeInsets pad;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: pad,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: !on ? const [Color(0xff4b5a68), Color(0xff36424d)] : red ? const [Color(0xffe0574c), Color(0xff9c2a22)] : const [Color(0xff3fd196), Color(0xff17835a)]),
          ),
          child: Text(text, textAlign: TextAlign.center, style: bold.copyWith(fontSize: size)),
        ),
      );
}

/// A window over the game. Tapping outside it closes it; the game keeps running.
class Sheet extends StatelessWidget {
  const Sheet({super.key, required this.title, required this.onClose, required this.children});
  final String title;
  final VoidCallback onClose;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onClose,
        child: Container(
          color: const Color(0x59000000),
          child: SafeArea(
            child: Center(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {}, // not a tap outside
                child: Container(
                  margin: const EdgeInsets.all(12),
                  constraints: BoxConstraints(maxWidth: 440, maxHeight: MediaQuery.sizeOf(context).height * .72),
                  decoration: BoxDecoration(color: const Color(0xf210243a), borderRadius: BorderRadius.circular(16), border: Border.all(color: gold, width: 2)),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Row(children: [
                      const SizedBox(width: 16),
                      Expanded(child: Text(title, style: bold.copyWith(fontSize: 19))),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: onClose,
                        child: SizedBox(width: 52, height: 48, child: Center(child: Text('✕', style: bold.copyWith(fontSize: 20)))),
                      ),
                    ]),
                    Flexible(
                      child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(14, 0, 14, 14), children: children),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );
}

/// One line in a menu: an emoji, a name with some text under it, and a button.
class MenuRow extends StatelessWidget {
  const MenuRow({super.key, this.emoji = '', this.icon, required this.name, this.about = '', this.extra, required this.button});
  final String emoji, name, about;
  final Widget? extra, button, icon; // icon: a picture in place of the emoji

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: const Color(0x33000000), borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          SizedBox(width: 40, child: icon ?? IconText(emoji, style: bold.copyWith(fontSize: 26))),
          const SizedBox(width: 8),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, style: bold.copyWith(fontSize: 15)),
              if (about.isNotEmpty) Text(about, style: bold.copyWith(fontSize: 12, fontWeight: FontWeight.w500, color: const Color(0xccffffff))),
              if (extra != null) Padding(padding: const EdgeInsets.only(top: 3), child: extra),
            ]),
          ),
          const SizedBox(width: 8),
          ?button,
        ]),
      );
}

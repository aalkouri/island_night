// The screens before a game: signing in, and the title screen with your name, class and diamonds.
// ignore: deprecated_member_use
import 'package:flutter/material.dart' show DefaultMaterialLocalizations, InputBorder, InputDecoration, Material, MaterialType, TextField;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'account.dart';
import 'campfire.dart';
import 'picker.dart';
import 'profile.dart';
import 'sim/world.dart';
import 'ui.dart';

/// The picture behind the title screens, with a framed panel on it.
class TitlePage extends StatelessWidget {
  const TitlePage({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Localizations(
        locale: const Locale('en'),
        delegates: const [DefaultWidgetsLocalizations.delegate, DefaultMaterialLocalizations.delegate],
        child: Overlay.wrap(
          child: Material(
            type: MaterialType.transparency,
            child: CampfireBackground(
              child: Padding(
                padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
                child: SafeArea(
                  child: Column(children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.bottomCenter, // right above the fire
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(12),
                          child: Column(children: [
                            SizedBox(height: 116, child: OverflowBox(maxWidth: 372, maxHeight: 140, child: Image.asset('assets/ui/logo.webp', width: 372, semanticLabel: 'Island Night'))), // its glow reaches further
                            Container(
                              width: 350,
                              padding: const EdgeInsets.fromLTRB(28, 30, 28, 34),
                              decoration: const BoxDecoration(image: DecorationImage(image: ExactAssetImage('assets/ui/panel.webp', scale: 2), centerSlice: Rect.fromLTRB(22, 15, 302, 377), fit: BoxFit.fill)),
                              child: Column(children: children),
                            ),
                          ]),
                        ),
                      ),
                    ),
                    SizedBox(height: CampfireBackground.room(MediaQuery.sizeOf(context), MediaQuery.viewInsetsOf(context).bottom)),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Image.asset('assets/ui/atom.webp', width: 34, height: 34),
                        const SizedBox(width: 8),
                        Flexible(child: Text('Game by Atom Interactive', style: bold.copyWith(fontSize: 14, fontWeight: FontWeight.w600))),
                      ]),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );
}

class Field extends StatelessWidget {
  const Field({super.key, required this.text, required this.hint, this.max = 254, this.type, this.big = false, this.autofill, this.onDone, this.only});
  final TextEditingController text;
  final String hint;
  final int max;
  final TextInputType? type;
  final bool big;
  final Iterable<String>? autofill;
  final VoidCallback? onDone;
  final Pattern? only;

  @override
  Widget build(BuildContext context) => Container(
        height: 54,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        alignment: Alignment.center,
        decoration: const BoxDecoration(image: DecorationImage(image: ExactAssetImage('assets/ui/field.webp', scale: 3.5), centerSlice: Rect.fromLTRB(24, 12, 234, 36), fit: BoxFit.fill)),
        child: TextField(
          controller: text,
          textAlign: TextAlign.center,
          keyboardType: type,
          autofillHints: autofill,
          autocorrect: false,
          enableSuggestions: false,
          inputFormatters: [LengthLimitingTextInputFormatter(max), if (only != null) FilteringTextInputFormatter.allow(only!)],
          onSubmitted: (_) => onDone?.call(),
          cursorColor: gold,
          style: bold.copyWith(fontSize: big ? 22 : 17, fontWeight: FontWeight.w600, letterSpacing: big ? 6 : 0),
          decoration: InputDecoration(border: InputBorder.none, isCollapsed: true, hintText: hint, hintStyle: bold.copyWith(fontSize: big ? 22 : 17, fontWeight: FontWeight.w500, color: const Color(0x80ffffff))),
        ),
      );
}

/// A wide green button from the website's art.
class PlayBtn extends StatelessWidget {
  const PlayBtn(this.text, this.onTap, {super.key, this.width = 210, this.size = 16});
  final String text;
  final VoidCallback? onTap;
  final double width, size;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Opacity(
          opacity: onTap == null ? .6 : 1,
          child: Container(
            width: width,
            height: 56,
            padding: const EdgeInsets.only(bottom: 4),
            alignment: Alignment.center,
            decoration: const BoxDecoration(image: DecorationImage(image: AssetImage('assets/ui/play.webp'), fit: BoxFit.fill)),
            child: Text(text, style: bold.copyWith(fontSize: size)),
          ),
        ),
      );
}

Widget _link(String s, VoidCallback f) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: f,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        child: Text(s, style: bold.copyWith(fontSize: 13, fontWeight: FontWeight.w600, color: const Color(0xccffffff), decoration: TextDecoration.underline, decorationColor: const Color(0xccffffff))),
      ),
    );

const _gap = SizedBox(height: 10);
Widget _note(String s, [double size = 13]) => Text(s, textAlign: TextAlign.center, style: bold.copyWith(fontSize: size, fontWeight: FontWeight.w500, color: const Color(0xd9ffffff)));

class LoginPage extends StatefulWidget {
  const LoginPage({super.key, required this.profile});
  final Profile profile;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _email = TextEditingController(), _code = TextEditingController();
  late String _msg = widget.profile.message;
  String _sent = '';
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final e = _email.text.trim();
    if (_busy) return;
    if (e.isEmpty) return setState(() => _msg = 'Enter your email address.');
    setState(() {
      _busy = true;
      _msg = 'Sending...';
    });
    final r = await Account.post('/api/auth/email/start', {'email': e});
    if (!mounted) return;
    setState(() {
      _busy = false;
      _msg = r['ok'] == true ? '' : '${r['err'] ?? 'Could not send the code.'}';
      if (r['ok'] == true) _sent = e;
    });
  }

  Future<void> _verify() async {
    final c = _code.text.replaceAll(RegExp(r'\D'), '');
    if (_busy) return;
    if (c.length != 6) return setState(() => _msg = 'Enter the 6-digit code from the email.');
    setState(() {
      _busy = true;
      _msg = 'Checking...';
    });
    final r = await Account.post('/api/auth/email/verify', {'email': _sent, 'code': c});
    if (r['ok'] == true) await widget.profile.signIn('${r['email']}', '${r['token']}');
    if (!mounted) return;
    setState(() {
      _busy = false;
      _msg = r['ok'] == true ? '' : '${r['err'] ?? 'Could not sign in.'}';
    });
  }

  @override
  Widget build(BuildContext context) => TitlePage(children: [
        _note('Sign in to play. Your Diamonds and classes are saved to your account.'),
        const SizedBox(height: 14),
        if (_sent.isEmpty) ...[
          Field(key: const ValueKey('email'), text: _email, hint: 'Your email address', type: TextInputType.emailAddress, autofill: const [AutofillHints.email], onDone: _send),
          _gap,
          PlayBtn('EMAIL ME A CODE', _busy ? null : _send),
        ] else ...[
          _note('We emailed a 6-digit code to', 14),
          Text(_sent, textAlign: TextAlign.center, style: bold),
          _gap,
          Field(key: const ValueKey('code'), text: _code, hint: '123456', max: 6, type: TextInputType.number, big: true, autofill: const [AutofillHints.oneTimeCode], only: RegExp(r'\d'), onDone: _verify),
          _gap,
          PlayBtn('VERIFY & PLAY', _busy ? null : _verify),
          _link('Use a different email / resend', () => setState(() {
                _sent = _msg = '';
                _code.clear();
              })),
        ],
        if (_msg.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_msg, textAlign: TextAlign.center, style: bold.copyWith(fontSize: 13, color: const Color(0xffff8a80)))),
        const SizedBox(height: 6),
        _note('We only use your email to sign you in and save your progress.', 11),
        const SizedBox(height: 4),
        _link('Play without an account', widget.profile.playAsGuest),
      ]);
}

class LobbyPage extends StatefulWidget {
  const LobbyPage({super.key, required this.profile, required this.onPlay, this.onContinue, this.lastRun = ''});
  final Profile profile;
  final ValueChanged<ClassDef> onPlay;
  final VoidCallback? onContinue;
  final String lastRun;

  @override
  State<LobbyPage> createState() => _LobbyPageState();
}

class _LobbyPageState extends State<LobbyPage> {
  late final _name = TextEditingController(text: widget.profile.name);
  late String _shown = widget.profile.name;
  bool _picking = false, _sure = false, _deleting = false;
  String _err = '';
  Profile get p => widget.profile;
  ClassDef get _c => p.owns(classById(p.last)) ? classById(p.last) : classes.first;

  @override
  void initState() {
    super.initState();
    p.addListener(_changed);
  }

  @override
  void dispose() {
    p.removeListener(_changed);
    _name.dispose();
    super.dispose();
  }

  void _changed() {
    if (p.name != _shown) _name.text = p.name; // a name that came from the account
    _shown = p.name;
  }

  void _keepName() {
    _shown = _name.text.replaceAll(RegExp(r'[^\w \-]'), '').trim();
    p.rename(_shown);
  }

  void _play() {
    _keepName();
    p.pick(_c);
    widget.onPlay(_c);
  }

  String _about(Map<String, dynamic> s) {
    final c = classById('${s['cls']}');
    return '${c.emoji} ${c.name}, day ${s['day']}';
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: p,
        builder: (_, _) => Stack(fit: StackFit.expand, children: [
          _page(),
          if (_picking) ClassPicker(profile: p, onDone: () => setState(() => _picking = false)),
          if (_sure && p.saved != null)
            Sheet(title: 'Start a new game?', onClose: () => setState(() => _sure = false), children: [
              Text('Your saved game (${_about(p.saved!)}) will be replaced. You keep your diamonds and levels.', style: bold),
              const SizedBox(height: 14),
              Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [Btn('New game', _play, red: true), Btn('Keep it', () => setState(() => _sure = false))]),
            ]),
          if (_deleting)
            Sheet(title: 'Delete your account?', onClose: () => setState(() => _deleting = false), children: [
              Text('This deletes your account for good, on the website too: your diamonds, classes, levels and saved games. It cannot be undone.', style: bold),
              const SizedBox(height: 14),
              Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                Btn('Delete', () async {
                  setState(() => _deleting = false);
                  final why = await p.deleteAccount();
                  if (mounted) setState(() => _err = why);
                }, red: true),
                Btn('Keep it', () => setState(() => _deleting = false)),
              ]),
            ]),
        ]),
      );

  Widget _page() {
    final c = _c, s = p.saved, go = widget.onContinue;
    return TitlePage(children: [
      _note('Gather wood, keep the fire alive, survive the alien nights.'),
      const SizedBox(height: 12),
      Field(text: _name, hint: 'Your name', max: 12, only: RegExp(r'[\w \-]'), autofill: const [], onDone: _keepName),
      _gap,
      GestureDetector(
        onTap: () {
          FocusManager.instance.primaryFocus?.unfocus();
          _keepName();
          setState(() => _picking = true);
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
          decoration: const BoxDecoration(image: DecorationImage(image: ExactAssetImage('assets/ui/classbtn.webp', scale: 3), centerSlice: Rect.fromLTRB(14, 11, 172, 43), fit: BoxFit.fill)),
          child: Row(children: [
            Image.asset('assets/sprites/cls_${c.id}_front.webp', width: 40, height: 44, filterQuality: FilterQuality.medium),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${c.name} · Lv ${p.level(c)}', style: bold.copyWith(fontSize: 16)),
                Text('Change Classes ▸', style: bold.copyWith(fontSize: 12, fontWeight: FontWeight.w600, color: const Color(0xffffd54f))),
              ]),
            ),
          ]),
        ),
      ),
      _gap,
      DiamondBar(p.gems),
      if (p.best > 0) Text('🏆 Best: ${p.best} day${p.best == 1 ? '' : 's'}', style: bold.copyWith(color: const Color(0xff4fc3f7))),
      if (widget.lastRun.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(widget.lastRun, textAlign: TextAlign.center, style: bold.copyWith(color: const Color(0xffffe082)))),
      _gap,
      if (s != null && go != null) ...[
        Btn('Continue: ${_about(s)}', () {
          _keepName();
          go();
        }, size: 16),
        _gap,
      ],
      PlayBtn(s == null || go == null ? 'PLAY' : 'NEW GAME', () => s == null || go == null ? _play() : setState(() => _sure = true), width: 180, size: 20),
      if (_err.isNotEmpty) Text(_err, textAlign: TextAlign.center, style: bold.copyWith(fontSize: 13, color: const Color(0xffff8a80))),
      const SizedBox(height: 6),
      if (p.signedIn) ...[
        _note('Signed in as ${p.email}', 11),
        Wrap(alignment: WrapAlignment.center, children: [_link('Sign out', () => p.signOut()), _link('Delete account', () => setState(() => _deleting = true))]),
      ] else
        Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: [_note('Playing without an account ·', 11), _link('Sign in', () => p.signOut())]),
    ]);
  }
}

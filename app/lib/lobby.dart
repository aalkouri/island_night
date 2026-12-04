// The screens before a game: the front page, signing in for multiplayer, and your name, class and diamonds.
// ignore: deprecated_member_use
import 'package:flutter/material.dart' show DefaultMaterialLocalizations, InputBorder, InputDecoration, Material, MaterialType, TextField;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'account.dart';
import 'campfire.dart';
import 'picker.dart';
import 'profile.dart';
import 'quests.dart';
import 'sim/world.dart';
import 'ui.dart';

/// The picture behind the title screens, with a framed panel on it.
class TitlePage extends StatelessWidget {
  const TitlePage({super.key, required this.children, this.aside});
  final List<Widget> children;
  final Widget? aside; // on the right, next to the panel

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
                      // the logo at the top, the panel right above the fire, and whatever room there is between them
                      child: LayoutBuilder(
                        builder: (_, box) => SingleChildScrollView(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(minHeight: box.maxHeight, minWidth: box.maxWidth),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                                SizedBox(height: 116, child: OverflowBox(maxWidth: 372, maxHeight: 140, child: Image.asset('assets/ui/logo.webp', width: 372, semanticLabel: 'Island Night'))), // its glow reaches further
                                Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.center, children: [ // (the quests sit halfway down the panel, on its right)
                                  if (aside != null && box.maxWidth >= 660) const SizedBox(width: 142), // keeps the panel in the middle
                                  Flexible(
                                    child: Container(
                                      width: 350,
                                      padding: aside == null || box.maxWidth >= 520 ? const EdgeInsets.fromLTRB(28, 30, 28, 34) : const EdgeInsets.fromLTRB(17, 26, 17, 30),
                                      decoration: const BoxDecoration(image: DecorationImage(image: ExactAssetImage('assets/ui/panel.webp', scale: 2), centerSlice: Rect.fromLTRB(22, 15, 302, 377), fit: BoxFit.fill)),
                                      child: Column(children: children),
                                    ),
                                  ),
                                  if (aside != null) Padding(padding: const EdgeInsets.only(left: 6), child: aside),
                                ]),
                              ]),
                            ),
                          ),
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
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: FittedBox(fit: BoxFit.scaleDown, child: Text(text, style: bold.copyWith(fontSize: size)))),
          ),
        ),
      );
}

/// Google's button, the way Google wants it to look.
class GoogleBtn extends StatelessWidget {
  const GoogleBtn(this.onTap, {super.key});
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Opacity(
          opacity: onTap == null ? .6 : 1,
          child: Container(
            width: 250,
            height: 48,
            decoration: BoxDecoration(color: const Color(0xffffffff), borderRadius: BorderRadius.circular(24)),
            child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              CustomPaint(size: Size.square(20), painter: _GoogleG()),
              SizedBox(width: 12),
              Flexible(child: FittedBox(child: Text('Sign in with Google', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xff1f1f1f), decoration: TextDecoration.none)))),
            ]),
          ),
        ),
      );
}

class _GoogleG extends CustomPainter {
  const _GoogleG();

  @override
  void paint(Canvas c, Size s) {
    c.scale(s.width / 48);
    void part(int color, Path p) => c.drawPath(p..close(), Paint()..color = Color(color));
    part(0xffea4335, Path()..moveTo(24, 9.5)..relativeCubicTo(3.54, 0, 6.71, 1.22, 9.21, 3.6)..relativeLineTo(6.85, -6.85)..cubicTo(35.9, 2.38, 30.47, 0, 24, 0)..cubicTo(14.62, 0, 6.51, 5.38, 2.56, 13.22)..relativeLineTo(7.98, 6.19)..cubicTo(12.43, 13.72, 17.74, 9.5, 24, 9.5));
    part(0xff4285f4, Path()..moveTo(46.98, 24.55)..relativeCubicTo(0, -1.57, -.15, -3.09, -.38, -4.55)..lineTo(24, 20)..relativeLineTo(0, 9.02)..relativeLineTo(12.94, 0)..relativeCubicTo(-.58, 2.96, -2.26, 5.48, -4.78, 7.18)..relativeLineTo(7.73, 6)..relativeCubicTo(4.51, -4.18, 7.09, -10.36, 7.09, -17.65));
    part(0xfffbbc05, Path()..moveTo(10.53, 28.59)..relativeCubicTo(-.48, -1.45, -.76, -2.99, -.76, -4.59)..relativeCubicTo(0, -1.6, .27, -3.14, .76, -4.59)..relativeLineTo(-7.98, -6.19)..cubicTo(.92, 16.46, 0, 20.12, 0, 24)..relativeCubicTo(0, 3.88, .92, 7.54, 2.56, 10.78)..relativeLineTo(7.97, -6.19));
    part(0xff34a853, Path()..moveTo(24, 48)..relativeCubicTo(6.48, 0, 11.93, -2.13, 15.89, -5.81)..relativeLineTo(-7.73, -6)..relativeCubicTo(-2.15, 1.45, -4.92, 2.3, -8.16, 2.3)..relativeCubicTo(-6.26, 0, -11.57, -4.22, -13.47, -9.91)..relativeLineTo(-7.98, 6.19)..cubicTo(6.51, 42.62, 14.62, 48, 24, 48));
  }

  @override
  bool shouldRepaint(_GoogleG old) => false;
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

enum TitleAt { front, single, multi }

/// The front page and what its two buttons lead to.
class TitleScreens extends StatefulWidget {
  const TitleScreens({super.key, required this.profile, required this.onPlay, this.onContinue, this.onHost, this.onJoin, this.lastRun = '', this.at = TitleAt.front, this.onAt});
  final Profile profile;
  final ValueChanged<ClassDef> onPlay;
  final VoidCallback? onContinue;
  final ValueChanged<ClassDef?>? onHost;
  final Future<String> Function(ClassDef, String)? onJoin;
  final String lastRun;
  final TitleAt at; // where to begin
  final ValueChanged<TitleAt>? onAt;

  @override
  State<TitleScreens> createState() => _TitleScreensState();
}

class _TitleScreensState extends State<TitleScreens> {
  late TitleAt _at = widget.at;
  Profile get p => widget.profile;

  void _go(TitleAt to) {
    FocusManager.instance.primaryFocus?.unfocus();
    if (to == TitleAt.front) p.message = '';
    setState(() => _at = to);
    widget.onAt?.call(to);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: p,
        builder: (_, _) => switch (_at) {
          TitleAt.front => FrontPage(onSingle: () => _go(TitleAt.single), onMulti: () => _go(TitleAt.multi)),
          TitleAt.multi when !p.signedIn => LoginPage(profile: p, onBack: () => _go(TitleAt.front), onSingle: () => _go(TitleAt.single)),
          _ => LobbyPage( // your character: straight away for single player, and for multiplayer once signed in
              key: ValueKey('$_at ${p.email}'),
              profile: p,
              multi: _at == TitleAt.multi,
              lastRun: widget.lastRun,
              onPlay: widget.onPlay,
              onContinue: widget.onContinue,
              onHost: widget.onHost,
              onJoin: widget.onJoin,
              onBack: () => _go(TitleAt.front),
              onSignIn: () => _go(TitleAt.multi),
              onSingle: () => _go(TitleAt.single),
            ),
        },
      );
}

class FrontPage extends StatelessWidget {
  const FrontPage({super.key, required this.onSingle, required this.onMulti});
  final VoidCallback onSingle, onMulti;

  @override
  Widget build(BuildContext context) => TitlePage(children: [
        const SizedBox(height: 6),
        PlayBtn('SINGLE PLAYER', onSingle, width: 250, size: 19),
        const SizedBox(height: 16),
        PlayBtn('MULTIPLAYER', onMulti, width: 250, size: 19),
        const SizedBox(height: 6),
      ]);
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key, required this.profile, required this.onBack, required this.onSingle});
  final Profile profile;
  final VoidCallback onBack, onSingle;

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

  Future<void> _google() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _msg = 'Signing in...';
    });
    var msg = '';
    try {
      final t = await Account.google();
      if (t == null) {
        msg = 'Google sign-in was cancelled.';
      } else {
        final r = await Account.post('/api/auth/google', {'credential': t});
        if (r['ok'] == true) {
          await widget.profile.signIn('${r['email']}', '${r['token']}');
        } else {
          msg = '${r['err'] ?? 'Google sign-in failed.'}';
        }
      }
    } catch (_) {
      msg = 'Google sign-in did not work. Try again, or use your email.';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _msg = msg;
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
        Text('Sign in or create an account', textAlign: TextAlign.center, style: bold.copyWith(fontSize: 19)),
        const SizedBox(height: 6),
        _note('To play with others. If you are new, this makes your account.'),
        const SizedBox(height: 14),
        if (_sent.isEmpty) ...[
          if (defaultTargetPlatform == TargetPlatform.android) ...[
            GoogleBtn(_busy ? null : _google), // on the iPhone, Apple asks for its own sign-in beside this one
            const SizedBox(height: 8),
            _note('or use your email', 12),
            const SizedBox(height: 8),
          ],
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
        _link('Switch to single player', widget.onSingle),
        _link('‹ Back', widget.onBack),
      ]);
}

class LobbyPage extends StatefulWidget {
  const LobbyPage({super.key, required this.profile, required this.onPlay, this.onContinue, this.onHost, this.onJoin, this.onBack, this.onSignIn, this.onSingle, this.lastRun = '', this.multi = false});
  final Profile profile;
  final ValueChanged<ClassDef> onPlay;
  final VoidCallback? onContinue, onBack, onSignIn, onSingle;
  final ValueChanged<ClassDef?>? onHost; // a game friends can join: a new one, or the saved one (no class)
  final Future<String> Function(ClassDef, String)? onJoin; // gives what went wrong
  final String lastRun;
  final bool multi;

  @override
  State<LobbyPage> createState() => _LobbyPageState();
}

class _LobbyPageState extends State<LobbyPage> {
  late final _name = TextEditingController(text: widget.profile.name);
  final _code = TextEditingController();
  bool _busy = false;
  late String _shown = widget.profile.name;
  bool _picking = false, _sure = false, _deleting = false;
  bool _quests = false; // only when you tap the quest box on the left: no pop-up when the game starts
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
    _code.dispose();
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
    widget.multi && widget.onHost != null ? widget.onHost!(_c) : widget.onPlay(_c);
  }

  Future<void> _join() async {
    if (_busy) return;
    FocusManager.instance.primaryFocus?.unfocus();
    _keepName();
    p.pick(_c);
    final code = _code.text.trim().toUpperCase();
    if (code.length != 4) return setState(() => _err = "Type the 4 letters of your friend's room code.");
    setState(() {
      _busy = true;
      _err = '';
    });
    final why = await widget.onJoin!(_c, code);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _err = why;
    });
    if (why == 'Please sign in again.') p.signOut('Your session expired. Please sign in again.');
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
          if (_quests)
            Sheet(title: '📜 Daily quests', onClose: () => setState(() => _quests = false), children: [
              Text('New quests every day. Finish them in your games to earn diamonds.', style: bold.copyWith(fontWeight: FontWeight.w500)),
              QuestList(profile: p),
              const SizedBox(height: 16),
              Btn('Got it', () => setState(() => _quests = false), size: 17, pad: const EdgeInsets.symmetric(vertical: 12)),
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
    final c = _c, s = p.saved, go = widget.onContinue, why = _err.isEmpty && !p.signedIn ? p.message : _err; // the message: why you are signed out
    return TitlePage(aside: GestureDetector(onTap: () => setState(() => _quests = true), child: QuestBox(profile: p)), children: [
      Text(widget.multi ? 'Multiplayer' : 'Single player', textAlign: TextAlign.center, style: bold.copyWith(fontSize: 19)),
      const SizedBox(height: 4),
      _note(widget.multi ? 'Up to 4 friends in one game. Join with a code, or host a game yourself.' : 'Gather wood, keep the fire alive, survive the alien nights.'),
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
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: const BoxDecoration(image: DecorationImage(image: ExactAssetImage('assets/ui/classbtn.webp', scale: 3), centerSlice: Rect.fromLTRB(14, 11, 172, 43), fit: BoxFit.fill)),
          child: Row(children: [
            Image.asset('assets/sprites/cls_${c.id}_front.webp', width: 40, height: 44, filterQuality: FilterQuality.medium),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                FittedBox(fit: BoxFit.scaleDown, child: Text('${c.name} · Lv ${p.level(c)}', style: bold.copyWith(fontSize: 16))),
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
      if (widget.multi && widget.onJoin != null) ...[
        Field(key: const ValueKey('room'), text: _code, hint: 'CODE', max: 4, big: true, only: RegExp(r'[a-zA-Z]'), autofill: const [], onDone: _join),
        const SizedBox(height: 6),
        PlayBtn(_busy ? '...' : 'JOIN', _busy ? null : _join, width: 180, size: 19),
        const SizedBox(height: 6),
        if (_err.isNotEmpty) Text(_err, textAlign: TextAlign.center, style: bold.copyWith(fontSize: 13, color: const Color(0xffff8a80))),
        _note(_busy ? 'Joining...' : 'or host a game for your friends:', 13),
        const SizedBox(height: 6),
      ],
      if (s != null && go != null) ...[
        Btn('${widget.multi ? 'Host saved game' : 'Continue'}: ${_about(s)}', () {
          if (_busy) return;
          _keepName();
          widget.multi && widget.onHost != null ? widget.onHost!(null) : go();
        }, size: 16),
        _gap,
      ],
      PlayBtn(widget.multi ? 'HOST NEW GAME' : s == null || go == null ? 'PLAY' : 'NEW GAME', _busy ? null : () => s == null || go == null ? _play() : setState(() => _sure = true), width: widget.multi ? 220 : 180, size: widget.multi ? 18 : 20),
      if (why.isNotEmpty && !(widget.multi && widget.onJoin != null && why == _err)) Text(why, textAlign: TextAlign.center, style: bold.copyWith(fontSize: 13, color: const Color(0xffff8a80))),
      const SizedBox(height: 6),
      if (p.signedIn) _note('Signed in as ${p.email}', 11),
      if (widget.multi && widget.onSingle != null)
        _link('Switch to single player', () {
          _keepName();
          widget.onSingle!();
        }),
      Wrap(alignment: WrapAlignment.center, children: [
        if (widget.onBack != null)
          _link('‹ Back', () {
            _keepName();
            widget.onBack!();
          }),
        if (p.signedIn) ...[
          _link('Sign out', () => p.signOut()),
          _link('Delete account', () => setState(() => _deleting = true)),
        ] else if (p.message.isNotEmpty && widget.onSignIn != null)
          _link('Sign in', widget.onSignIn!),
      ]),
    ]);
  }
}

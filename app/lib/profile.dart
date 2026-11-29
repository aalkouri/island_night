// What you keep: your name, diamonds, the classes you own, how far each one has come, your longest run and one saved game.
// It is on this phone, one set for each account (and one for playing without an account). An account's set, bar the saved game, is also on the server.
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'account.dart';
import 'quests.dart';
import 'sim/world.dart';

class Profile extends ChangeNotifier {
  int gems = 0, best = 0, at = 0; // best: the most days survived; at: when this last changed
  Map<String, dynamic>? saved; // the game to go on with
  final Set<String> owned = {};
  final Map<String, int> xp = {};
  String last = classes.first.id, name = '', email = '', token = '';
  bool inf = false; // a test account with everything
  String message = ''; // for the sign-in screen
  double zoom = .85; // these two are this phone's, whoever is signed in
  bool muted = false;
  final Quests quests = Quests()..turn(DateTime.now());
  Set<String>? hints; // the pages of the guide already seen; none: no guide
  SharedPreferences? _store;
  Timer? _later;

  bool get signedIn => token.isNotEmpty;
  String get shownName => name.isEmpty ? 'Survivor' : name;
  String get _key => email.isEmpty ? '' : ':$email';

  static Future<Profile> load() async {
    final p = Profile();
    try {
      final s = p._store = await SharedPreferences.getInstance();
      p.token = s.getString('token') ?? '';
      p.email = p.token.isEmpty ? '' : s.getString('email') ?? '';
      p.zoom = s.getDouble('zoom') ?? .85;
      p.muted = s.getBool('muted') ?? false;
      p._read();
      final seen = s.getStringList('hints');
      p.hints = seen != null ? {...seen} : p.best > 0 ? null : {}; // only for new players
      if (seen != null && seen.contains('off')) p.hints = null;
    } catch (e) {
      debugPrint('Profile: $e');
    }
    return p;
  }

  void _read() {
    gems = best = at = 0;
    saved = null;
    owned.clear();
    xp.clear();
    last = classes.first.id;
    name = '';
    inf = false;
    final j = _store?.getString('profile$_key'), g = _store?.getString('game$_key');
    try {
      if (j != null) _take(jsonDecode(j) as Map<String, dynamic>);
      if (g != null) saved = jsonDecode(g) as Map<String, dynamic>;
      final d = _store?.getString('quests$_key');
      quests.read(d == null ? null : jsonDecode(d) as Map<String, dynamic>);
    } catch (e) {
      debugPrint('Profile: $e');
    }
    quests.turn(DateTime.now());
  }

  Map<String, dynamic> _json() => {'gems': gems, 'owned': [...owned], 'xp': {...xp}, 'last': last, 'best': best, 'name': name, 'at': at};

  void _take(Map<String, dynamic> m) {
    gems = m['gems'] as int;
    owned
      ..clear()
      ..addAll((m['owned'] as List).cast<String>());
    xp
      ..clear()
      ..addAll((m['xp'] as Map).cast<String, int>());
    last = classById(m['last'] as String).id;
    best = m['best'] as int? ?? 0;
    name = m['name'] as String? ?? '';
    at = m['at'] as int? ?? 1;
  }

  void _write() {
    _store?.setString('profile$_key', jsonEncode(_json()));
    notifyListeners();
  }

  void _save() {
    at = math.max(at + 1, DateTime.now().millisecondsSinceEpoch);
    _write();
    if (!signedIn) return;
    _later?.cancel();
    _later = Timer(const Duration(seconds: 3), sync);
  }

  void keepZoom(double z) {
    zoom = z;
    _store?.setDouble('zoom', z);
  }

  void keepMuted(bool m) {
    muted = m;
    _store?.setBool('muted', m);
  }

  void seeHint(String h) {
    hints?.add(h);
    _store?.setStringList('hints', [...?hints]);
  }

  /// Starts the guide again, or turns it off.
  void guide(bool on) {
    hints = on ? {} : null;
    _store?.setStringList('hints', on ? [] : ['off']);
  }

  /// Today's quests come up; whether they have not yet been shown today.
  bool newQuests() {
    quests.turn(DateTime.now());
    if (quests.shown) return false;
    quests.shown = true;
    _keepQuests();
    return true;
  }

  void _keepQuests() => _store?.setString('quests$_key', jsonEncode(quests.toJson()));

  /// Something was done that may count towards a quest. The finished ones are paid out.
  List<Quest> did(String what, int n) {
    quests.turn(DateTime.now());
    final before = [...quests.n], l = quests.count(what, n);
    if (quests.n.indexed.any((e) => e.$2 != before[e.$1])) _keepQuests();
    for (final q in l) {
      gems += q.gems;
    }
    if (l.isNotEmpty) _save();
    return l;
  }

  // ---- accounts ----
  /// The server has accepted the sign-in. Progress made without an account goes to a new account.
  Future<void> signIn(String mail, String tok) async {
    _later?.cancel();
    final r = await Account.post('/api/app/profile', {'token': tok});
    final before = _json(), game = saved, wasGuest = email.isEmpty, first = _store?.getString('profile:$mail') == null;
    email = mail;
    token = tok;
    message = '';
    _store
      ?..setString('token', tok)
      ..setString('email', mail);
    _read();
    if (first && wasGuest && r['ok'] == true && r['app'] == null && (before['at'] as int) > 0) {
      _take(before);
      if (game != null) saveGame(game);
      _store
        ?..remove('profile')
        ..remove('game');
    }
    _write();
    await sync(r);
  }

  /// Whichever is newer wins: what is on this phone or what is on the server.
  Future<void> sync([Map<String, dynamic>? answer]) async {
    if (!signedIn) return;
    final tok = token, r = answer ?? await Account.post('/api/app/profile', {'token': tok});
    if (tok != token) return;
    if (r['ok'] != true) {
      if (r['err'] == 'auth') signOut('Your session expired. Please sign in again.');
      return;
    }
    inf = r['inf'] == true;
    final m = r['app'] as Map<String, dynamic>?;
    if (m != null && (m['at'] as int) > at) {
      _take(m);
    } else if (at > (m?['at'] as int? ?? 0)) {
      await Account.post('/api/app/profile', {'token': tok, 'put': _json()});
      if (tok != token) return;
    }
    if (inf && gems < 99999) gems = 99999;
    _write();
  }

  void signOut([String why = '']) {
    _later?.cancel();
    if (why.isEmpty && signedIn) Account.post('/api/auth/logout', {'token': token});
    if (why.isEmpty) Account.googleOut();
    token = email = '';
    message = why;
    _store
      ?..remove('token')
      ..remove('email');
    _read();
    notifyListeners();
  }

  /// What went wrong, or nothing.
  Future<String> deleteAccount() async {
    final r = await Account.post('/api/account/delete', {'token': token});
    if (r['ok'] != true) return r['err'] == 'auth' ? 'Please sign in again.' : '${r['err']}';
    _store
      ?..remove('profile$_key')
      ..remove('game$_key');
    signOut('Your account was deleted.');
    return '';
  }

  // ---- progress ----
  bool owns(ClassDef c) => c.price == 0 || owned.contains(c.id);
  int level(ClassDef c) => levelOf(xp[c.id] ?? 0);

  bool buy(ClassDef c) {
    if (owns(c) || gems < c.price) return false;
    gems -= c.price;
    owned.add(c.id);
    _save();
    return true;
  }

  void pick(ClassDef c) {
    if (last == c.id) return;
    last = c.id;
    _save();
  }

  /// Letters, digits, spaces, - and _, up to 12 (as on the website).
  void rename(String s) {
    final t = s.replaceAll(RegExp(r'[^\w \-]'), '').trim(), n = t.length > 12 ? t.substring(0, 12) : t;
    if (n == name) return;
    name = n;
    _save();
  }

  void saveGame(Map<String, dynamic> g) {
    saved = g;
    _store?.setString('game$_key', jsonEncode(g));
  }

  void dropSave() {
    saved = null;
    _store?.remove('game$_key');
  }

  void add(String cls, int moreGems, int newXp, [int days = 0]) {
    if (moreGems == 0 && newXp == (xp[cls] ?? 0) && days <= best) return;
    gems += moreGems;
    best = days > best ? days : best;
    xp[cls] = newXp;
    _save();
  }
}

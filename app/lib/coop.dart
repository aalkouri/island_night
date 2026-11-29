// Connects the phones of a game: the host's and those of its guests, through the game server, which only passes messages on (see /coop in server.js).
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'account.dart';
import 'sim/world.dart';

const int coopMax = 4, _version = 1;
const double _every = 1 / 15;

/// A line to the server. Tests have their own.
abstract class Wire {
  void Function(String)? onText;
  void Function()? onDone;
  void send(String s);
  void close();
}

typedef Connect = Future<Wire> Function();

class SocketWire extends Wire {
  SocketWire(this._ws) {
    _ws.pingInterval = const Duration(seconds: 10);
    _ws.listen((m) {
      if (m is String) onText?.call(m);
    }, onDone: () => onDone?.call(), onError: (_) {});
  }
  final WebSocket _ws;

  static Future<Wire> open() => to(Account.server);
  static Future<Wire> to(String server) async => SocketWire(await WebSocket.connect('${server.replaceFirst('http', 'ws')}/coop').timeout(const Duration(seconds: 10)));

  @override
  void send(String s) {
    if (_ws.readyState == WebSocket.open) _ws.add(s);
  }

  @override
  void close() => _ws.close(1000);
}

Map<String, dynamic>? _json(String s) {
  try {
    return jsonDecode(s) as Map<String, dynamic>;
  } catch (_) {
    return null;
  }
}

double _num(Object? v) => v is num && v.isFinite ? v.toDouble() : 0;

/// One of the guests, as the host sees them.
class _Guest {
  _Guest(this.n, this.uid, this.inf);
  int n;
  final String uid;
  final bool inf;
  Player? p;
  Sent sent = Sent();
  bool fresh = true, act = false, hit = false;
  double heard = 0, actT = -1, hitT = -1, gone = -1; // gone: since when the connection has been lost
  final List<Object?> evs = [], replies = [];
}

/// The host's side. The rules run here.
class CoopHost {
  CoopHost(this.world, this.me, this.token, {Connect? connect, this.say, this.onChange, this.retry = const Duration(seconds: 2)}) : _connect = connect ?? SocketWire.open;
  final World world;
  final Player me;
  final String token;
  final Duration retry;
  final void Function(String)? say;
  final void Function()? onChange; // someone has come or gone
  final Connect _connect;
  final List<_Guest> _guests = [];
  String code = '', _secret = '';
  bool open = false, closed = false; // open: friends can reach it just now
  Wire? _wire;
  Timer? _again;
  DateTime? _lost;
  double _t = 0, _acc = 0;
  int _n = 0;

  Iterable<Player> get guests => _guests.map((g) => g.p).nonNulls;
  bool get shared => _guests.any((g) => g.p != null);

  /// Opens the room, or finds it again after the connection was lost.
  Future<void> start() async {
    if (closed) return;
    try {
      final w = await _connect();
      if (closed) return w.close();
      _wire = w;
      w
        ..onText = _hear
        ..onDone = () {
          if (_wire == w) _drop();
        };
      w.send('!${jsonEncode({'t': 'host', 'v': _version, 'token': token, if (code.isNotEmpty) 'code': code, if (code.isNotEmpty) 'secret': _secret})}');
    } catch (_) {
      _drop();
    }
  }

  void _drop() {
    _wire = null;
    open = false;
    if (closed) return;
    if (code.isEmpty) return _fail('Could not reach the game server. Check your connection.');
    final since = _lost ??= DateTime.now();
    if (DateTime.now().difference(since).inSeconds > 60) return _fail('The connection was lost. Multiplayer has ended.');
    _again?.cancel();
    _again = Timer(retry, start);
  }

  void _fail(String why) {
    say?.call(why);
    close();
  }

  /// Ends it for everyone else.
  void close() {
    if (closed) return;
    closed = true;
    open = false;
    _again?.cancel();
    _wire?.close();
    _wire = null;
    for (final g in [..._guests]) {
      _part(g);
    }
  }

  void _hear(String s) {
    if (closed) return;
    if (s.startsWith('!')) {
      final m = _json(s.substring(1));
      if (m != null) _control(m);
      return;
    }
    final i = s.indexOf('|');
    if (i < 1) return;
    final n = int.tryParse(s.substring(0, i)), g = _guests.where((g) => g.n == n).firstOrNull, m = _json(s.substring(i + 1));
    if (g == null || m == null) return;
    try {
      _take(g, m);
    } catch (e) {
      debugPrint('Guest: $e');
    }
  }

  void _control(Map<String, dynamic> m) {
    switch (m['t']) {
      case 'room':
        final first = code.isEmpty, back = (m['back'] as List? ?? const []).toSet();
        code = '${m['code']}';
        _secret = '${m['secret']}';
        open = true;
        _lost = null;
        for (final g in _guests) {
          // whatever was on its way when the connection went is lost
          g.sent = Sent();
          g.fresh = true;
          if (!back.contains(g.n) && g.gone < 0) g.gone = _t;
        }
        if (first) say?.call('👥 Room code: $code');
        onChange?.call();
      case 'joined':
        final uid = '${m['uid']}', n = m['n'] as int;
        final old = _guests.where((g) => g.uid == uid).firstOrNull;
        if (old != null) {
          old
            ..n = n
            ..gone = -1
            ..heard = _t
            ..sent = Sent()
            ..fresh = true;
        } else {
          _guests.add(_Guest(n, uid, m['inf'] == true));
        }
      case 'left':
        final g = _guests.where((g) => g.n == m['n']).firstOrNull;
        if (g == null) return;
        g.p == null ? _part(g) : g.gone = _t; // they may be right back
      case 'err':
        final why = '${m['m']}';
        _fail(why == 'auth' ? 'Please sign in again to play together.' : why);
    }
  }

  void _part(_Guest g) {
    _guests.remove(g);
    final p = g.p;
    g.p = null;
    if (p == null) return;
    world.leave(p);
    say?.call('👋 ${p.name} has left');
    onChange?.call();
  }

  void _take(_Guest g, Map<String, dynamic> m) {
    g.heard = _t;
    if (m['bye'] != null) return _part(g);
    if (m['hi'] case final List h) {
      final name = '${h[0]}'.replaceAll(RegExp(r'[^\w \-]'), '').trim(), xp = {for (final e in (h[2] as Map).entries) '${e.key}': math.max(0, e.value as int)};
      final was = g.p;
      if (was == null && guests.length >= coopMax - 1) return;
      final p = g.p ??= world.join(g.uid, classById('${h[1]}'), xp, name.isEmpty ? 'Survivor' : name.substring(0, math.min(12, name.length)), best: h[3] as int, inf: g.inf, host: me);
      g
        ..sent = Sent()
        ..fresh = true
        ..gone = -1;
      p
        ..goal = null
        ..fishing = null;
      _wire?.send('${g.n}|${jsonEncode({'go': {'code': world.code, 'map': world.map, 'id': p.id, 'cls': p.cls.id, 'xp': p.xp, 'since': p.since}})}');
      if (was == null) {
        say?.call('👋 ${p.name} has joined');
        onChange?.call();
      }
      return;
    }
    final p = g.p;
    if (p == null) return;
    if (m['i'] case final List i) {
      final inp = p.input, act = i[3] == 1, hit = i[4] == 1;
      inp
        ..dx = _num(i[0])
        ..dy = _num(i[1])
        ..run = _num(i[2])
        ..aiming = i[5] == 1
        ..aim = _num(i[6])
        ..actAiming = i[7] == 1
        ..actAim = _num(i[8]);
      if (act && !g.act) g.actT = _t + .08; // however quick the tap was
      if (hit && !g.hit) g.hitT = _t + .08;
      g
        ..act = act
        ..hit = hit;
      _press(g, p);
      if (i[11] == p.warps && !p.down && p.boat == null) p.goal = (_num(i[9]), _num(i[10]));
    }
    if (m['o'] case final List o) {
      final r = world.over || p.down ? (ok: false, msg: '') : world.order(p, '${o[1]}', o[2] as List);
      g.replies.add([o[0], r.ok ? 1 : 0, r.msg]);
    }
  }

  void _press(_Guest g, Player p) {
    p.input
      ..act = g.act || _t < g.actT
      ..hit = g.hit || _t < g.hitT;
  }

  /// What happened since the last time; to be called before the list is emptied.
  void tell(List<Ev> l) {
    for (final g in _guests) {
      final p = g.p;
      if (p == null || g.gone >= 0) continue;
      for (final e in l) {
        final a = world.tell(e, p);
        if (a != null) g.evs.add(a);
      }
    }
  }

  void step(double dt) {
    if (closed) return;
    _t += dt;
    for (final g in [..._guests]) {
      final p = g.p;
      if (p == null) continue;
      if (g.gone >= 0 && _t - g.gone > 15) {
        _part(g);
        continue;
      }
      if (g.gone >= 0 || _t - g.heard > 1) {
        g.act = g.hit = false;
        p.input
          ..dx = 0
          ..dy = 0
          ..run = 0
          ..aiming = false
          ..actAiming = false;
      }
      _press(g, p);
    }
    if ((_acc += dt) < _every) return;
    _acc %= _every;
    _n++;
    final w = _wire;
    if (w == null || !open) return;
    for (final g in _guests) {
      final p = g.p;
      if (p == null || g.gone >= 0) continue;
      final m = {'s': world.snap(p, g.sent, all: g.fresh || _n % 3 == 0 || world.over), if (g.fresh) 'z': 1, if (g.evs.isNotEmpty) 'e': g.evs, if (g.replies.isNotEmpty) 'r': g.replies};
      w.send('${g.n}|${jsonEncode(m)}');
      g
        ..fresh = false
        ..evs.clear()
        ..replies.clear();
    }
  }
}

/// A guest's side.
class CoopGuest {
  CoopGuest(String code, this.token, {required this.name, required this.cls, required this.xp, required this.best, Connect? connect, this.retry = const Duration(seconds: 2)})
      : code = code.toUpperCase(),
        _connect = connect ?? SocketWire.open;
  final String code, token, name;
  final ClassDef cls;
  final Map<String, int> xp;
  final int best;
  final Duration retry;
  final Connect _connect;
  World? _world;
  Player? _me;
  World get world => _world!;
  Player get me => _me!;
  Mirror? _mirror;
  String ended = ''; // why it is over
  double quiet = 0; // how long nothing has come from the host
  Wire? _wire;
  Timer? _again, _limit;
  DateTime? _lost;
  Completer<String>? _joining;
  final Map<int, void Function(Result)?> _then = {};
  int _order = 0;
  double _acc = 0;
  (bool, bool, bool, bool)? _was;

  /// Joins the game. Gives what went wrong, or nothing once it can start.
  Future<String> join() {
    final c = _joining = Completer<String>();
    _limit = Timer(const Duration(seconds: 20), () => _stop('No answer from the host. Try again.'));
    _open();
    return c.future;
  }

  Future<void> _open() async {
    if (ended.isNotEmpty) return;
    try {
      final w = await _connect();
      if (ended.isNotEmpty) return w.close();
      _wire = w;
      w
        ..onText = (s) {
          if (_wire == w) _hear(s);
        }
        ..onDone = () {
          if (_wire == w) _drop();
        };
      w.send('!${jsonEncode({'t': 'join', 'v': _version, 'token': token, 'code': code})}');
    } catch (_) {
      _drop();
    }
  }

  void _drop() {
    _wire = null;
    if (ended.isNotEmpty) return;
    if (_mirror == null) return _stop('Could not reach the game server. Check your connection.');
    final since = _lost ??= DateTime.now();
    if (DateTime.now().difference(since).inSeconds > 60) return _stop('The connection to the game was lost.');
    _again?.cancel();
    _again = Timer(retry, _open);
  }

  void _stop(String why) {
    if (ended.isNotEmpty) return;
    ended = why;
    _again?.cancel();
    _limit?.cancel();
    _wire?.close();
    _wire = null;
    final c = _joining;
    _joining = null;
    c?.complete(why);
  }

  /// A proper goodbye.
  void leave() {
    _wire?.send('{"bye":1}');
    _stop('You left.');
  }

  void _hear(String s) {
    try {
      if (s.startsWith('!')) {
        _control(_json(s.substring(1)) ?? const {});
      } else {
        _take(_json(s) ?? const {});
      }
    } catch (e, at) {
      debugPrint('Host: $e\n$at');
    }
  }

  void _control(Map<String, dynamic> m) {
    switch (m['t']) {
      case 'in':
        _wire?.send(jsonEncode({'hi': [name, cls.id, xp, best]}));
      case 'end':
        _stop('${m['m']}');
      case 'err':
        final why = '${m['m']}';
        if (_mirror != null && why.contains('away')) {
          _wire?.close(); // tried again a little later
          return _drop();
        }
        _stop(why == 'auth' ? 'Please sign in again.' : why);
    }
  }

  void _take(Map<String, dynamic> m) {
    if (m['go'] case final Map<String, dynamic> q) {
      final id = q['id'] as int;
      if (_mirror != null) {
        if (id != me.id || q['code'] != world.code) return _stop('The host has started another game.');
        _mirror!.reset();
        _then.clear();
        return;
      }
      _world = World('${q['code']}', map: q['map'] as int);
      _me = Player(id, classById('${q['cls']}'), q['xp'] as int)..since = q['since'] as int;
      _mirror = Mirror(world, me);
      return;
    }
    final mi = _mirror;
    if (mi == null) return;
    quiet = 0;
    _lost = null;
    if (m['s'] case final Map<String, dynamic> s) {
      if (m['z'] == 1) mi.reset();
      mi.apply(s);
    }
    if (world.events.length > 200) world.events.clear(); // (the app was put aside)
    for (final e in m['e'] as List? ?? const []) {
      try {
        mi.hear(e as List);
      } catch (x) {
        debugPrint('Event $e: $x');
      }
    }
    for (final r in (m['r'] as List? ?? const []).cast<List<dynamic>>()) {
      _then.remove(r[0])?.call((ok: r[1] == 1, msg: '${r[2]}'));
    }
    _limit?.cancel();
    final c = _joining;
    _joining = null;
    c?.complete('');
  }

  void order(String what, List<dynamic> args, [void Function(Result)? then]) {
    if (_wire == null) return then?.call((ok: false, msg: 'Waiting for the connection...'));
    _input();
    _then[++_order] = then;
    _wire?.send(jsonEncode({'o': [_order, what, args]}));
  }

  void _input() {
    final i = me.input;
    double r(double v) => (v * 100).round() / 100;
    _wire?.send(jsonEncode({
      'i': [r(i.dx), r(i.dy), r(i.run), i.act ? 1 : 0, i.hit ? 1 : 0, i.aiming ? 1 : 0, r(i.aim), i.actAiming ? 1 : 0, r(i.actAim), r(me.x), r(me.y), me.warps]
    }));
  }

  /// One step of the rules' clock.
  void tick(double dt) => _mirror?.tick(dt);

  /// Every frame.
  void step(double dt) {
    quiet += dt;
    final i = me.input, now = (i.act, i.hit, i.aiming, i.actAiming);
    if ((_acc += dt) < _every && now == _was) return;
    _acc = 0;
    _was = now;
    _input();
  }
}

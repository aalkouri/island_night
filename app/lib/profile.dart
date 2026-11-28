// What you keep between runs on this phone: diamonds, the classes you own and how far each one has come.
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'sim/world.dart';

class Profile extends ChangeNotifier {
  int gems = 0;
  final Set<String> owned = {};
  final Map<String, int> xp = {};
  String last = classes.first.id;
  SharedPreferences? _store;

  /// Test builds (flutter build apk --dart-define=TEST=true) open every class.
  static const allOpen = bool.fromEnvironment('TEST');

  static Future<Profile> load() async {
    final p = Profile();
    try {
      final s = p._store = await SharedPreferences.getInstance(), j = s.getString('profile');
      if (j != null) {
        final m = jsonDecode(j) as Map<String, dynamic>;
        p.gems = m['gems'] as int;
        p.owned.addAll((m['owned'] as List).cast<String>());
        p.xp.addAll((m['xp'] as Map).cast<String, int>());
        p.last = classById(m['last'] as String).id;
      }
    } catch (e) {
      debugPrint('Profile: $e');
    }
    return p;
  }

  void _save() {
    _store?.setString('profile', jsonEncode({'gems': gems, 'owned': [...owned], 'xp': xp, 'last': last}));
    notifyListeners();
  }

  bool owns(ClassDef c) => c.price == 0 || allOpen || owned.contains(c.id);
  int level(ClassDef c) => levelOf(xp[c.id] ?? 0);

  bool buy(ClassDef c) {
    if (owns(c) || gems < c.price) return false;
    gems -= c.price;
    owned.add(c.id);
    _save();
    return true;
  }

  void pick(ClassDef c) {
    last = c.id;
    _save();
  }

  void add(String cls, int moreGems, int newXp) {
    if (moreGems == 0 && newXp == (xp[cls] ?? 0)) return;
    gems += moreGems;
    xp[cls] = newXp;
    _save();
  }
}

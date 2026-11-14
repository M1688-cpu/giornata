// Integration tests run inside the real app's sandbox, so they share its
// SharedPreferences with the owner's own install. Take a snapshot before a
// test changes settings and restore it afterwards (intro plan §0.4, §6.3).

import 'package:shared_preferences/shared_preferences.dart';

class PrefsSnapshot {
  PrefsSnapshot._(this._prefs, this._values);

  final SharedPreferences _prefs;
  final Map<String, Object?> _values;

  static Future<PrefsSnapshot> take() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    return PrefsSnapshot._(prefs, {for (final k in prefs.getKeys()) k: prefs.get(k)});
  }

  Object? operator [](String key) => _values[key];

  /// Puts every key back to its value at [take]; keys added since are removed.
  Future<void> restore() async {
    for (final k in _prefs.getKeys().toList()) {
      if (!_values.containsKey(k)) await _prefs.remove(k);
    }
    for (final MapEntry(:key, :value) in _values.entries) {
      switch (value) {
        case final bool v:
          await _prefs.setBool(key, v);
        case final int v:
          await _prefs.setInt(key, v);
        case final double v:
          await _prefs.setDouble(key, v);
        case final String v:
          await _prefs.setString(key, v);
        case final List<Object?> v:
          await _prefs.setStringList(key, v.cast<String>());
      }
    }
  }
}

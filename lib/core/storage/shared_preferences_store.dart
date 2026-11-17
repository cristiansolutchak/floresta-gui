import 'package:shared_preferences/shared_preferences.dart';

import 'preferences_store.dart';

/// [PreferencesStore] on `SharedPreferences`, with the keys unchanged.
class SharedPreferencesStore implements PreferencesStore {
  SharedPreferencesStore(this._prefs);

  final SharedPreferences _prefs;

  @override
  bool? getBool(String key) => _prefs.getBool(key);
  @override
  int? getInt(String key) => _prefs.getInt(key);
  @override
  String? getString(String key) => _prefs.getString(key);
  @override
  bool containsKey(String key) => _prefs.containsKey(key);
  @override
  Set<String> getKeys() => _prefs.getKeys();

  @override
  Future<bool> setBool(String key, bool value) => _prefs.setBool(key, value);
  @override
  Future<bool> setInt(String key, int value) => _prefs.setInt(key, value);
  @override
  Future<bool> setString(String key, String value) =>
      _prefs.setString(key, value);
  @override
  Future<bool> remove(String key) => _prefs.remove(key);
}

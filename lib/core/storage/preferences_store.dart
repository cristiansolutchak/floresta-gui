/// Small key-value settings, as `SharedPreferences` offers them: synchronous
/// reads of what was loaded, asynchronous writes.
///
/// The desktop app stores them with `SharedPreferences`
/// (`shared_preferences_store.dart`); code that must also run without
/// Flutter depends only on this interface.
abstract interface class PreferencesStore {
  bool? getBool(String key);
  int? getInt(String key);
  String? getString(String key);
  bool containsKey(String key);
  Set<String> getKeys();

  Future<bool> setBool(String key, bool value);
  Future<bool> setInt(String key, int value);
  Future<bool> setString(String key, String value);
  Future<bool> remove(String key);
}

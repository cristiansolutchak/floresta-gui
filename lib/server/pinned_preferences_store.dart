import '../core/storage/preferences_store.dart';

/// Wraps the server's preferences so the settings that point at this
/// machine always hold the server's values, whatever the web app writes:
/// the data folder, the florestad executable, and "use a node that runs
/// elsewhere" (always off). A browser can never choose what the server runs
/// or where it writes.
class PinnedPreferencesStore implements PreferencesStore {
  PinnedPreferencesStore(this._inner, this._pinned);

  final PreferencesStore _inner;
  final Map<String, Object> _pinned;

  @override
  bool? getBool(String key) => switch (_pinned[key]) {
    final bool v => v,
    _ => _inner.getBool(key),
  };
  @override
  int? getInt(String key) => switch (_pinned[key]) {
    final int v => v,
    _ => _inner.getInt(key),
  };
  @override
  String? getString(String key) => switch (_pinned[key]) {
    final String v => v,
    _ => _inner.getString(key),
  };
  @override
  bool containsKey(String key) =>
      _pinned.containsKey(key) || _inner.containsKey(key);
  @override
  Set<String> getKeys() => {..._inner.getKeys(), ..._pinned.keys};

  @override
  Future<bool> setBool(String key, bool value) async =>
      _pinned.containsKey(key) || await _inner.setBool(key, value);
  @override
  Future<bool> setInt(String key, int value) async =>
      _pinned.containsKey(key) || await _inner.setInt(key, value);
  @override
  Future<bool> setString(String key, String value) async =>
      _pinned.containsKey(key) || await _inner.setString(key, value);
  @override
  Future<bool> remove(String key) async =>
      _pinned.containsKey(key) || await _inner.remove(key);
}

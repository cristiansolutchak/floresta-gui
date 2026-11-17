import '../remote/server_api.dart';
import '../remote/server_client.dart';
import 'preferences_store.dart';

/// The app's settings, kept by its server (the web build). Read once when
/// the app starts, like `SharedPreferences`; each change is sent to the
/// server, which keeps the same keys as the desktop app.
class RemotePreferencesStore implements PreferencesStore {
  RemotePreferencesStore._(this._server, this._values);

  static Future<RemotePreferencesStore> load(AppServerClient server) async =>
      RemotePreferencesStore._(server, {
        ...await server.getJson(ServerApi.prefs),
      });

  final AppServerClient _server;
  final Map<String, Object?> _values;

  @override
  bool? getBool(String key) =>
      _values[key] is bool ? _values[key]! as bool : null;
  @override
  int? getInt(String key) => _values[key] is int ? _values[key]! as int : null;
  @override
  String? getString(String key) =>
      _values[key] is String ? _values[key]! as String : null;
  @override
  bool containsKey(String key) => _values.containsKey(key);
  @override
  Set<String> getKeys() => _values.keys.toSet();

  @override
  Future<bool> setBool(String key, bool value) => _put(key, value);
  @override
  Future<bool> setInt(String key, int value) => _put(key, value);
  @override
  Future<bool> setString(String key, String value) => _put(key, value);
  @override
  Future<bool> remove(String key) => _put(key, null);

  Future<bool> _put(String key, Object? value) async {
    try {
      final r = await _server.postJson(ServerApi.prefs, {
        'key': key,
        'value': value,
      });
      if (r['ok'] != true) return false;
      value == null ? _values.remove(key) : _values[key] = value;
      return true;
    } on Object {
      return false;
    }
  }
}

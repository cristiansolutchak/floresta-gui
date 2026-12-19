import 'dart:convert';
import 'dart:io';

import '../core/storage/preferences_store.dart';

/// [PreferencesStore] in one JSON file, rewritten atomically on each change.
/// The server keeps the app's settings here, under the same keys as the
/// desktop app.
class JsonPreferencesStore implements PreferencesStore {
  JsonPreferencesStore._(this._file, this._values);

  static Future<JsonPreferencesStore> open(File file) async {
    final values = <String, Object?>{};
    if (await file.exists()) {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map<String, Object?>) values.addAll(decoded);
    }
    return JsonPreferencesStore._(file, values);
  }

  final File _file;
  final Map<String, Object?> _values;
  Future<void> _writing = Future.value();

  /// Every value, for the web build's first read.
  Map<String, Object?> snapshot() => Map.unmodifiable(_values);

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
  Future<bool> remove(String key) => _put(key, null, remove: true);

  Future<bool> _put(String key, Object? value, {bool remove = false}) {
    remove ? _values.remove(key) : _values[key] = value;
    // Writes are serialised, so the file always holds the latest values.
    final next = _writing.then((_) async {
      await _file.parent.create(recursive: true);
      final temp = File('${_file.path}.tmp');
      await temp.writeAsString(jsonEncode(_values), flush: true);
      await temp.rename(_file.path);
    });
    _writing = next.catchError((_) {});
    return next.then((_) => true, onError: (_) => false);
  }
}

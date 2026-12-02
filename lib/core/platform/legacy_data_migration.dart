import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

import 'host_platform.dart';

/// Where v0.0.1-beta, released as "Floresta Desktop", kept its files before
/// the app was renamed floresta-gui (new bundle id, data folders and
/// preferences).
class LegacyLocations {
  const LegacyLocations({
    required this.dataRoot,
    this.preferencesFile,
    this.preferencesSuite,
  });

  /// The old app data root (managed florestad installs, wallet cache).
  final String dataRoot;

  /// Linux and Windows: the old `shared_preferences.json`.
  final String? preferencesFile;

  /// macOS: the old `UserDefaults` domain (the old bundle id).
  final String? preferencesSuite;

  /// The old locations, or null when `FLORESTA_GUI_DATA_ROOT` isolates the
  /// app (tests), so a test run never reads the user's real data.
  static LegacyLocations? forPlatform(
    HostPlatform platform,
    Map<String, String> environment,
  ) {
    if ((environment['FLORESTA_GUI_DATA_ROOT'] ?? '').isNotEmpty) return null;
    final home = environment['HOME'] ?? environment['USERPROFILE'] ?? '.';
    switch (platform.os) {
      case HostOs.macos:
        const id = 'io.github.cristiansolutchak.florestaDesktop';
        return LegacyLocations(
          dataRoot: '$home/Library/Application Support/$id',
          preferencesSuite: id,
        );
      case HostOs.windows:
        // shared_preferences_windows keeps its file under
        // %APPDATA%\<CompanyName>\<ProductName> from Runner.rc.
        final roaming = environment['APPDATA'] ?? '$home\\AppData\\Roaming';
        return LegacyLocations(
          dataRoot:
              '${environment['LOCALAPPDATA'] ?? '$home\\AppData\\Local'}'
              '\\floresta-desktop',
          preferencesFile:
              '$roaming\\The Floresta Desktop contributors\\Floresta'
              '\\shared_preferences.json',
        );
      case HostOs.linux || HostOs.other:
        // shared_preferences_linux keeps its file under
        // $XDG_DATA_HOME/<GApplication id>.
        final data = environment['XDG_DATA_HOME'] ?? '$home/.local/share';
        return LegacyLocations(
          dataRoot: '$data/floresta-desktop',
          preferencesFile:
              '$data/io.github.cristiansolutchak.floresta_desktop'
              '/shared_preferences.json',
        );
    }
  }
}

/// What [LegacyDataMigration.run] did.
enum LegacyMigrationOutcome {
  /// Already done on an earlier start.
  alreadyDone,

  /// Nothing to bring over, or the new folder already existed; preferences
  /// that were missing (if any) were imported.
  ran,

  /// Something failed; it is tried again at the next start.
  failed,
}

/// Brings a beta install's data and preferences over to the renamed app,
/// once.
///
/// - The old data folder is copied (never moved or deleted) to the new one,
///   but only when the new one does not exist yet. Downloads in progress and
///   app update packages are left behind.
/// - Absolute paths that pointed into the old folder (the managed florestad
///   record and the chosen executable) are rewritten to the new folder.
/// - Old preferences are imported only where the new app has no value.
///
/// Chain data (`~/.floresta` or the user's folder) is not in either folder
/// and is not touched.
class LegacyDataMigration {
  LegacyDataMigration({
    required this.legacy,
    required this.newRoot,
    required this.preferences,
    required this.readLegacyPreferences,
    required this.os,
  });

  /// Set once the migration has completed. Outside the prefixes "Reset
  /// settings" removes, so a reset does not import the old values again.
  static const markerKey = 'migration.legacyImported';

  /// Preference prefixes the app owns; anything else in the old store
  /// (window state the OS saved, for example) is ignored.
  static const importedPrefixes = ['settings.', 'wallet.', 'ui.', 'updates.'];

  final LegacyLocations legacy;
  final Directory newRoot;
  final SharedPreferences preferences;
  final HostOs os;

  /// Raw old preferences, keys still carrying the `flutter.` prefix.
  final Future<Map<String, Object?>> Function() readLegacyPreferences;

  Future<LegacyMigrationOutcome> run() async {
    if (preferences.getBool(markerKey) ?? false) {
      return LegacyMigrationOutcome.alreadyDone;
    }
    try {
      final old = Directory(legacy.dataRoot);
      if (await old.exists() && !await newRoot.exists()) {
        await _copyData(old);
      }
      await _importPreferences();
      await preferences.setBool(markerKey, true);
      return LegacyMigrationOutcome.ran;
    } catch (_) {
      return LegacyMigrationOutcome.failed;
    }
  }

  String get _sep => os == HostOs.windows ? '\\' : '/';

  Future<void> _copyData(Directory old) async {
    final temp = Directory('${newRoot.path}.migrating');
    // Only this migration writes here; a leftover is an interrupted copy.
    if (await temp.exists()) await temp.delete(recursive: true);
    await newRoot.parent.create(recursive: true);
    if (os.isUnix) {
      // `cp -Rp` keeps the executable bit on installed florestad binaries.
      final r = await Process.run('/bin/cp', ['-Rp', old.path, temp.path]);
      if (r.exitCode != 0) {
        throw FileSystemException('copy failed: ${r.stderr}', old.path);
      }
    } else {
      await _copyTree(old, temp);
    }
    for (final leftover in [
      Directory('${temp.path}${_sep}updates'),
      Directory('${temp.path}${_sep}floresta$_sep.staging'),
    ]) {
      if (await leftover.exists()) await leftover.delete(recursive: true);
    }
    final pointer = File('${temp.path}${_sep}floresta${_sep}current.json');
    if (await pointer.exists()) {
      final json = jsonDecode(await pointer.readAsString());
      await pointer.writeAsString(jsonEncode(_rewrite(json)), flush: true);
    }
    await temp.rename(newRoot.path);
  }

  Future<void> _copyTree(Directory from, Directory to) async {
    await to.create(recursive: true);
    await for (final e in from.list(followLinks: false)) {
      final name = e.uri.pathSegments.lastWhere((s) => s.isNotEmpty);
      final target = '${to.path}$_sep$name';
      if (e is Directory) {
        await _copyTree(e, Directory(target));
      } else if (e is File) {
        await e.copy(target);
      }
    }
  }

  /// Rewrites string values that are paths inside the old root.
  Object? _rewrite(Object? value) => switch (value) {
    final String s => _rewritePath(s),
    final List<Object?> l => [for (final v in l) _rewrite(v)],
    final Map<String, Object?> m => {
      for (final e in m.entries) e.key: _rewrite(e.value),
    },
    _ => value,
  };

  String _rewritePath(String s) {
    final old = legacy.dataRoot;
    if (s == old) return newRoot.path;
    if (s.startsWith('$old$_sep')) {
      return '${newRoot.path}${s.substring(old.length)}';
    }
    return s;
  }

  Future<void> _importPreferences() async {
    final raw = await readLegacyPreferences();
    for (final MapEntry(:key, :value) in raw.entries) {
      if (!key.startsWith('flutter.')) continue;
      final name = key.substring('flutter.'.length);
      if (!importedPrefixes.any(name.startsWith)) continue;
      if (preferences.containsKey(name)) continue;
      switch (value) {
        case final bool v:
          await preferences.setBool(name, v);
        case final int v:
          await preferences.setInt(name, v);
        case final double v:
          await preferences.setDouble(name, v);
        case final String v:
          await preferences.setString(name, _rewritePath(v));
        case final List<Object?> v when v.every((e) => e is String):
          await preferences.setStringList(name, v.cast<String>());
      }
    }
  }

  /// Reads a Linux or Windows `shared_preferences.json`; empty if missing.
  static Future<Map<String, Object?>> readPreferencesFile(String? path) async {
    if (path == null) return const {};
    final file = File(path);
    if (!await file.exists()) return const {};
    final json = jsonDecode(await file.readAsString());
    return json is Map<String, Object?> ? json : const {};
  }
}

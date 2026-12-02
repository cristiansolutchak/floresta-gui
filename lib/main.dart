import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_foundation/shared_preferences_foundation.dart';

import 'app/app.dart';
import 'app/licenses.dart';
import 'core/platform/app_paths.dart';
import 'core/platform/host_platform.dart';
import 'core/platform/legacy_data_migration.dart';
import 'core/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerLicenses();
  final prefs = await SharedPreferences.getInstance();
  await _migrateLegacyData(prefs);
  runApp(
    ProviderScope(
      // Riverpod 3 retries failed providers by default. Failures here are
      // returned as values (Either), and a retry loop would re-spawn
      // `florestad --version` probes, so retries are disabled.
      retry: (retryCount, error) => null,
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      child: const FlorestaApp(),
    ),
  );
}

/// Brings over a v0.0.1-beta install's data, saved under the app's old name.
/// Best effort: a failure is retried at the next start and never blocks it.
Future<void> _migrateLegacyData(SharedPreferences prefs) async {
  final platform = HostPlatform.current();
  final environment = Platform.environment;
  final legacy = LegacyLocations.forPlatform(platform, environment);
  if (legacy == null) return;
  await LegacyDataMigration(
    legacy: legacy,
    newRoot: AppPaths.forPlatform(platform, environment).root,
    preferences: prefs,
    os: platform.os,
    readLegacyPreferences: () async {
      final suite = legacy.preferencesSuite;
      if (suite == null) {
        return LegacyDataMigration.readPreferencesFile(legacy.preferencesFile);
      }
      return SharedPreferencesAsync(
        options: SharedPreferencesAsyncFoundationOptions(suiteName: suite),
      ).getAll();
    },
  ).run();
}

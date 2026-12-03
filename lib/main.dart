import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_foundation/shared_preferences_foundation.dart';

import 'app/app.dart';
import 'app/licenses.dart';
import 'app/web_overrides.dart';
import 'core/platform/app_paths.dart';
import 'core/platform/host_platform.dart';
import 'core/platform/legacy_data_migration.dart';
import 'core/providers.dart';
import 'core/remote/server_client.dart';
import 'core/storage/preferences_store.dart';
import 'core/storage/shared_preferences_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerLicenses();
  final List<Override> overrides;
  if (kIsWeb) {
    // Served by the app's server: its origin is the API.
    final server = AppServerClient(Uri.parse(Uri.base.origin));
    try {
      overrides = await webOverrides(server);
    } on Object catch (e) {
      runApp(_ServerUnreachable(e));
      return;
    }
  } else {
    final store = SharedPreferencesStore(await SharedPreferences.getInstance());
    await _migrateLegacyData(store);
    overrides = [preferencesStoreProvider.overrideWithValue(store)];
  }
  runApp(
    ProviderScope(
      // Riverpod 3 retries failed providers by default. Failures here are
      // returned as values (Either), and a retry loop would re-spawn
      // `florestad --version` probes, so retries are disabled.
      retry: (retryCount, error) => null,
      overrides: overrides,
      child: const FlorestaApp(),
    ),
  );
}

/// Brings over a v0.0.1-beta install's data, saved under the app's old name.
/// Best effort: a failure is retried at the next start and never blocks it.
Future<void> _migrateLegacyData(PreferencesStore store) async {
  final platform = HostPlatform.current();
  final environment = Platform.environment;
  final legacy = LegacyLocations.forPlatform(platform, environment);
  if (legacy == null) return;
  await LegacyDataMigration(
    legacy: legacy,
    newRoot: AppPaths.forPlatform(platform, environment).root,
    preferences: store,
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

/// Shown when the web build cannot load its settings from the server.
class _ServerUnreachable extends StatelessWidget {
  const _ServerUnreachable(this.error);
  final Object error;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Floresta',
    home: Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            "Floresta's server did not answer ($error). Check that the app is "
            'running, then reload this page.',
            textAlign: TextAlign.center,
          ),
        ),
      ),
    ),
  );
}

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';
import 'app/licenses.dart';
import 'app/web_overrides.dart';
import 'core/providers.dart';
import 'core/remote/server_client.dart';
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
    final prefs = await SharedPreferences.getInstance();
    overrides = [
      preferencesStoreProvider.overrideWithValue(SharedPreferencesStore(prefs)),
    ];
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

import 'dart:async';
import 'dart:io';

import 'package:floresta_gui/core/providers.dart';
import 'package:floresta_gui/features/node/presentation/node_controller.dart';
import 'package:floresta_gui/features/settings/data/shared_prefs_settings_repository.dart';
import 'package:floresta_gui/server/floresta_server.dart';
import 'package:floresta_gui/server/json_preferences_store.dart';
import 'package:floresta_gui/server/pinned_preferences_store.dart';
import 'package:riverpod/riverpod.dart';

/// Runs the app's engine without a screen and serves the web build.
///
/// Environment:
/// - `FLORESTAD_PATH` (required): the florestad executable to run.
/// - `FLORESTA_DATA` (default `/data`): `node/` holds florestad's data,
///   `app/` the app's settings and wallet data.
/// - `FLORESTA_WEB_ROOT`: the `flutter build web` output to serve.
/// - `FLORESTA_SERVER_BIND` (default `127.0.0.1`), `FLORESTA_SERVER_PORT`
///   (default `8080`). Bind beyond loopback only behind a login proxy.
/// - `FLORESTA_HOST_LABEL`: what the machine is (`Umbrel`), for the app's
///   Diagnostics.
Future<void> main() async {
  final env = Platform.environment;
  final executable = env['FLORESTAD_PATH'];
  if (executable == null || !File(executable).isAbsolute) {
    stderr.writeln('floresta-server: set FLORESTAD_PATH to an absolute path');
    exit(64);
  }
  final data = env['FLORESTA_DATA'] ?? '/data';
  final prefs = await JsonPreferencesStore.open(
    File('$data/app/preferences.json'),
  );
  final pinned = <String, Object>{
    SharedPrefsSettingsRepository.executablePathKey: executable,
    SharedPrefsSettingsRepository.dataDirKey: '$data/node',
    SharedPrefsSettingsRepository.useExistingNodeKey: false,
  };
  final container = ProviderContainer(
    overrides: [
      preferencesStoreProvider.overrideWithValue(
        PinnedPreferencesStore(prefs, pinned),
      ),
      environmentProvider.overrideWithValue({
        'HOME': data,
        'PATH': env['PATH'] ?? '',
        'FLORESTA_GUI_DATA_ROOT': '$data/app',
      }),
    ],
  );
  final web = env['FLORESTA_WEB_ROOT'];
  final server = FlorestaServer(
    container: container,
    preferences: prefs,
    executablePath: executable,
    pinned: pinned,
    webRoot: web == null ? null : Directory(web),
    hostLabel: env['FLORESTA_HOST_LABEL'],
  );
  final port = await server.start(
    address: InternetAddress(env['FLORESTA_SERVER_BIND'] ?? '127.0.0.1'),
    port: int.tryParse(env['FLORESTA_SERVER_PORT'] ?? '') ?? 8080,
  );
  stdout.writeln('floresta-server: listening on port $port');
  final keeper = NodeKeeper(container);
  await keeper.start();

  var stopping = false;
  Future<void> shutdown(ProcessSignal s) async {
    if (stopping) return;
    stopping = true;
    stdout.writeln('floresta-server: $s, stopping the node');
    await keeper.close();
    await container.read(nodeProcessManagerProvider).stop();
    await server.close();
    container.dispose();
    exit(0);
  }

  ProcessSignal.sigterm.watch().listen(shutdown);
  ProcessSignal.sigint.watch().listen(shutdown);
}

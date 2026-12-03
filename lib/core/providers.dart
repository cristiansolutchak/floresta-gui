import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:riverpod/riverpod.dart';
import 'electrum/electrum_channel.dart';
import 'electrum/socket_line_channel.dart';
import 'platform/host_platform.dart';
import 'storage/preferences_store.dart';

/// Overridden in `main` once preferences have loaded, so everything below
/// can read settings synchronously.
final preferencesStoreProvider = Provider<PreferencesStore>(
  (ref) => throw UnimplementedError('Override preferencesStoreProvider'),
);

final hostPlatformProvider = Provider<HostPlatform>(
  (ref) => HostPlatform.current(),
);

final environmentProvider = Provider<Map<String, String>>(
  (ref) => Platform.environment,
);

/// How Electrum connections are opened: TCP to florestad on the desktop.
final electrumConnectorProvider = Provider<ElectrumConnector>(
  (ref) => connectSocket,
);

final httpClientProvider = Provider<http.Client>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return client;
});

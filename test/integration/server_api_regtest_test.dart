/// Opt-in check of the app's server and the web build's remote
/// infrastructure against a REAL florestad on regtest, all in this process:
///
///   FLORESTAD_PATH=/path/to/florestad \
///     flutter test test/integration/server_api_regtest_test.dart
///
/// The server runs the app's native code; the client side uses the same
/// remote classes the web build uses (preferences, process manager,
/// installation, preflight, JSON-RPC through the proxy, Electrum over a
/// WebSocket, wallet store). Temp folders only; nothing reaches mainnet.
@Tags(['integration'])
@TestOn('mac-os || linux')
library;

import 'dart:io';

import 'package:floresta_desktop/core/electrum/web_socket_line_channel.dart';
import 'package:floresta_desktop/core/providers.dart';
import 'package:floresta_desktop/core/remote/server_api.dart';
import 'package:floresta_desktop/core/remote/server_client.dart';
import 'package:floresta_desktop/core/rpc/json_rpc_client.dart';
import 'package:floresta_desktop/core/storage/remote_preferences_store.dart';
import 'package:floresta_desktop/features/installation/data/remote_installation_repository.dart';
import 'package:floresta_desktop/features/node/data/electrum_probe.dart';
import 'package:floresta_desktop/features/node/data/node_rpc_repository_impl.dart';
import 'package:floresta_desktop/features/node/data/remote_node_services.dart';
import 'package:floresta_desktop/features/node/data/remote_process_manager.dart';
import 'package:floresta_desktop/features/node/domain/node_process_state.dart';
import 'package:floresta_desktop/features/node/domain/node_readiness.dart';
import 'package:floresta_desktop/features/settings/data/shared_prefs_settings_repository.dart';
import 'package:floresta_desktop/features/settings/domain/bitcoin_network.dart';
import 'package:floresta_desktop/features/settings/domain/node_settings.dart';
import 'package:floresta_desktop/features/wallet/data/remote_wallet_store.dart';
import 'package:floresta_desktop/features/wallet/domain/wallet_sync_ports.dart';
import 'package:floresta_desktop/server/floresta_server.dart';
import 'package:floresta_desktop/server/json_preferences_store.dart';
import 'package:floresta_desktop/server/pinned_preferences_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:riverpod/riverpod.dart';

final _florestad = Platform.environment['FLORESTAD_PATH'];

Future<int> _freePort() async {
  final s = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final p = s.port;
  await s.close();
  return p;
}

Future<T> _until<T>(
  Future<T?> Function() probe, {
  Duration timeout = const Duration(seconds: 60),
}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    final v = await probe();
    if (v != null) return v;
    await Future<void>.delayed(const Duration(milliseconds: 300));
  }
  throw StateError('timed out');
}

void main() {
  test(
    'the web build runs the node through the server',
    () async {
      final root = await Directory.systemTemp.createTemp('floresta_server_it_');
      addTearDown(() async {
        if (root.path.contains('floresta_server_it_')) {
          await root.delete(recursive: true);
        }
      });
      final exe = _florestad!;
      final store = await JsonPreferencesStore.open(
        File('${root.path}/app/preferences.json'),
      );
      final pinned = <String, Object>{
        SharedPrefsSettingsRepository.executablePathKey: exe,
        SharedPrefsSettingsRepository.dataDirKey: '${root.path}/node',
        SharedPrefsSettingsRepository.useExistingNodeKey: false,
      };
      final container = ProviderContainer(
        overrides: [
          preferencesStoreProvider.overrideWithValue(
            PinnedPreferencesStore(store, pinned),
          ),
          environmentProvider.overrideWithValue({
            'HOME': root.path,
            'FLORESTA_DESKTOP_DATA_ROOT': '${root.path}/app',
          }),
        ],
      );
      addTearDown(container.dispose);
      final server = FlorestaServer(
        container: container,
        preferences: store,
        executablePath: exe,
        pinned: pinned,
      );
      final port = await server.start(address: InternetAddress.loopbackIPv4);
      addTearDown(server.close);
      final client = AppServerClient(Uri.parse('http://127.0.0.1:$port'));
      addTearDown(client.close);

      // Settings written by the web app land on the server; the pinned ones
      // cannot be changed from the browser.
      final prefs = await RemotePreferencesStore.load(client);
      final settings = SharedPrefsSettingsRepository(prefs);
      final rpcPort = await _freePort();
      expect(
        (await settings.save(
          NodeSettings(
            onboardingComplete: true,
            network: BitcoinNetwork.regtest,
            rpcPort: rpcPort,
            logToFile: false,
            dataDir: '${root.path}/node',
            executablePath: exe,
          ),
        )).isRight(),
        isTrue,
      );
      await prefs.setString(
        SharedPrefsSettingsRepository.executablePathKey,
        '/bin/sh',
      );
      final reloaded = SharedPrefsSettingsRepository(
        await RemotePreferencesStore.load(client),
      ).load();
      expect(reloaded.executablePath, exe);
      expect(reloaded.network, BitcoinNetwork.regtest);

      final install = (await RemoteInstallationRepository(
        client,
      ).detect()).getOrElse((f) => fail(f.message));
      expect(install.executablePath, exe);

      final facts = await RemotePreflightProbe(client).gather(reloaded);
      expect(facts.rpcPort, rpcPort);
      expect(facts.dataDir, startsWith(root.path));

      // Start, and follow the process over the event stream.
      final manager = RemoteNodeProcessManager(client);
      addTearDown(manager.dispose);
      final started = await manager.start(
        executablePath: 'ignored',
        settings: reloaded,
      );
      expect(started.isRight(), isTrue, reason: '$started');
      await _until(() async => manager.state is ProcessRunning ? true : null);

      // JSON-RPC through the server's proxy.
      final rpc = NodeRpcRepositoryImpl(
        JsonRpcClient(
          endpoint: client.uri(ServerApi.rpc),
          httpClient: http.Client(),
        ),
      );
      final info = await _until(
        () async => (await rpc.getBlockchainInfo()).toNullable(),
      );
      expect(info.network, BitcoinNetwork.regtest);
      expect(manager.logs, isNotEmpty);

      // Electrum over the WebSocket bridge.
      final electrum = await _until(() async {
        final c = await ElectrumProbe(
          connector: webSocketElectrumConnector(client),
        ).check(BitcoinNetwork.regtest);
        return c == ElectrumCheck.ok ? c : null;
      });
      expect(electrum, ElectrumCheck.ok);

      // Wallet data round trip in the server's files.
      final wallet = RemoteWalletStore(client, BitcoinNetwork.regtest);
      const data = WalletSyncData(statuses: {'sh': 'st'});
      expect((await wallet.save('acct-1', data)).isRight(), isTrue);
      expect((await wallet.load('acct-1')).toNullable(), data);

      // The server refuses to probe private addresses or resolve other names.
      final private = await remotePeerProbe(client)(
        '127.0.0.1',
        rpcPort,
        BitcoinNetwork.regtest,
      );
      expect(private.answered, isFalse);
      expect(await remoteHostResolver(client)('example.com'), isEmpty);
      final wrongPort = await http.get(
        client.uri(ServerApi.electrum, {'port': '$rpcPort'}),
      );
      expect(wrongPort.statusCode, 400);

      expect((await manager.stop()).isRight(), isTrue);
      await _until(() async => manager.state is ProcessStopped ? true : null);
    },
    skip: _florestad == null ? 'set FLORESTAD_PATH to run it' : false,
    timeout: const Timeout(Duration(minutes: 4)),
  );
}

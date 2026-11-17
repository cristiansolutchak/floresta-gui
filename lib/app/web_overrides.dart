import 'package:flutter_riverpod/misc.dart' show Override;

import '../core/electrum/web_socket_line_channel.dart';
import '../core/platform/capabilities.dart';
import '../core/providers.dart';
import '../core/remote/server_api.dart';
import '../core/remote/server_client.dart';
import '../core/rpc/json_rpc_client.dart';
import '../core/storage/remote_preferences_store.dart';
import '../features/installation/data/remote_installation_repository.dart';
import '../features/installation/presentation/installation_providers.dart';
import '../features/node/data/remote_node_services.dart';
import '../features/node/data/remote_process_manager.dart';
import '../features/node/data/utreexo_peer_finder.dart';
import '../features/node/presentation/node_controller.dart';
import '../features/node/presentation/utreexo_peer_controller.dart';
import '../features/wallet/data/remote_wallet_store.dart';
import '../features/wallet/presentation/wallet_sync_controller.dart';

/// The web build: the same app, with the infrastructure provided by the
/// app's server at [server] (the page's own origin). Only these providers
/// differ from the desktop app; every screen and controller is shared.
Future<List<Override>> webOverrides(AppServerClient server) async {
  final preferences = await RemotePreferencesStore.load(server);
  return [
    platformCapabilitiesProvider.overrideWithValue(
      const PlatformCapabilities(localNode: false),
    ),
    preferencesStoreProvider.overrideWithValue(preferences),
    environmentProvider.overrideWithValue(const {}),
    electrumConnectorProvider.overrideWithValue(
      webSocketElectrumConnector(server),
    ),
    rpcClientProvider.overrideWith(
      (ref) => JsonRpcClient(
        endpoint: server.uri(ServerApi.rpc),
        httpClient: ref.watch(httpClientProvider),
      ),
    ),
    nodeProcessManagerProvider.overrideWith((ref) {
      final manager = RemoteNodeProcessManager(server);
      ref.onDispose(manager.dispose);
      return manager;
    }),
    installationRepositoryProvider.overrideWithValue(
      RemoteInstallationRepository(server),
    ),
    preflightProbeProvider.overrideWithValue(RemotePreflightProbe(server)),
    swiftSyncHintsProvider.overrideWithValue(RemoteSwiftSyncHints(server)),
    utreexoPeerFinderProvider.overrideWith(
      (ref) => UtreexoPeerFinder(
        rpc: ref.watch(nodeRpcRepositoryProvider),
        resolve: remoteHostResolver(server),
        probe: remotePeerProbe(server),
      ),
    ),
    walletStoreFactoryProvider.overrideWithValue(
      (network) => RemoteWalletStore(server, network),
    ),
  ];
}

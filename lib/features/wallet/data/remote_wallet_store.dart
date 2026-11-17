import 'package:fpdart/fpdart.dart';

import '../../../core/errors/failure.dart';
import '../../../core/remote/server_api.dart';
import '../../../core/remote/server_client.dart';
import '../../settings/domain/bitcoin_network.dart';
import '../domain/wallet_sync_ports.dart';

/// An account's synced public data, kept by the app's server (the web
/// build) in the same files as the desktop app.
class RemoteWalletStore implements WalletStore {
  RemoteWalletStore(this._server, this.network);

  final AppServerClient _server;
  final BitcoinNetwork network;

  String _path(String id) =>
      '${ServerApi.walletStore}/${network.cliValue}/${Uri.encodeComponent(id)}';

  @override
  Future<Either<Failure, WalletSyncData>> load(String accountId) =>
      _server.call(
        _server.getJson(_path(accountId)),
        (v) => WalletSyncData.fromJson((v! as Map).cast<String, Object?>()),
      );

  @override
  Future<Either<Failure, Unit>> save(String accountId, WalletSyncData data) =>
      _server.call(
        _server.putJson(_path(accountId), data.toJson()),
        (_) => unit,
      );
}

import 'dart:async';
import 'dart:io' show File;

import 'package:fpdart/fpdart.dart';

import '../../../core/errors/failure.dart';
import '../../../core/remote/server_api.dart';
import '../../../core/remote/server_client.dart';
import '../../settings/domain/bitcoin_network.dart';
import '../../settings/domain/node_settings.dart';
import '../domain/preflight.dart';
import '../domain/utreexo_peer.dart';
import 'preflight_probe.dart';
import 'swift_sync_hints.dart';

/// Start checks, run by the app's server on its own machine (the web
/// build). The server uses its stored settings; [settings] only identify
/// the call.
class RemotePreflightProbe implements PreflightProbe {
  RemotePreflightProbe(this._server);

  final AppServerClient _server;

  @override
  String? get homeDir => null;

  @override
  Future<PreflightFacts> gather(NodeSettings settings) async =>
      PreflightFacts.fromJson(
        await _server.postJson(ServerApi.preflightGather),
      );

  @override
  Future<bool> restrictDataDir(NodeSettings settings) async =>
      (await _server.postJson(ServerApi.preflightRestrict))['ok'] == true;

  @override
  Future<DiskUsage> diskUsage(NodeSettings settings) async =>
      DiskUsage.fromJson(await _server.postJson(ServerApi.preflightDisk));

  @override
  Future<int?> freeBytes(String path) async => null;

  @override
  Future<int?> usedBytes(String path) async => null;
}

/// Swift Sync hints, prepared by the app's server in its own data folder
/// (the web build). Download progress arrives on the server's events.
class RemoteSwiftSyncHints implements SwiftSyncHints {
  RemoteSwiftSyncHints(this._server);

  final AppServerClient _server;

  @override
  String? get homeDir => null;
  @override
  Duration get idleTimeout => const Duration(seconds: 60);
  @override
  int get maxBytes => 1 << 30;

  @override
  File hintsFile(NodeSettings s) =>
      throw UnsupportedError('The hints file lives on the server.');
  @override
  File parkedFile(NodeSettings s) =>
      throw UnsupportedError('The hints file lives on the server.');

  @override
  Future<Either<Failure, HintsOutcome>> prepare(
    NodeSettings settings, {
    HintsProgress? onProgress,
  }) async {
    final progress = _server.events.listen((e) {
      if (e['type'] == ServerApi.eventHints) {
        onProgress?.call((e['received']! as num).toInt());
      }
    });
    try {
      // Mainnet hints are about 125 MB.
      return await _server.call(
        _server.postJson(
          ServerApi.hintsPrepare,
          null,
          const Duration(minutes: 30),
        ),
        (v) => hintsOutcomeFromJson((v! as Map).cast<String, Object?>()),
      );
    } finally {
      await progress.cancel();
    }
  }
}

/// DNS for the Utreexo seeds, through the app's server.
Future<List<String>> Function(String host) remoteHostResolver(
  AppServerClient server,
) => (host) async {
  final r = await server.postJson(ServerApi.resolveHost, {'host': host});
  return [for (final a in (r['addresses'] as List?) ?? const []) '$a'];
};

/// The P2P handshake with a candidate peer, run by the app's server.
Future<PeerProbe> Function(String host, int port, BitcoinNetwork network)
remotePeerProbe(AppServerClient server) => (host, port, network) async {
  try {
    return PeerProbe.fromJson(
      await server.postJson(ServerApi.peerProbe, {
        'host': host,
        'port': port,
        'network': network.cliValue,
      }),
    );
  } on Object catch (e) {
    return PeerProbe.failed('$e');
  }
};

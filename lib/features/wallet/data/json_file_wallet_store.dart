import 'dart:convert';
import 'dart:io';

import 'package:fpdart/fpdart.dart';

import '../../../core/errors/failure.dart';
import '../domain/wallet_sync_ports.dart';

/// One JSON file per account, replaced atomically (write a temp file, then
/// rename). Holds only public chain data.
class JsonFileWalletStore implements WalletStore {
  JsonFileWalletStore(this.directory);

  final Directory directory;
  static const schemaVersion = WalletSyncData.schemaVersion;
  static final _safeId = RegExp(r'^[A-Za-z0-9_-]{1,64}$');

  File _file(String id) => File('${directory.path}/wallet-$id.json');

  @override
  Future<Either<Failure, WalletSyncData>> load(String accountId) async {
    if (!_safeId.hasMatch(accountId)) {
      return const Left(StorageFailure('invalid account id'));
    }
    final file = _file(accountId);
    if (!await file.exists()) return const Right(WalletSyncData());
    try {
      final json =
          jsonDecode(await file.readAsString()) as Map<String, Object?>;
      if (json['schemaVersion'] != schemaVersion) {
        return Left(
          StorageFailure('unsupported schema ${json['schemaVersion']}'),
        );
      }
      return Right(WalletSyncData.fromJson(json));
    } on Object catch (e) {
      // A corrupt file must never be silently overwritten with partial data;
      // the caller decides (the engine falls back to a full resync).
      return Left(StorageFailure('corrupt wallet state: $e'));
    }
  }

  @override
  Future<Either<Failure, Unit>> save(String accountId, WalletSyncData d) async {
    if (!_safeId.hasMatch(accountId)) {
      return const Left(StorageFailure('invalid account id'));
    }
    try {
      await directory.create(recursive: true);
      final json = jsonEncode(d.toJson());
      final target = _file(accountId);
      final temp = File('${target.path}.tmp');
      await temp.writeAsString(json, flush: true);
      await temp.rename(target.path);
      return const Right(unit);
    } on FileSystemException catch (e) {
      return Left(StorageFailure(e.message));
    }
  }
}

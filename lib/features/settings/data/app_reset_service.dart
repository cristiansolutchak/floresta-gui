import 'dart:io';

import 'package:fpdart/fpdart.dart';

import '../../../core/errors/failure.dart';
import '../../../core/platform/app_paths.dart';
import '../../../core/storage/preferences_store.dart';
import '../domain/app_reset.dart';

/// Carries out the three [ResetScope]s. Each removes only what it
/// names; callers must stop the node first and confirm with the user.
class AppResetService {
  AppResetService({required this.prefs, required this.paths});

  final PreferencesStore prefs;
  final AppPaths paths;

  /// Prefixes of every preference this app writes.
  static const _ownedPrefixes = ['settings.', 'wallet.', 'ui.', 'updates.'];

  /// Clears this app's preferences. The next launch starts the wizard.
  Future<Either<Failure, Unit>> resetSettings() async {
    try {
      for (final k in prefs.getKeys().toList()) {
        if (_ownedPrefixes.any(k.startsWith)) await prefs.remove(k);
      }
      return const Right(unit);
    } on Object catch (e) {
      return Left(ResetFailure('Could not clear the app settings ($e).'));
    }
  }

  /// The florestad copies this app installed (`versions/`, `.staging/`,
  /// `current.json`). Keeps `trust.json`, so a reinstall still refuses
  /// release information older than what this computer already saw.
  List<FileSystemEntity> get managedFloresta => [
    paths.versions,
    paths.staging,
    paths.currentPointer,
  ].where((e) => e.existsSync()).toList();

  Future<Either<Failure, Unit>> removeManagedFloresta() async {
    try {
      for (final e in managedFloresta) {
        await e.delete(recursive: true);
      }
      return const Right(unit);
    } on Object catch (e) {
      return Left(
        ResetFailure(
          'Could not remove the installed Floresta ($e).',
          recovery: 'Stop the node, then try again.',
        ),
      );
    }
  }

  /// What [deleteChainData] would remove from [dataDir]: empty when there
  /// is no node data there (never created, or already deleted), a failure
  /// when the folder is Bitcoin Core's.
  Either<Failure, List<String>> chainDataIn(String dataDir) {
    final dir = Directory(dataDir);
    if (!dir.existsSync()) return const Right([]);
    final names = {
      for (final e in dir.listSync(followLinks: false))
        e.uri.pathSegments.where((s) => s.isNotEmpty).last,
    };
    return switch (classifyDataFolder(names)) {
      DataFolderKind.floresta => Right(chainDataToDelete(names)),
      DataFolderKind.noChainState => const Right([]),
      DataFolderKind.bitcoinCore => Left(
        ResetFailure(
          '$dataDir holds Bitcoin Core data, so nothing in it is removed.',
          recovery:
              'Choose Floresta\'s own data folder in Settings if this is '
              'not it.',
        ),
      ),
    };
  }

  /// Deletes only the [florestadDataEntries] and Sled snapshots in
  /// [dataDir] ([chainDataToDelete]); the folder and
  /// anything else in it (other networks' folders, user files) stay.
  Future<Either<Failure, List<String>>> deleteChainData(String dataDir) async {
    final plan = chainDataIn(dataDir);
    if (plan case Left(:final value)) return Left(value);
    final names = plan.getOrElse((_) => const []);
    // In order: `chaindata` goes last ([florestadDataEntries]).
    try {
      for (final n in names) {
        final path = '$dataDir${Platform.pathSeparator}$n';
        final type = FileSystemEntity.typeSync(path, followLinks: false);
        // Never follow a link out of the data folder.
        if (type == FileSystemEntityType.link) {
          await Link(path).delete();
        } else if (type == FileSystemEntityType.directory) {
          await Directory(path).delete(recursive: true);
        } else if (type == FileSystemEntityType.file) {
          await File(path).delete();
        }
      }
      return Right(names);
    } on Object catch (e) {
      return Left(
        ResetFailure(
          'Removing the node data stopped part way ($e).',
          recovery:
              'Stop the node and try again. Floresta rebuilds anything that '
              'is missing on its next start.',
        ),
      );
    }
  }
}

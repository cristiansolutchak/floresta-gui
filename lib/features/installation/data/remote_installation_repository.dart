import 'package:fpdart/fpdart.dart';

import '../../../core/errors/failure.dart';
import '../../../core/remote/server_api.dart';
import '../../../core/remote/server_client.dart';
import '../domain/installation.dart';
import '../domain/installation_repository.dart';

/// The florestad the app's server runs (the web build). [configuredPath] is
/// ignored: the server decides what it runs.
class RemoteInstallationRepository implements InstallationRepository {
  RemoteInstallationRepository(this._server);

  final AppServerClient _server;

  @override
  Future<Either<Failure, FlorestaInstallation>> detect({
    String? configuredPath,
  }) => _server.call(
    _server.getJson(ServerApi.installation),
    (v) => FlorestaInstallation.fromJson((v! as Map).cast<String, Object?>()),
  );
}

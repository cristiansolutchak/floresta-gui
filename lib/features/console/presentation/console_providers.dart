import 'package:riverpod/riverpod.dart';

import '../../../core/providers.dart';
import '../../node/presentation/node_controller.dart';
import '../../settings/presentation/settings_controller.dart';
import '../data/console_repositories.dart';
import '../domain/console_repository.dart';

final rpcConsoleRepositoryProvider = Provider<ConsoleRepository>(
  (ref) => RpcConsoleRepository(ref.watch(rpcClientProvider)),
);

final electrumConsoleRepositoryProvider = Provider<ConsoleRepository>((ref) {
  final port = ref.watch(
    settingsControllerProvider.select((s) => s.electrumPort),
  );
  return ElectrumConsoleRepository(
    host: '127.0.0.1',
    port: port,
    connector: ref.watch(electrumConnectorProvider),
  );
});

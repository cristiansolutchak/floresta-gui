import 'package:riverpod/riverpod.dart';

/// What this build of the app can do on the machine it runs on. The same
/// screens adapt to it, instead of checking for the web themselves.
class PlatformCapabilities {
  const PlatformCapabilities({this.localNode = true});

  /// The node runs on this computer as a child of this app (the desktop
  /// app). Off in the web build, where the app's server runs the node and
  /// owns its files.
  final bool localNode;

  bool get canInstallFlorestad => localNode;
  bool get canSelfUpdate => localNode;
  bool get canChooseDataFolder => localNode;
  bool get canChooseRpcPort => localNode;
  bool get canUseExistingNode => localNode;
  bool get canResetAppData => localNode;
  bool get canRepairWalletStore => localNode;
  bool get canSaveFiles => localNode;

  /// Quitting the app stops the node it started; closing a browser tab must
  /// never stop the server's node.
  bool get stopsNodeOnExit => localNode;
}

final platformCapabilitiesProvider = Provider<PlatformCapabilities>(
  (ref) => const PlatformCapabilities(),
);

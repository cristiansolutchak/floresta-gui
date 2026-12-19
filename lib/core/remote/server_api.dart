/// Paths and event names of the API the app's server offers to the web
/// build. Both sides use these constants, so they cannot drift apart.
abstract final class ServerApi {
  static const prefs = '/api/prefs';
  static const rpc = '/api/rpc';
  static const electrum = '/api/electrum';
  static const events = '/api/events';
  static const process = '/api/process';
  static const processStart = '/api/process/start';
  static const processStop = '/api/process/stop';
  static const installation = '/api/installation';
  static const preflightGather = '/api/preflight/gather';
  static const preflightRestrict = '/api/preflight/restrict';
  static const preflightDisk = '/api/preflight/disk';
  static const hintsPrepare = '/api/hints/prepare';
  static const peerProbe = '/api/p2p/probe';
  static const resolveHost = '/api/dns/resolve';

  /// `{"platform": {os, arch}, "host": "Umbrel" | null}`.
  static const host = '/api/host';

  /// `/api/wallet-store/<network>/<account id>`.
  static const walletStore = '/api/wallet-store';

  /// Event types on [events]: `{"type": …, …}`.
  static const eventState = 'state';
  static const eventLog = 'log';
  static const eventSwiftSync = 'swiftSync';
  static const eventHints = 'hints';
  static const eventSnapshot = 'snapshot';
}

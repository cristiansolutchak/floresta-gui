import '../../settings/domain/node_settings.dart';

/// Builds the florestad argument list from settings.
///
/// Every flag here exists in `bin/florestad/src/cli.rs`. `--daemon` is never
/// passed: the app supervises the child directly, and daemonizing would
/// detach it and silence stdout.
List<String> florestadLaunchArgs(NodeSettings settings) {
  return [
    '--network',
    settings.network.cliValue,
    if (settings.dataDir case final dir?) ...['--data-dir', dir],
    // Always bind loopback explicitly. Since v0.10.0 the RPC needs the
    // cookie florestad writes in its data folder; the app reads it there.
    '--rpc-address',
    '127.0.0.1:${settings.effectiveRpcPort}',
    // v0.10.0 writes <datadir>/debug.log by default and removed
    // `--log-to-file` (cli.rs: `log_file`, `no_log_file`).
    if (!settings.logToFile) '--no-log-file',
    if (settings.disableCompactFilters) '--no-cfilters',
    if (!settings.usesAssumeUtreexo) '--no-assume-utreexo',
    // Backfill only re-checks what assume-utreexo skipped.
    if (settings.usesAssumeUtreexo && !settings.backfill) '--no-backfill',
    if (settings.filtersStartHeight case final h?) ...[
      '--filters-start-height',
      '$h',
    ],
  ];
}

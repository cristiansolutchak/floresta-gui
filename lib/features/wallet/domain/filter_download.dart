import 'package:equatable/equatable.dart';

/// Compact block filter download as florestad's log tells it.
///
/// florestad `3a47993` (`crates/floresta-wire/src/p2p_wire/node/running_ctx.rs`,
/// `download_filters`) logs "Downloading filters from height N" before it
/// asks a peer for each batch of up to [batch] filters, and logs nothing
/// once its filters reach the chain tip. It downloads only after the chain
/// sync and only while a peer that serves compact filters is connected.
/// No RPC reports it (`getblockfilter` is not implemented), so it is known
/// only for a node this app started and whose output it reads.
///
/// `rescanblockchain` (`json_rpc/wallet.rs`) scans whatever filters the node
/// has at that moment, so a rescan sent before they are complete finds
/// nothing, or only part of the history. Log text is not an API: re-check
/// the string on every upstream upgrade.
class FilterDownload extends Equatable {
  const FilterDownload({this.firstHeight, this.lastHeight});

  /// Filters florestad asks for per request (`height + 500`).
  static const batch = 500;

  static final _line = RegExp(r'Downloading filters from height (\d+)');

  /// The first batch seen since the node started.
  final int? firstHeight;

  /// The latest batch requested.
  final int? lastHeight;

  /// Pure: the download after one more log line.
  FilterDownload next(String line) {
    final m = _line.firstMatch(line);
    if (m == null) return this;
    final h = int.parse(m[1]!);
    return FilterDownload(firstHeight: firstHeight ?? h, lastHeight: h);
  }

  @override
  List<Object?> get props => [firstHeight, lastHeight];
}

/// The filter download as the wallet sees it.
class FilterDownloadStatus extends Equatable {
  const FilterDownloadStatus({
    this.observable = false,
    this.progress = const FilterDownload(),
    this.chainHeight,
  });

  /// True when the app reads the output of a node that keeps filters: one it
  /// started itself (not adopted, not external) with filters enabled.
  final bool observable;
  final FilterDownload progress;

  /// The node's best header height (`getblockchaininfo`), which florestad
  /// downloads filters up to.
  final int? chainHeight;

  /// The last batch requested reaches the chain tip.
  bool get caughtUp => switch ((progress.lastHeight, chainHeight)) {
    (final h?, final tip?) => h + FilterDownload.batch >= tip,
    _ => false,
  };

  bool get downloading =>
      observable && progress.lastHeight != null && !caughtUp;

  /// Share of the filters fetched since the node started, or null when
  /// unknown.
  double? get fraction {
    final first = progress.firstHeight;
    final last = progress.lastHeight;
    final tip = chainHeight;
    if (first == null || last == null || tip == null || tip <= first) {
      return null;
    }
    return ((last - first) / (tip - first)).clamp(0.0, 1.0);
  }

  @override
  List<Object?> get props => [observable, progress, chainHeight];
}

/// Why an owed rescan is still waiting for the filters.
enum FilterWait {
  /// Nothing to wait for: the filters reached the tip, or the app cannot
  /// see the download (adopted or external node, filters disabled).
  none,

  /// The node is downloading filters and has not reached the tip.
  downloading,

  /// The chain is synced but no filter download has been seen yet.
  notStarted,
}

/// After this long synced without a single filter line the rescan runs
/// anyway. Once its filters are complete florestad still logs one line per
/// new block (about every ten minutes), so an hour of silence means it is
/// not downloading filters at all (for example, no peer serves them), and
/// waiting longer would not help.
const noFilterLinesAfter = Duration(hours: 1);

/// Whether an owed rescan has to keep waiting, given [status] and how long
/// the chain has been synced ([syncedFor]).
FilterWait filterWait(
  FilterDownloadStatus status, {
  required Duration syncedFor,
}) {
  if (!status.observable || status.caughtUp) return FilterWait.none;
  if (status.progress.lastHeight != null) return FilterWait.downloading;
  return syncedFor >= noFilterLinesAfter
      ? FilterWait.none
      : FilterWait.notStarted;
}

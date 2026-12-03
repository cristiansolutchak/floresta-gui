/// What each reset removes. Three separate scopes, never combined
/// silently:
///
/// - [ResetScope.settings]: this app's preferences (the first-run wizard
///   runs again). Floresta and its data are untouched.
/// - [ResetScope.managedFloresta]: the florestad copies this app installed
///   in its own folder. A florestad the user chose or built is never touched,
///   and neither is any node data.
/// - [ResetScope.chainData]: the node's data for one network. Only the
///   entries florestad itself creates are removed, never the folder or
///   anything else in it. Needs explicit confirmation naming what is lost.
enum ResetScope { settings, managedFloresta, chainData }

/// Entries florestad creates in a network's data folder. From v0.9.1,
/// observed in real runs on regtest and signet (2026-10-25): chain state,
/// Utreexo accumulator blobs, the watch-only wallet database, compact block
/// filters and their index, the node's config cache, known peers and its
/// log. The wallet database's Sled snapshots (`snap.<hex>`) have varying
/// names and are matched by [isSledSnapshot].
///
/// Added by upstream master@3a47993 (the pinned build), seen in a mainnet
/// data folder on 2026-12-03 and checked in source:
/// - `cfilters-index-v2`: the filter index
///   (`floresta-compact-filters/src/flat_filters_store.rs`, `INDEX_SUFFIX`);
///   it must go with `cfilters`, or it points at filters that are gone;
/// - `anchors.json`: Utreexo peers saved for the next start
///   (`floresta-wire/src/p2p_wire/address_man.rs`);
/// - `.sync_node_state`: the backfill's progress
///   (`floresta-wire/src/p2p_wire/node/running_ctx.rs`). An empty file means
///   "backfill finished", so keeping it after the chain state is deleted
///   would make the next sync skip backfill and leave history assumed.
///
/// `chaindata` is last: it is what marks the folder as Floresta's
/// ([classifyDataFolder]), so if a delete stops part way the rest can still
/// be removed on a second try. The Swift Sync hints file
/// (`<network>.hints`) is not node data and is kept.
const florestadDataEntries = <String>[
  'blobs',
  'db',
  'cfilters',
  'cfilters-index',
  'cfilters-index-v2',
  'conf',
  'peers.json',
  'anchors.json',
  '.sync_node_state',
  'debug.log',
  'chaindata',
];

/// What a data folder holds, as far as deleting node data is concerned.
enum DataFolderKind {
  /// florestad's chain state is there: its entries may be deleted.
  floresta,

  /// Bitcoin Core's data: never touched.
  bitcoinCore,

  /// No florestad chain state: nothing to delete (never created, or
  /// already deleted).
  noChainState,
}

DataFolderKind classifyDataFolder(Set<String> entries) =>
    entries.contains('chainstate') || entries.contains('bitcoin.conf')
    ? DataFolderKind.bitcoinCore
    : entries.contains('chaindata')
    ? DataFolderKind.floresta
    : DataFolderKind.noChainState;

/// A folder is treated as Floresta's only if florestad's chain state is
/// there. Anything else (an empty folder, a Bitcoin Core folder, a home
/// folder) is refused.
bool looksLikeFlorestaData(Set<String> entries) =>
    classifyDataFolder(entries) == DataFolderKind.floresta;

/// A snapshot file of florestad's Sled wallet database (`conf`, `db`,
/// `snap.<hex>`, `blobs/`; `floresta-watch-only/src/kv_database.rs` at
/// v0.9.1).
bool isSledSnapshot(String name) =>
    RegExp(r'^snap\.[0-9A-Fa-f]+$').hasMatch(name);

/// The [florestadDataEntries] actually present, plus any Sled snapshots,
/// i.e. what a chain-data reset would delete.
///
/// The snapshots must go with `db`: a snapshot left next to the fresh, empty
/// `db` florestad creates makes Sled refuse the store, and florestad then
/// stops at "Loading watch-only wallet" on every start (seen on mainnet,
/// 2026-10-28).
List<String> chainDataToDelete(Set<String> entries) => [
  for (final e in florestadDataEntries)
    if (e != 'chaindata' && entries.contains(e)) e,
  ...entries.where(isSledSnapshot).toList()..sort(),
  if (entries.contains('chaindata')) 'chaindata',
];

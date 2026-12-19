import 'package:equatable/equatable.dart';

/// The Logs screen filters, mapped from florestad's tracing targets. Lines
/// read `<date> <time> <LEVEL> <target>: <message>`, where the target is:
///
/// - v0.9.1: the full module path, `floresta_chain::pruned_utreexo::…`
///   (`bin/florestad/src/main.rs`, `with_target(true)`);
/// - master since 8d292ab (2026-04-03), so `3a47993` and v0.10.0: a short
///   alias per crate at INFO and above (`chain`, `wire`, `node`, …), and the
///   full path only at DEBUG (`ShortTargetFormatter::short_target`,
///   `bin/florestad/src/logger.rs`) [SRC, re-checked at `1ef2835`,
///   2026-12-11].
///
/// Two crates span several areas: `node` holds the startup, the JSON-RPC
/// server and the wallet RPCs, and `wire` the P2P layer and the sync state
/// machines. With the short alias only the message tells them apart, so a
/// few upstream message prefixes decide (re-check them on every upstream
/// bump); any other line stays with its crate's main area.
enum LogCategory {
  sync('Sync', 'sync'),
  network('Network', 'p2p'),
  services('Services', 'svc'),
  wallet('Wallet', 'wallet'),
  rpc('RPC', 'rpc'),
  electrum('Electrum', 'electrum');

  const LogCategory(this.label, this.tag);
  final String label;

  /// Short tag shown before each line ("[p2p]").
  final String tag;

  /// The category for a line's tracing [target] and [message].
  static LogCategory of(String target, String message) {
    // A full path names the module, which beats reading the message.
    if (target.startsWith('floresta_node::json_rpc::wallet')) return wallet;
    if (target.startsWith('floresta_node::json_rpc')) return rpc;
    if (_syncModules.any(target.startsWith)) return sync;
    return switch (_crate(target)) {
      'chain' => sync,
      'wire' => _wire(message),
      'mempool' => network,
      'electrum' => electrum,
      'rpc' => rpc,
      'watch_only' || 'compact_filters' => wallet,
      'node' => _node(message),
      _ => services,
    };
  }

  /// The P2P modules that run initial sync (`crates/floresta-wire/src/
  /// p2p_wire/node/`), as they appear in a full path.
  static const _syncModules = [
    'floresta_wire::p2p_wire::node::sync_ctx',
    'floresta_wire::p2p_wire::node::swift_sync_ctx',
    'floresta_wire::p2p_wire::node::chain_selector_ctx',
  ];

  /// The crate's alias as v0.10.0 prints it: `floresta_chain::…` and
  /// `chain` are both "chain".
  static String _crate(String target) {
    final first = target.split('::').first;
    return first.startsWith('floresta_') ? first.substring(9) : first;
  }

  /// `wire` lines: sync from `swift_sync_ctx.rs`, `chain_selector_ctx.rs`
  /// and `sync_ctx.rs`; filter downloads (`running_ctx.rs`) serve wallet
  /// rescans; the rest is peers and blocks.
  static LogCategory _wire(String message) {
    final m = message.toLowerCase();
    if (m.contains('swiftsync') ||
        message.contains('IBD') ||
        m.contains('downloading headers') ||
        m.startsWith('assuming chain') ||
        m.startsWith('starting sync node')) {
      return sync;
    }
    if (m.startsWith('downloading filters')) return wallet;
    return network;
  }

  /// `node` lines: RPC from `json_rpc/{server,auth}.rs` and the `RPC …`
  /// startup notes, Electrum's listeners and wallet setup from
  /// `florestad.rs`, wallet RPCs from `json_rpc/wallet.rs`.
  static LogCategory _node(String message) {
    final m = message.toLowerCase();
    if (m.startsWith('rpc') ||
        m.startsWith('--rpc-') ||
        m.contains('password attempt') ||
        m.contains('floresta is probably already running')) {
      return rpc;
    }
    if (m.startsWith('electrum')) return electrum;
    if (m.contains('descriptor') ||
        m.contains('xpub') ||
        m.contains('wallet') ||
        m.contains('rescan') ||
        m.contains('compact filters')) {
      return wallet;
    }
    return services;
  }
}

/// One daemon line split into what the Logs screen shows.
class ParsedLogLine extends Equatable {
  const ParsedLogLine({
    required this.text,
    required this.category,
    this.time,
    this.level,
    this.message,
  });

  /// The line as captured (already redacted).
  final String text;
  final LogCategory category;

  /// "12:04:01", when the line has florestad's timestamp.
  final String? time;

  /// INFO, WARN, ERROR, DEBUG or TRACE.
  final String? level;

  /// The text after the target; null for lines in another format.
  final String? message;

  bool get isProblem => level == 'WARN' || level == 'ERROR';

  @override
  List<Object?> get props => [text, category, time, level, message];
}

// `--debug` adds milliseconds to the time (`TIMESTAMP_FORMAT_DEBUG`).
final _line = RegExp(
  r'^\d{4}-\d{2}-\d{2} (\d{2}:\d{2}:\d{2})(?:\.\d+)?\s+(TRACE|DEBUG|INFO|WARN|ERROR)\s+([A-Za-z0-9_:]+): ?(.*)$',
);

/// Parses daemon lines. Lines without florestad's prefix (wrapped output,
/// the app's own notes) belong to the previous line's category, or to
/// Services when there is none.
List<ParsedLogLine> parseLogLines(Iterable<String> lines) {
  var previous = LogCategory.services;
  return [
    for (final text in lines)
      if (_line.firstMatch(text) case final m?)
        () {
          previous = LogCategory.of(m.group(3)!, m.group(4)!);
          return ParsedLogLine(
            text: text,
            category: previous,
            time: m.group(1),
            level: m.group(2),
            message: m.group(4),
          );
        }()
      else
        ParsedLogLine(text: text, category: previous),
  ];
}

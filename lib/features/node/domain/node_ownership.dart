/// Whether the node answering on this app's RPC port is this user's node.
///
/// The RPC port listens on `127.0.0.1`, which every account on the computer
/// shares, and florestad v0.9.x's RPC has no authentication (v0.10.0 needs the
/// cookie in its data folder). So a v0.9.x node that another
/// account left running answers here too, and the app used to take it for
/// its own: it showed that account's watch-only descriptors and could stop
/// its node.
///
/// `getrpcinfo` reports `logpath`, which florestad always sets to
/// `<datadir>/debug.log` (`florestad.rs`, `RpcImpl::create`, and
/// `json_rpc/control.rs` `get_rpc_info`, at `3a47993` and `v0.9.1`). A node
/// whose log is not in the data folder this user configured writes
/// somewhere else: another account's home, or a folder this app was not
/// set up to use.
abstract final class NodeOwnership {
  /// True when [logPath] (from `getrpcinfo`) is `debug.log` directly inside
  /// [dataDir] (the folder this app passes or would pass as `--data-dir`).
  static bool isOurs({required String logPath, required String dataDir}) {
    final log = _segments(logPath);
    if (log.isEmpty) return false;
    final parent = log.sublist(0, log.length - 1);
    final dir = _segments(dataDir);
    if (parent.length != dir.length) return false;
    for (var i = 0; i < dir.length; i++) {
      if (parent[i] != dir[i]) return false;
    }
    return true;
  }

  /// What the app says about a node on [port] that writes to [dataDir]
  /// (null when unknown) instead of this user's data folder.
  static String foreignMessage({required String? dataDir, required int port}) =>
      dataDir == null
      ? 'Another program is using port $port and does not accept this '
            'app\'s login (Floresta 0.10 only accepts the cookie in its own '
            'data folder). It is most likely a Floresta node of another '
            'account on this computer, or Bitcoin Core. The app does not use '
            'it. Quit it to free the port, or pick another RPC port in '
            'Settings.'
      : 'Another Floresta node is using port $port. It keeps its data in '
            '$dataDir, not in the folder this app is set '
            'up to use, so it most likely belongs to another account on this '
            'computer. The app does not use it, show its wallets or stop it. '
            'Quit Floresta in that account to free the port, or pick another '
            'RPC port in Settings.';

  /// The folder of [logPath], for messages.
  static String folderOf(String logPath) {
    final s = logPath.replaceAll('\\', '/');
    final i = s.lastIndexOf('/');
    return i <= 0 ? logPath : logPath.substring(0, i);
  }

  /// Path segments with `.`/`..`, repeated and trailing separators resolved,
  /// so `/home/a/.floresta/` and `/home/a//.floresta` compare equal. Both
  /// separators are accepted (Windows paths).
  static List<String> _segments(String path) {
    final out = <String>[];
    final s = path.trim().replaceAll('\\', '/');
    if (s.startsWith('/')) out.add('');
    for (final part in s.split('/')) {
      if (part.isEmpty || part == '.') continue;
      if (part == '..') {
        if (out.isNotEmpty && out.last.isNotEmpty) out.removeLast();
        continue;
      }
      out.add(part);
    }
    return out;
  }
}

import 'dart:convert';
import 'dart:io';

/// Supplies the `Authorization` header value for one JSON-RPC request, or
/// null to send none. Called for every request: florestad writes a new
/// cookie on each start, so a value read earlier goes stale.
typedef RpcAuthorization = Future<String?> Function();

/// The cookie file's user, fixed by florestad
/// (`json_rpc/auth.rs`, `COOKIE_USER`).
const rpcCookieUser = '__cookie__';

/// The file florestad writes inside the network's data folder
/// (`floresta-rpc/src/lib.rs`, `COOKIE_FILE_NAME`).
const rpcCookieFileName = '.cookie';

/// Turns the contents of florestad's cookie file (`__cookie__:<64 hex>`)
/// into an HTTP Basic header value. Null for anything that is not that.
///
/// florestad splits the file on the first `:` (`read_cookie_file`) and its
/// header parser accepts ASCII only, so anything else could never log in.
String? basicAuthFromCookie(String contents) {
  final line = contents.trim();
  final colon = line.indexOf(':');
  if (colon <= 0 || colon == line.length - 1) return null;
  if (line.codeUnits.any((c) => c > 0x7e || c < 0x20)) return null;
  return 'Basic ${base64Encode(utf8.encode(line))}';
}

/// Reads [cookiePath] on every call. Null when the file is missing or not
/// readable (a node that is not running, or one that belongs to another
/// account: florestad creates the cookie with mode 0600).
RpcAuthorization cookieAuthorization(String cookiePath) => () async {
  try {
    return basicAuthFromCookie(await File(cookiePath).readAsString());
  } on FileSystemException {
    return null;
  } on FormatException {
    return null;
  }
};

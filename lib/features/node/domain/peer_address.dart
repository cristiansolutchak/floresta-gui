import 'package:fpdart/fpdart.dart';

/// Checks a peer address for `addnode`: an IP with a port (`1.2.3.4:8333`,
/// `[2001:db8::1]:8333`) or a bare IP, which gets the network's default P2P
/// port. florestad v0.9.1 takes only those (`json_rpc/network.rs`
/// `add_node`). Since `c7d906de` (in master `3a47993` and v0.10.0) it also
/// resolves host names and takes `.onion` addresses
/// (`BitcoinSocketAddr::parse_address` with `SystemResolver`), but this app
/// still takes IPs only, so the same input works on every version.
Either<String, String> validatePeerAddress(String input) {
  final s = input.trim();
  if (s.isEmpty) return const Left('Enter an IP address and port.');

  bool isV4(String v) {
    try {
      Uri.parseIPv4Address(v);
      return true;
    } on FormatException {
      return false;
    }
  }

  bool isV6(String v) {
    try {
      Uri.parseIPv6Address(v);
      return true;
    } on FormatException {
      return false;
    }
  }

  bool isPort(String p) {
    final n = int.tryParse(p);
    return n != null && n > 0 && n <= 65535 && p == '$n';
  }

  // [v6]:port
  final bracket = RegExp(r'^\[([0-9A-Fa-f:.]+)\]:(\d+)$').firstMatch(s);
  if (bracket != null) {
    return isV6(bracket.group(1)!) && isPort(bracket.group(2)!)
        ? Right(s)
        : const Left('That IPv6 address or port is not valid.');
  }
  if (isV6(s) && s.contains(':')) return Right(s);
  final parts = s.split(':');
  if (parts.length == 2 && isV4(parts[0])) {
    return isPort(parts[1])
        ? Right(s)
        : const Left('The port must be a number from 1 to 65535.');
  }
  if (parts.length == 1 && isV4(s)) return Right(s);
  return const Left(
    'This app accepts IP addresses only, for example 1.2.3.4:8333.',
  );
}

/// Host and port of an address [validatePeerAddress] accepted. A bare IP
/// gets [defaultPort], as `addnode` gives it the network's P2P port.
({String host, int port}) splitPeerAddress(String address, int defaultPort) {
  final bracket = RegExp(r'^\[(.+)\]:(\d+)$').firstMatch(address);
  if (bracket != null) {
    return (host: bracket.group(1)!, port: int.parse(bracket.group(2)!));
  }
  final colons = ':'.allMatches(address).length;
  if (colons == 1) {
    final i = address.indexOf(':');
    return (
      host: address.substring(0, i),
      port: int.parse(address.substring(i + 1)),
    );
  }
  // A bare IPv4 address, or a bare IPv6 one (several colons, no port).
  return (host: address, port: defaultPort);
}

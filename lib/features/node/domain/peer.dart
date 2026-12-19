import 'package:equatable/equatable.dart';

/// Domain view of one `getpeerinfo` entry. Floresta's shape differs from
/// Bitcoin Core's (`crates/floresta-rpc/src/rpc_types.rs` `PeerInfo`).
class Peer extends Equatable {
  const Peer({
    required this.id,
    required this.address,
    required this.userAgent,
    required this.inbound,
    required this.kind,
    required this.state,
    required this.transport,
    required this.initialHeight,
    required this.services,
  });

  final int id;
  final String address;
  final String userAgent;
  final bool inbound;

  /// "Regular", "Feeler" or "Extra" upstream.
  final String kind;

  /// "Ready", "Connecting" or "Banned" upstream.
  final String state;
  final String transport;
  final int initialHeight;
  final List<String> services;

  bool get isReady => state.toLowerCase() == 'ready';

  /// [kind] for people. florestad v0.10.0 reports Bitcoin Core's names
  /// (`ConnectionKind::as_str` in `floresta-wire` `p2p_wire/node/mod.rs`);
  /// v0.9.1 reported its own (`regular`). Unknown names are shown as given.
  String get kindLabel => switch (kind) {
    'outbound-full-relay' => 'Full relay',
    'block-relay-only' => 'Block relay',
    'addr-fetch' => 'Address fetch',
    '' => kind,
    _ => '${kind[0].toUpperCase()}${kind.substring(1)}',
  };

  /// NODE_UTREEXO is bit 12 (`floresta-common` `service_flags::UTREEXO =
  /// 1 << 12`). rust-bitcoin has no name for it, so it arrives inside the
  /// hex part of the flags (e.g. `0x1000`).
  bool get supportsUtreexo => services.any((s) {
    if (s.toUpperCase().contains('UTREEXO')) return true;
    if (!s.startsWith('0x')) return false;
    final bits = BigInt.tryParse(s.substring(2), radix: 16);
    return bits != null && (bits >> 12) & BigInt.one == BigInt.one;
  });

  /// Serves Utreexo proofs for old blocks: NODE_NETWORK (bit 0) and
  /// NODE_UTREEXO_ARCHIVE (bit 13, `service_flags::UTREEXO_ARCHIVE`), as the
  /// utreexod archive nodes advertise. A NODE_NETWORK_LIMITED peer keeps
  /// only the last 288 blocks (BIP-0159).
  bool get servesUtreexoHistory =>
      supportsUtreexo && _has(0, 'NETWORK') && _has(13, 'UTREEXO_ARCHIVE');

  /// Bit [bit] by [name], or inside a hex part (`0x3000`, or master's full
  /// mask `0x3c0d`).
  bool _has(int bit, String name) => services.any((s) {
    if (s.toUpperCase() == name) return true;
    if (!s.startsWith('0x')) return false;
    final bits = BigInt.tryParse(s.substring(2), radix: 16);
    return bits != null && (bits >> bit) & BigInt.one == BigInt.one;
  });

  @override
  List<Object?> get props => [id, address, state];
}

/// Connected peers by direction and transport (`getpeerinfo`
/// `transport_protocol` is "V1" or "V2" upstream).
class PeerCounts {
  const PeerCounts(this.inbound, this.outbound, this.v1, this.v2);

  factory PeerCounts.of(List<Peer> ready) => PeerCounts(
    ready.where((p) => p.inbound).length,
    ready.where((p) => !p.inbound).length,
    ready.where((p) => p.transport.toUpperCase() == 'V1').length,
    ready.where((p) => p.transport.toUpperCase() == 'V2').length,
  );

  final int inbound;
  final int outbound;
  final int v1;
  final int v2;
  int get total => inbound + outbound;
}

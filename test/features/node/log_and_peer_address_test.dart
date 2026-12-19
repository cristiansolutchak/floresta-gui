import 'package:floresta_gui/features/node/domain/log_category.dart';
import 'package:floresta_gui/features/node/domain/peer.dart';
import 'package:floresta_gui/features/node/domain/peer_address.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('log categories', () {
    // Real v0.9.1 lines from a mainnet debug.log (2026-10-25).
    const lines = [
      '2026-10-25 16:28:37  INFO floresta_chain::pruned_utreexo::chain_state: New tip! height=940729',
      '2026-10-25 18:23:42  INFO floresta_wire::p2p_wire::node: Shutting down node...',
      '2026-10-25 18:23:41  INFO floresta_node::florestad: Stopping node...',
      '2026-10-25 18:23:41  WARN floresta_node::json_rpc::server: bad request',
      '2026-10-25 18:23:41  INFO floresta_electrum::electrum_protocol: client connected',
      '2026-10-25 18:23:41  INFO floresta_watch_only: loaded 2 descriptors',
      'a wrapped continuation line',
    ];

    test('each crate maps to its filter', () {
      final parsed = parseLogLines(lines);
      expect(parsed.map((l) => l.category), [
        LogCategory.sync,
        LogCategory.network,
        LogCategory.services,
        LogCategory.rpc,
        LogCategory.electrum,
        LogCategory.wallet,
        LogCategory.wallet, // continues the previous line
      ]);
    });

    test('time, level and message are split out', () {
      final l = parseLogLines([lines[3]]).single;
      expect(l.time, '18:23:41');
      expect(l.level, 'WARN');
      expect(l.isProblem, isTrue);
      expect(l.message, 'bad request');
    });

    test('lines in another format stay whole', () {
      final l = parseLogLines(['plain text']).single;
      expect(l.message, isNull);
      expect(l.category, LogCategory.services);
    });
  });

  // Regression: master and v0.10.0 print a short alias instead of the module
  // path (`ShortTargetFormatter`, bin/florestad/src/logger.rs), and every
  // line landed in Services. Where the message decides, it is upstream's own
  // string at v0.10.0.
  group('log categories with short targets (master, v0.10.0)', () {
    LogCategory of(String target, String message) => parseLogLines([
      '2026-11-22 19:59:17  INFO $target: $message',
    ]).single.category;

    final cases = <(String, String, LogCategory)>[
      (
        'chain',
        'New tip! hash=00ab height=940729 tx_count=3',
        LogCategory.sync,
      ),
      ('wire', 'Performing SwiftSync up to height 930000', LogCategory.sync),
      ('wire', 'Starting IBD, selecting the best chain', LogCategory.sync),
      ('wire', 'Downloading headers from peer=3 at height=1', LogCategory.sync),
      ('wire', 'Assuming chain with height=930000 tip=00ab', LogCategory.sync),
      ('wire', 'Downloading filters from height 445032', LogCategory.wallet),
      ('wire', 'Connected to peer 1.2.3.4:8333', LogCategory.network),
      ('mempool', 'anything', LogCategory.network),
      ('node', 'RPC server is running at 127.0.0.1:8332', LogCategory.rpc),
      ('node', 'RPC cookie file written to /data/.cookie', LogCategory.rpc),
      ('node', 'incorrect password attempt from 1.2.3.4', LogCategory.rpc),
      (
        'node',
        'Electrum Server is running at 127.0.0.1:50001',
        LogCategory.electrum,
      ),
      ('node', 'Loading watch-only wallet', LogCategory.wallet),
      ('node', 'rescan filter hits: []', LogCategory.wallet),
      ('node', 'Loading blockchain database', LogCategory.services),
      ('electrum', 'client connected', LogCategory.electrum),
      ('watch_only', 'loaded 2 descriptors', LogCategory.wallet),
      ('compact_filters', 'anything', LogCategory.wallet),
      ('node', 'Stopping node...', LogCategory.services),
    ];
    for (final (target, message, expected) in cases) {
      test(
        '$target: "$message" goes to ${expected.label}',
        () => expect(of(target, message), expected),
      );
    }

    test('every filter gets lines from a normal run', () {
      final seen = {for (final c in cases) c.$3};
      expect(seen, containsAll(LogCategory.values));
    });

    test('full paths from --debug still split the sync modules out', () {
      expect(
        of(
          'floresta_wire::p2p_wire::node::chain_selector_ctx',
          'got state Done',
        ),
        LogCategory.sync,
      );
      expect(
        of('floresta_wire::p2p_wire::node::peer_man', 'got a peer'),
        LogCategory.network,
      );
      expect(
        of('floresta_node::json_rpc::wallet', 'Descriptor pushed: …'),
        LogCategory.wallet,
      );
    });

    test('--debug timestamps with milliseconds are parsed', () {
      final l = parseLogLines([
        '2026-11-22 19:59:17.123 DEBUG floresta_chain::pruned_utreexo: x',
      ]).single;
      expect(l.time, '19:59:17');
      expect(l.level, 'DEBUG');
      expect(l.category, LogCategory.sync);
    });
  });

  group('splitPeerAddress', () {
    test('host and port of every accepted shape', () {
      expect(splitPeerAddress('91.98.226.36:8335', 8333), (
        host: '91.98.226.36',
        port: 8335,
      ));
      expect(splitPeerAddress('1.2.3.4', 8333), (host: '1.2.3.4', port: 8333));
      expect(splitPeerAddress('[2001:db8::1]:8335', 8333), (
        host: '2001:db8::1',
        port: 8335,
      ));
      expect(splitPeerAddress('2001:db8::1', 38333), (
        host: '2001:db8::1',
        port: 38333,
      ));
    });
  });

  group('validatePeerAddress (IP addresses only)', () {
    for (final ok in [
      '1.2.3.4:8333',
      '1.2.3.4',
      '[2001:db8::1]:8333',
      '2001:db8::1',
    ]) {
      test(
        'accepts $ok',
        () => expect(validatePeerAddress(ok).isRight(), isTrue),
      );
    }
    for (final bad in [
      '',
      'seed.example.com:8333',
      '1.2.3.4:0',
      '1.2.3.4:70000',
      '1.2.3:8333',
      '[2001:db8::1]:x',
    ]) {
      test(
        'refuses "$bad"',
        () => expect(validatePeerAddress(bad).isLeft(), isTrue),
      );
    }

    // florestad resolves host names since c7d906de (v0.10.0): the limit is
    // this app's, and the message must not blame Floresta (2026-12-19).
    test('a host name is refused as this app\'s limit', () {
      final reason = validatePeerAddress(
        'seed.example.com:8333',
      ).getLeft().toNullable();
      expect(reason, contains('This app accepts IP addresses only'));
      expect(reason, isNot(contains('Floresta')));
    });
  });

  group('Peer.kindLabel', () {
    Peer peer(String kind) => Peer(
      id: 1,
      address: '1.2.3.4:8333',
      userAgent: '',
      inbound: false,
      kind: kind,
      state: 'Ready',
      transport: 'V2',
      initialHeight: 0,
      services: const [],
    );
    for (final (kind, label) in [
      // florestad v0.10.0: Bitcoin Core's names.
      ('outbound-full-relay', 'Full relay'),
      ('block-relay-only', 'Block relay'),
      ('addr-fetch', 'Address fetch'),
      ('manual', 'Manual'),
      ('feeler', 'Feeler'),
      // v0.9.1.
      ('regular', 'Regular'),
      ('', ''),
    ]) {
      test('"$kind" reads "$label"', () => expect(peer(kind).kindLabel, label));
    }
  });
}

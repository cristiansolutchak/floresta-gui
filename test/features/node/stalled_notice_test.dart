import 'package:floresta_gui/app/theme/app_theme.dart';
import 'package:floresta_gui/features/node/data/rpc_models.dart';
import 'package:floresta_gui/features/node/domain/node_process_state.dart';
import 'package:floresta_gui/features/node/domain/node_readiness.dart';
import 'package:floresta_gui/features/node/domain/node_status.dart';
import 'package:floresta_gui/features/node/domain/peer.dart';
import 'package:floresta_gui/features/node/presentation/overview_page.dart';
import 'package:floresta_gui/features/node/presentation/sync_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'node_rpc_test.dart' show blockchainInfoJson;

Peer _peer(String address, List<String> services) => Peer(
  id: 0,
  address: address,
  userAgent: '',
  inbound: false,
  kind: 'regular',
  state: 'Ready',
  transport: 'V2',
  initialHeight: 979728,
  services: services,
);

// A tester's mainnet node (2026-12-11): validated 977 983 after ten days
// off, the network at 979 728, and only NETWORK_LIMITED Utreexo peers.
final _limited = [
  _peer('209.50.50.67:8333', ['WITNESS', 'NETWORK_LIMITED', '0x1000']),
  _peer('5.22.219.246:8333', ['WITNESS', 'NETWORK_LIMITED', '0x3000']),
  _peer('1.2.3.4:8333', ['NETWORK', 'WITNESS']),
];

Future<void> _pump(WidgetTester tester, NodeStatus status) => tester.pumpWidget(
  MaterialApp(
    theme: AppTheme.light(),
    home: Scaffold(
      body: StalledNotice(
        status: status,
        readiness: const NodeReadiness(
          ReadinessStage.validatingBlocks,
          peerTip: 979728,
          snapshotHeight: 939969,
          stalledFor: Duration(minutes: 12),
        ),
        idle: const Duration(minutes: 12),
      ),
    ),
  ),
);

NodeStatus _status(List<Peer> peers) => NodeStatus(
  process: ProcessRunning(9, DateTime(2026)),
  api: ApiReachability.reachable,
  chain: RpcModels.blockchainInfo(
    blockchainInfoJson(
      chain: 'bitcoin',
      blocks: 977983,
      headers: 979728,
      ibd: true,
    ),
  ),
  peers: peers,
);

void main() {
  testWidgets('far behind with no archive peer, the notice says what helps', (
    tester,
  ) async {
    await _pump(tester, _status(_limited));
    expect(
      find.textContaining('about 1,745 blocks behind the network'),
      findsOneWidget,
    );
    expect(find.textContaining('it has 0 of the 2 it wants'), findsOneWidget);
    expect(find.textContaining('Peers → Add Peer'), findsOneWidget);
    expect(
      find.textContaining('Restarting the node does not help'),
      findsOneWidget,
    );
  });

  testWidgets('with two archive peers it falls back to the general text', (
    tester,
  ) async {
    await _pump(
      tester,
      _status([
        ..._limited,
        _peer('45.77.242.77:8333', ['NETWORK', 'WITNESS', '0x3000']),
        _peer('91.98.226.36:8335', ['NETWORK', 'WITNESS', '0x3000']),
      ]),
    );
    expect(find.textContaining('blocks behind the network'), findsNothing);
    expect(find.textContaining('It has peers'), findsOneWidget);
  });

  test('the Sync row names archive peers only when they are needed', () {
    expect(
      utreexoPeersText(connected: 2, useful: 0, needArchive: true),
      '2 connected, 0 archive (it wants 2; blocks this old need archive '
      'peers)',
    );
    expect(
      utreexoPeersText(connected: 3, useful: 1, needArchive: false),
      '3 connected, 1 known to serve proofs (it wants 2)',
    );
  });
}

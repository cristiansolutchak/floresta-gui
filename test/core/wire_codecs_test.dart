import 'dart:convert';

import 'package:floresta_desktop/core/errors/failure.dart';
import 'package:floresta_desktop/core/logging/log_buffer.dart';
import 'package:floresta_desktop/features/installation/domain/floresta_version.dart';
import 'package:floresta_desktop/features/installation/domain/installation.dart';
import 'package:floresta_desktop/features/node/data/swift_sync_hints.dart';
import 'package:floresta_desktop/features/node/domain/node_process_state.dart';
import 'package:floresta_desktop/features/node/domain/preflight.dart';
import 'package:floresta_desktop/features/node/domain/swift_sync.dart';
import 'package:floresta_desktop/features/node/domain/utreexo_peer.dart';
import 'package:floresta_desktop/features/wallet/domain/wallet_sync_ports.dart';
import 'package:flutter_test/flutter_test.dart';

/// Through real JSON text, as the server API sends it.
Map<String, Object?> wire(Map<String, Object?> j) =>
    jsonDecode(jsonEncode(j)) as Map<String, Object?>;

void main() {
  final at = DateTime.utc(2026, 11, 17, 12, 30).toLocal();

  test('every process state survives the wire', () {
    for (final s in <NodeProcessState>[
      const ProcessIdle(),
      const ProcessStarting(),
      ProcessRunning(42, at),
      ProcessAdopted(43, at),
      const ProcessStopping(44),
      const ProcessStopped(0),
      const ProcessStopped(null),
      const ProcessCrashed(101, ['panic', 'last line']),
      const ProcessFailedToStart('no such file'),
    ]) {
      expect(NodeProcessState.fromJson(wire(s.toJson())), s, reason: '$s');
    }
  });

  test('log lines, Swift Sync progress and preflight facts', () {
    final line = LogLine(at, LogSource.stderr, 'WARN something');
    expect(LogLine.fromJson(wire(line.toJson())), line);
    const swift = SwiftSyncProgress(
      phase: SwiftSyncPhase.running,
      processed: 98000,
      stopHeight: 320000,
      workers: 10,
    );
    expect(SwiftSyncProgress.fromJson(wire(swift.toJson())), swift);
    const skipped = SwiftSyncProgress(
      phase: SwiftSyncPhase.skipped,
      reason: 'hints stop beyond AssumeValid',
    );
    expect(SwiftSyncProgress.fromJson(wire(skipped.toJson())), skipped);
    const facts = PreflightFacts(
      rpcPort: 38332,
      rpcPortFree: true,
      electrumPort: 60001,
      electrumPortFree: false,
      dataDir: '/data/floresta/signet',
      dataDirWritable: null,
      freeBytes: 123456789,
      looksLikeBitcoinCore: false,
    );
    expect(PreflightFacts.fromJson(wire(facts.toJson())), facts);
    const disk = DiskUsage(dataDir: '/data', usedBytes: 5, freeBytes: null);
    expect(DiskUsage.fromJson(wire(disk.toJson())), disk);
  });

  test('installation, hints, peer probes and wallet data', () {
    const install = FlorestaInstallation(
      executablePath: '/usr/local/bin/florestad',
      source: ExecutableSource.configured,
      version: FlorestaVersion(0, 9, 0, commitsSinceTag: 3, commit: 'abc1234'),
      swiftSync: true,
      upstreamRef: 'master@3a47993595d1d865fb6bea6bce5e9818b5a6bd7e',
    );
    expect(FlorestaInstallation.fromJson(wire(install.toJson())), install);

    for (final o in <HintsOutcome>[
      const HintsReady(320000, downloaded: true),
      const HintsNotUsed(),
      const HintsExistingChain(),
    ]) {
      final back = hintsOutcomeFromJson(wire(hintsOutcomeToJson(o)));
      expect(hintsOutcomeToJson(back), hintsOutcomeToJson(o));
    }

    const probe = PeerProbe(
      protocolVersion: 70016,
      services: 1 << 24,
      userAgent: '/utreexod:0.6.0/',
      height: 973000,
    );
    expect(PeerProbe.fromJson(wire(probe.toJson())), probe);
    expect(
      PeerProbe.fromJson(wire(const PeerProbe.failed('timeout').toJson())),
      const PeerProbe.failed('timeout'),
    );

    const data = WalletSyncData(
      statuses: {'sh1': 'st1', 'sh2': null},
      histories: {
        'sh1': ['tx1', 'tx2'],
      },
      transactions: {
        'tx1': StoredTx(rawHex: '0200', height: 10, verifiedBlockHash: 'bh'),
        'tx2': StoredTx(rawHex: '0201', height: 0),
      },
      tip: (height: 10, hash: 'bh'),
    );
    expect(WalletSyncData.fromJson(wire(data.toJson())), data);
    expect(
      () => WalletSyncData.fromJson({'schemaVersion': 9}),
      throwsFormatException,
    );
  });

  test('a failure keeps the words the user sees', () {
    const f = ProcessStateFailure('The node is already running.');
    final back = RemoteFailure.fromJson(wire(failureToJson(f)));
    expect(back.title, f.title);
    expect(back.message, f.message);
    expect(back.recovery, f.recovery);
  });
}

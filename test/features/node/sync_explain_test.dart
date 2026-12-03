import 'package:floresta_gui/features/node/domain/swift_sync.dart';
import 'package:floresta_gui/features/node/domain/sync_progress.dart';
import 'package:floresta_gui/features/node/presentation/sync_page.dart';
import 'package:flutter_test/flutter_test.dart';

SyncProgress _at(SyncStep step, {SwiftSyncProgress? swift}) => SyncProgress(
  step: step,
  fraction: 0.5,
  currentHeight: 100,
  headerHeight: 200,
  targetHeight: 200,
  behind: 100,
  tipIsEstimate: false,
  tipKnown: true,
  swiftSync: swift,
);

void main() {
  group('explainPhase ("What is happening?" on Sync)', () {
    test('without the node API it says it cannot tell', () {
      final e = explainPhase(null, stalled: false);
      expect(e.now, contains('cannot tell'));
      expect(e.next, contains('Start the node'));
    });

    test('each phase explains now, why and next differently', () {
      final texts = {
        for (final s in SyncStep.values) explainPhase(_at(s), stalled: false),
      };
      expect(texts, hasLength(SyncStep.values.length));
      expect(
        explainPhase(_at(SyncStep.headers), stalled: false).next,
        contains('verifies the blocks'),
      );
      expect(
        explainPhase(_at(SyncStep.blocks), stalled: false).now,
        contains('Utreexo proof'),
      );
      expect(
        explainPhase(_at(SyncStep.live), stalled: false).now,
        startsWith('Following the tip'),
      );
    });

    test('Swift Sync is explained as Swift Sync, not as proofs', () {
      final e = explainPhase(
        _at(SyncStep.blocks, swift: const SwiftSyncProgress(processed: 10)),
        stalled: false,
      );
      expect(e.now, contains('Swift Sync'));
      expect(e.next, contains('Utreexo proofs take over'));
    });

    test('a stall points to Peers and Logs instead of the phase', () {
      final e = explainPhase(_at(SyncStep.blocks), stalled: true);
      expect(e.now, contains('have not changed'));
      expect(e.next, contains('Peers and Logs'));
    });
  });
}

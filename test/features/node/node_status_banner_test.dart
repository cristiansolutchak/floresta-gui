import 'package:floresta_gui/features/node/domain/node_process_state.dart';
import 'package:floresta_gui/features/node/domain/node_readiness.dart';
import 'package:floresta_gui/features/node/domain/node_status.dart';
import 'package:floresta_gui/features/node/domain/swift_sync.dart';
import 'package:floresta_gui/features/node/presentation/node_status_banner.dart';
import 'package:floresta_gui/features/node/presentation/status_labels.dart';
import 'package:floresta_gui/shared/widgets/common.dart';
import 'package:flutter_test/flutter_test.dart';

String _message(
  String label, {
  NodeStatus status = const NodeStatus(process: ProcessIdle()),
  bool existing = false,
  bool stopsNodeOnExit = true,
}) => bannerMessage(
  short: (label: label, caption: null, tone: Tone.neutral),
  readiness: const NodeReadiness(ReadinessStage.stopped),
  status: status,
  useExistingNode: existing,
  rpcPort: 8332,
  stopsNodeOnExit: stopsNodeOnExit,
);

void main() {
  group('bannerHeadline', () {
    test('says the state in plain words, not an all-caps code', () {
      expect(bannerHeadline('Syncing'), 'Your node is synchronizing');
      expect(bannerHeadline('Synced'), 'Your node is synchronized');
      expect(bannerHeadline('Stalled'), 'Sync needs attention');
      expect(bannerHeadline('Stopped'), 'Your node is stopped');
      expect(bannerHeadline('Error'), 'Your node stopped unexpectedly');
    });

    test('every state the banner can show has its own headline', () {
      const labels = [
        'Syncing',
        'Synced',
        'Behind',
        'Stalled',
        'Stopped',
        'Starting',
        'Stopping',
        'Preparing',
        'Port in use',
        'Wrong network',
        'Error',
      ];
      final headlines = {for (final l in labels) bannerHeadline(l)};
      expect(headlines, hasLength(labels.length));
      for (final l in labels) {
        expect(bannerHeadline(l), isNot(l));
      }
    });

    test('an unknown label is shown as it is', () {
      expect(bannerHeadline('Something new'), 'Something new');
    });
  });

  group('bannerMessage (Overview and Sync share it)', () {
    test('"leave it running in the background" only while syncing', () {
      const background = 'leave it running in the background';
      expect(_message('Syncing'), contains(background));
      for (final other in [
        'Synced',
        'Stopped',
        'Starting',
        'Stopping',
        'Error',
        'Stalled',
      ]) {
        expect(_message(other), isNot(contains(background)), reason: other);
      }
    });

    test('a stopped node elsewhere is not asked to start here', () {
      expect(_message('Stopped'), contains('Start it'));
      final elsewhere = _message('Stopped', existing: true);
      expect(elsewhere, contains('127.0.0.1:8332'));
      expect(elsewhere, contains('where it runs'));
    });

    test('an error carries the exit detail once', () {
      final m = _message(
        'Error',
        status: const NodeStatus(process: ProcessCrashed(101, [])),
      );
      expect(m, contains('Exit code 101'));
      expect(m, contains('Check the logs'));
    });

    test('labels and captions are the ones StatusLabels gives', () {
      const status = NodeStatus(process: ProcessIdle());
      expect(
        StatusLabels.short(
          const NodeReadiness(ReadinessStage.stopped),
          status,
        ).label,
        'Stopped',
      );
    });
  });

  group('a stop in progress', () {
    // florestad keeps answering RPC while it shuts down, so the node still
    // looks reachable and syncing; the label must say Stopping anyway.
    const stopping = NodeStatus(
      process: ProcessStopping(42),
      api: ApiReachability.reachable,
    );

    test('wins over the readiness of the last RPC answer', () {
      for (final stage in [
        ReadinessStage.swiftSyncing,
        ReadinessStage.validatingBlocks,
        ReadinessStage.ready,
      ]) {
        final short = StatusLabels.short(NodeReadiness(stage), stopping);
        expect(short.label, 'Stopping', reason: '$stage');
        expect(StatusLabels.isActive(short), isTrue);
      }
    });

    test('the banner says so and promises no background syncing', () {
      final message = _message('Stopping', status: stopping);
      expect(message, contains('shutting down'));
      expect(message, isNot(contains('background')));
      expect(bannerHeadline('Stopping'), 'Your node is stopping');
    });
  });

  group('stop and restart confirmations', () {
    final running = NodeStatus(
      process: ProcessRunning(42, DateTime(2026, 12, 3)),
    );

    test('outside Swift Sync, progress is kept', () {
      expect(stopMessage(running), contains('Sync progress is kept'));
      expect(restartMessage(running), isNot(contains('Swift Sync')));
    });

    test('during Swift Sync, they say the work is lost (upstream keeps it in '
        'memory only)', () {
      final swift = running.copyWith(
        swiftSync: const SwiftSyncProgress(
          phase: SwiftSyncPhase.running,
          processed: 45000,
          stopHeight: 900000,
        ),
      );
      final stop = stopMessage(swift);
      expect(stop, isNot(contains('is kept and resumes')));
      expect(stop, contains('45,000 blocks'));
      expect(stop, contains('block 0'));
      expect(restartMessage(swift), contains('starts again from block 0'));
    });

    test('a finished Swift Sync is kept like any other progress', () {
      final done = running.copyWith(
        swiftSync: const SwiftSyncProgress(phase: SwiftSyncPhase.finished),
      );
      expect(stopMessage(done), contains('Sync progress is kept'));
    });
  });

  // Closing the last window quits the desktop app, and quitting stops the
  // node it runs: the Syncing banner, right above the progress bar, says so
  // instead of suggesting the sync goes on in the background.
  group('Syncing banner and closing the app', () {
    const keepOpen = 'Keep this window open';
    final running = NodeStatus(
      process: ProcessRunning(42, DateTime(2026, 12, 19)),
    );

    test('with a node this app runs, closing the window stops it', () {
      final message = _message('Syncing', status: running);
      expect(message, contains(keepOpen));
      expect(message, contains('closing it or quitting stops the node'));
      expect(message, contains('sync resumes where it stopped'));
      expect(message, isNot(contains('background')));
    });

    test('a node adopted from an earlier session is stopped the same way', () {
      final adopted = NodeStatus(
        process: ProcessAdopted(321, DateTime(2026, 12, 19)),
      );
      expect(_message('Syncing', status: adopted), contains(keepOpen));
    });

    test('during Swift Sync, it says Swift Sync starts again from block 0', () {
      final swift = running.copyWith(
        swiftSync: const SwiftSyncProgress(phase: SwiftSyncPhase.running),
      );
      final message = _message('Syncing', status: swift);
      expect(message, contains(keepOpen));
      expect(message, contains('Swift Sync starts again from block 0'));
      expect(message, isNot(contains('resumes where it stopped')));
    });

    test('the web build keeps the server node running: no warning', () {
      final message = _message(
        'Syncing',
        status: running,
        stopsNodeOnExit: false,
      );
      expect(message, isNot(contains(keepOpen)));
      expect(message, contains('leave it running in the background'));
    });

    test('a node outside this app keeps running: no warning', () {
      // Idle process, as for a node someone else started.
      expect(_message('Syncing'), isNot(contains(keepOpen)));
      expect(_message('Syncing', existing: true), isNot(contains(keepOpen)));
    });

    test('only the Syncing banner carries the warning', () {
      for (final other in ['Synced', 'Stalled', 'Starting', 'Stopping']) {
        expect(
          _message(other, status: running),
          isNot(contains(keepOpen)),
          reason: other,
        );
      }
    });
  });
}

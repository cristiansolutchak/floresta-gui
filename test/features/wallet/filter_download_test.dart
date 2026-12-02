import 'package:floresta_gui/core/errors/failure.dart';
import 'package:floresta_gui/core/providers.dart';
import 'package:floresta_gui/core/storage/shared_preferences_store.dart';
import 'package:floresta_gui/features/node/domain/node_process_state.dart';
import 'package:floresta_gui/features/node/domain/node_readiness.dart';
import 'package:floresta_gui/features/node/presentation/node_controller.dart';
import 'package:floresta_gui/features/wallet/domain/filter_download.dart';
import 'package:floresta_gui/features/wallet/presentation/filter_download_controller.dart';
import 'package:floresta_gui/features/wallet/presentation/wallet_controller.dart';
import 'package:floresta_gui/features/wallet/presentation/wallet_rescan_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fakes.dart';

/// florestad 3a47993 output (`running_ctx.rs`, `download_filters`), as seen
/// in a user's mainnet `debug.log` (2026-11-22).
String _line(int h) =>
    '2026-11-22 19:59:17  INFO wire: Downloading filters from height $h';

class _CountingWalletRepository extends FakeWalletRepository {
  int rescans = 0;

  @override
  Future<Either<Failure, Unit>> rescan({int? fromHeight}) async {
    rescans++;
    return const Right(unit);
  }
}

void main() {
  group('FilterDownload from florestad output (3a47993)', () {
    FilterDownload feed(List<String> lines) =>
        lines.fold(const FilterDownload(), (d, l) => d.next(l));

    test('keeps the first and the latest batch', () {
      final d = feed([_line(445032), _line(445532), _line(446032)]);
      expect(d, const FilterDownload(firstHeight: 445032, lastHeight: 446032));
    });

    test('ignores other lines', () {
      final d = feed([
        '2026-11-22 19:12:12  INFO node: rescan filter hits: []',
        '2026-11-21 20:06:24  INFO node: Loaded compact filters store at '
            'height 0',
      ]);
      expect(d, const FilterDownload());
    });
  });

  group('FilterDownloadStatus', () {
    const downloading = FilterDownloadStatus(
      observable: true,
      progress: FilterDownload(firstHeight: 445032, lastHeight: 711075),
      chainHeight: 977118,
    );

    test('is downloading until the last batch reaches the tip', () {
      expect(downloading.downloading, isTrue);
      expect(downloading.caughtUp, isFalse);
      expect(downloading.fraction, closeTo(0.5, 0.001));
    });

    test('is caught up once the last batch covers the tip', () {
      const done = FilterDownloadStatus(
        observable: true,
        progress: FilterDownload(firstHeight: 445032, lastHeight: 976618),
        chainHeight: 977118,
      );
      expect(done.caughtUp, isTrue);
      expect(done.downloading, isFalse);
    });

    test('is never downloading when the app cannot see the output', () {
      const adopted = FilterDownloadStatus(
        progress: FilterDownload(firstHeight: 1, lastHeight: 2),
        chainHeight: 977118,
      );
      expect(adopted.downloading, isFalse);
    });
  });

  group('filterWait', () {
    const synced = Duration(minutes: 5);

    test('waits while the filters download', () {
      const s = FilterDownloadStatus(
        observable: true,
        progress: FilterDownload(firstHeight: 445032, lastHeight: 500000),
        chainHeight: 977118,
      );
      expect(filterWait(s, syncedFor: synced), FilterWait.downloading);
      // However long it takes: the filters are still coming.
      expect(
        filterWait(s, syncedFor: const Duration(hours: 6)),
        FilterWait.downloading,
      );
    });

    test('waits for a download that has not started, up to an hour', () {
      // The case in the report: synced at 19:12, first filter at 19:59.
      const s = FilterDownloadStatus(observable: true, chainHeight: 977118);
      expect(filterWait(s, syncedFor: synced), FilterWait.notStarted);
      expect(
        filterWait(s, syncedFor: const Duration(minutes: 47)),
        FilterWait.notStarted,
      );
      expect(filterWait(s, syncedFor: noFilterLinesAfter), FilterWait.none);
    });

    test('does not wait once caught up, or when it cannot see', () {
      const caughtUp = FilterDownloadStatus(
        observable: true,
        progress: FilterDownload(firstHeight: 445032, lastHeight: 977117),
        chainHeight: 977118,
      );
      expect(filterWait(caughtUp, syncedFor: synced), FilterWait.none);
      const unseen = FilterDownloadStatus(chainHeight: 977118);
      expect(filterWait(unseen, syncedFor: Duration.zero), FilterWait.none);
    });
  });

  test('FilterDownloadController follows the node output', () async {
    final manager = FakeProcessManager();
    final container = ProviderContainer(
      overrides: [nodeProcessManagerProvider.overrideWithValue(manager)],
    );
    addTearDown(container.dispose);
    container.listen(filterDownloadProvider, (_, _) {});

    manager.emitLine(_line(445032));
    manager.emitLine(_line(445532));
    await pumpEventQueue();
    expect(
      container.read(filterDownloadProvider),
      const FilterDownload(firstHeight: 445032, lastHeight: 445532),
    );

    // A new start begins a new download.
    manager.emit(const ProcessStarting());
    await pumpEventQueue();
    expect(container.read(filterDownloadProvider), const FilterDownload());
  });

  group('owed rescans wait for the filters', () {
    late Duration now;
    late bool ready;
    late FilterDownloadStatus filters;
    late _CountingWalletRepository repo;
    late ProviderContainer container;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      now = Duration.zero;
      ready = true;
      filters = const FilterDownloadStatus();
      repo = _CountingWalletRepository();
      container = ProviderContainer(
        overrides: [
          preferencesStoreProvider.overrideWithValue(
            SharedPreferencesStore(prefs),
          ),
          walletRepositoryProvider.overrideWithValue(repo),
          rescanClockProvider.overrideWithValue(() => now),
          nodeReadinessProvider.overrideWith(
            (ref) => NodeReadiness(
              ready ? ReadinessStage.ready : ReadinessStage.validatingBlocks,
            ),
          ),
          filterDownloadStatusProvider.overrideWith((ref) => filters),
        ],
      );
      addTearDown(container.dispose);
    });

    void setFilters(FilterDownloadStatus s) {
      filters = s;
      container.invalidate(filterDownloadStatusProvider);
    }

    Future<void> tickAfter(Duration d) async {
      now += d;
      await container.read(walletRescanProvider.notifier).tick();
    }

    test('holds the rescan until the filters reach the tip', () async {
      setFilters(
        const FilterDownloadStatus(
          observable: true,
          progress: FilterDownload(firstHeight: 445032, lastHeight: 500000),
          chainHeight: 977118,
        ),
      );
      await container.read(walletRescanProvider.notifier).request();

      await tickAfter(Duration.zero);
      await tickAfter(const Duration(hours: 3));
      expect(repo.rescans, 0);
      expect(
        container.read(walletRescanProvider).filterWait,
        FilterWait.downloading,
      );

      setFilters(
        const FilterDownloadStatus(
          observable: true,
          progress: FilterDownload(firstHeight: 445032, lastHeight: 977117),
          chainHeight: 977118,
        ),
      );
      // The grace window starts once the filters are ready.
      await tickAfter(const Duration(seconds: 10));
      expect(repo.rescans, 0);
      await tickAfter(const Duration(seconds: 61));
      expect(repo.rescans, 1);
      expect(container.read(walletRescanProvider).owed, isFalse);
    });

    test('runs anyway after an hour with no filter download', () async {
      setFilters(
        const FilterDownloadStatus(observable: true, chainHeight: 977118),
      );
      await container.read(walletRescanProvider.notifier).request();

      await tickAfter(Duration.zero);
      await tickAfter(const Duration(minutes: 59));
      expect(repo.rescans, 0);
      expect(
        container.read(walletRescanProvider).filterWait,
        FilterWait.notStarted,
      );
      await tickAfter(const Duration(minutes: 1));
      await tickAfter(const Duration(seconds: 61));
      expect(repo.rescans, 1);
    });

    test('keeps the old behaviour when it cannot see the download', () async {
      await container.read(walletRescanProvider.notifier).request();
      await tickAfter(Duration.zero);
      await tickAfter(const Duration(seconds: 61));
      expect(repo.rescans, 1);
    });
  });
}

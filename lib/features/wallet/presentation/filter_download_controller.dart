import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../node/domain/node_process_state.dart';
import '../../node/presentation/node_controller.dart';
import '../../settings/presentation/settings_controller.dart';
import '../domain/filter_download.dart';

/// Follows the filter download in the output of the node this app started.
/// Reset on every start; an adopted or external node never reports it.
class FilterDownloadController extends Notifier<FilterDownload> {
  @override
  FilterDownload build() {
    final manager = ref.watch(nodeProcessManagerProvider);
    final lines = manager.logLines.listen((line) {
      final next = state.next(line.text);
      if (next != state) state = next;
    });
    final states = manager.states.listen((s) {
      if (s is ProcessStarting) state = const FilterDownload();
    });
    ref.onDispose(() {
      lines.cancel();
      states.cancel();
    });
    return const FilterDownload();
  }
}

final filterDownloadProvider =
    NotifierProvider<FilterDownloadController, FilterDownload>(
      FilterDownloadController.new,
    );

final filterDownloadStatusProvider = Provider<FilterDownloadStatus>((ref) {
  final process = ref.watch(nodeControllerProvider.select((s) => s.process));
  final filtersOn = !ref.watch(
    settingsControllerProvider.select((s) => s.disableCompactFilters),
  );
  return FilterDownloadStatus(
    // Only a process this app started has its output read; an adopted one
    // does not.
    observable: process is ProcessRunning && filtersOn,
    progress: ref.watch(filterDownloadProvider),
    chainHeight: ref.watch(
      nodeControllerProvider.select((s) => s.chain?.headerHeight),
    ),
  );
});

import 'dart:async';
import 'dart:io';

/// Windows error codes for a file or folder that another program has open:
/// ERROR_ACCESS_DENIED (5), ERROR_SHARING_VIOLATION (32) and
/// ERROR_LOCK_VIOLATION (33).
const windowsBusyErrorCodes = {5, 32, 33};

/// Whether [e] is Windows refusing to touch a file another program has open.
bool isWindowsBusy(FileSystemException e) =>
    windowsBusyErrorCodes.contains(e.osError?.errorCode);

/// Runs [operation] and, on Windows, retries it while the file is busy.
///
/// Windows refuses to rename or delete a file, or a folder holding one,
/// while another program has it open. Antivirus opens a new executable for
/// a moment after it is written or run. On a Windows PC with rc.1, the
/// florestad install stopped at its last step this way (2026-12-19). macOS
/// and Linux allow both, so there it never retries.
///
/// Waits 100 ms, doubling up to 1 s, for at most [patience], then rethrows
/// the last error. Also rethrows as soon as [cancelled] returns true.
Future<T> retryWhileBusy<T>(
  Future<T> Function() operation, {
  bool? windows,
  Duration patience = const Duration(seconds: 20),
  bool Function()? cancelled,
  Future<void> Function(Duration)? sleep,
  DateTime Function()? now,
}) async {
  final onWindows = windows ?? Platform.isWindows;
  final wait = sleep ?? (d) => Future<void>.delayed(d);
  final clock = now ?? DateTime.now;
  final deadline = clock().add(patience);
  const longest = Duration(seconds: 1);
  var delay = const Duration(milliseconds: 100);
  while (true) {
    try {
      return await operation();
    } on FileSystemException catch (e) {
      if (!onWindows || !isWindowsBusy(e)) rethrow;
      if ((cancelled?.call() ?? false) || !clock().isBefore(deadline)) {
        rethrow;
      }
      await wait(delay);
      delay = delay * 2 > longest ? longest : delay * 2;
    }
  }
}

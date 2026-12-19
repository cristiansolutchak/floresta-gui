import 'dart:io';

import 'package:floresta_gui/core/platform/busy_file_retry.dart';
import 'package:flutter_test/flutter_test.dart';

FileSystemException _windowsError(int code) =>
    FileSystemException('Rename failed', r'C:\x', OSError('busy', code));

void main() {
  // A clock that only moves when the retry waits.
  late DateTime clock;
  late List<Duration> waits;
  Future<void> sleep(Duration d) async {
    waits.add(d);
    clock = clock.add(d);
  }

  setUp(() {
    clock = DateTime.utc(2026, 12, 19);
    waits = [];
  });

  Future<T> retry<T>(
    Future<T> Function() op, {
    bool windows = true,
    bool Function()? cancelled,
  }) => retryWhileBusy(
    op,
    windows: windows,
    cancelled: cancelled,
    sleep: sleep,
    now: () => clock,
  );

  test('retries a file Windows reports busy until it is free', () async {
    for (final code in windowsBusyErrorCodes) {
      waits.clear();
      var calls = 0;
      final result = await retry(() async {
        if (++calls < 4) throw _windowsError(code);
        return 'moved';
      });
      expect(result, 'moved');
      expect(calls, 4);
      expect(waits, const [
        Duration(milliseconds: 100),
        Duration(milliseconds: 200),
        Duration(milliseconds: 400),
      ]);
    }
  });

  test('gives up after its patience with the last error', () async {
    var calls = 0;
    await expectLater(
      retry<void>(() async {
        calls++;
        throw _windowsError(32);
      }),
      throwsA(isA<FileSystemException>()),
    );
    expect(waits.every((w) => w <= const Duration(seconds: 1)), isTrue);
    expect(
      waits.fold(Duration.zero, (a, b) => a + b),
      greaterThanOrEqualTo(const Duration(seconds: 20)),
    );
    expect(calls, waits.length + 1);
  });

  test('stops as soon as the install is cancelled', () async {
    var calls = 0;
    await expectLater(
      retry<void>(() async {
        calls++;
        throw _windowsError(5);
      }, cancelled: () => calls >= 2),
      throwsA(isA<FileSystemException>()),
    );
    expect(calls, 2);
  });

  test('other errors, and other systems, fail at once', () async {
    var calls = 0;
    Future<void> notFound() async {
      calls++;
      throw _windowsError(2); // ERROR_FILE_NOT_FOUND
    }

    await expectLater(retry(notFound), throwsA(isA<FileSystemException>()));
    expect(calls, 1);

    calls = 0;
    await expectLater(
      retry<void>(() async {
        calls++;
        throw _windowsError(32);
      }, windows: false),
      throwsA(isA<FileSystemException>()),
    );
    expect(calls, 1);
    expect(waits, isEmpty);
  });
}

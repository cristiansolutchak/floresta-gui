import 'package:floresta_desktop/features/node/domain/node_ownership.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('NodeOwnership.isOurs', () {
    bool ours(String log, String dir) =>
        NodeOwnership.isOurs(logPath: log, dataDir: dir);

    test('a log in this user\'s data folder is ours', () {
      expect(ours('/home/a/.floresta/debug.log', '/home/a/.floresta'), isTrue);
      expect(
        ours('/home/a/.floresta/signet/debug.log', '/home/a/.floresta/signet'),
        isTrue,
      );
    });

    test('spelling differences do not matter', () {
      expect(ours('/home/a/.floresta/debug.log', '/home/a/.floresta/'), isTrue);
      expect(
        ours('/home/a//.floresta/./debug.log', '/home/a/.floresta'),
        isTrue,
      );
      expect(
        ours('/home/a/x/../.floresta/debug.log', '/home/a/.floresta'),
        isTrue,
      );
      expect(
        ours(r'C:\Users\a\.floresta\debug.log', r'C:\Users\a\.floresta'),
        isTrue,
      );
    });

    test('another account\'s node is not ours', () {
      // The reported case: two Debian accounts, each with ~/.floresta.
      expect(
        ours('/home/bob/.floresta/debug.log', '/home/alice/.floresta'),
        isFalse,
      );
    });

    test('another network or folder of the same user is not ours', () {
      expect(
        ours('/home/a/.floresta/debug.log', '/home/a/.floresta/signet'),
        isFalse,
      );
      expect(
        ours('/home/a/.floresta/signet/debug.log', '/home/a/.floresta'),
        isFalse,
      );
      expect(ours('/srv/floresta/debug.log', '/home/a/.floresta'), isFalse);
    });

    test('an empty path is never ours', () {
      expect(ours('', '/home/a/.floresta'), isFalse);
    });
  });

  test('folderOf drops the file name', () {
    expect(
      NodeOwnership.folderOf('/home/b/.floresta/debug.log'),
      '/home/b/.floresta',
    );
  });

  test('the message names the port and the other folder', () {
    final m = NodeOwnership.foreignMessage(
      dataDir: '/home/b/.floresta',
      port: 8332,
    );
    expect(m, contains('8332'));
    expect(m, contains('/home/b/.floresta'));
    expect(m, contains('does not use it'));
  });
}

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Texts the user reads must not describe Floresta by a version the app no
/// longer installs: the RC ships florestad v0.10.0, and screens that said
/// "Floresta 0.9.1 does not ..." were wrong or misleading (2026-12-19).
/// Doc comments may still cite the version a fact was checked against.
void main() {
  test('no user-facing text names Floresta 0.9.x', () {
    final stale = RegExp(r'\b0\.9\.\d\b');
    final offenders = <String>[];
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final code = lines[i].trimLeft();
        if (code.startsWith('//')) continue;
        // Only text inside string literals.
        for (final m in RegExp(r"'([^'\\]|\\.)*'").allMatches(code)) {
          if (stale.hasMatch(m.group(0)!)) {
            offenders.add('${file.path}:${i + 1}: ${code.trim()}');
          }
        }
      }
    }
    expect(offenders, isEmpty);
  });
}

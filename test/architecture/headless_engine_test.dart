import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The engine (domain, data, core, and the controllers and providers that
/// drive the node and the wallet) must not depend on Flutter, so the same
/// code can run in a headless server as well as in the app.
///
/// Engine files, by convention:
/// - everything under `lib/core`, `lib/server`, `lib/features/*/domain`
///   and `lib/features/*/data`;
/// - in `lib/features/*/presentation`, files named `*_controller.dart`,
///   `*_provider.dart` or `*_providers.dart`.
///
/// `lib/core/storage/shared_preferences_store.dart` is the desktop adapter
/// and the one allowed exception.
void main() {
  test('the engine imports nothing from Flutter', () {
    const flutterOnly = [
      'dart:ui',
      'package:flutter/',
      'package:flutter_riverpod/',
      'package:shared_preferences/',
      'package:flutter_svg/',
      'package:go_router/',
      'package:file_selector/',
    ];
    const adapter = 'lib/core/storage/shared_preferences_store.dart';

    bool isEngine(String path) {
      if (path == adapter) return false;
      if (path.startsWith('lib/core/') || path.startsWith('lib/server/')) {
        return true;
      }
      final parts = path.split('/');
      if (parts.length < 4 || parts[1] != 'features') return false;
      return switch (parts[3]) {
        'domain' || 'data' => true,
        'presentation' => RegExp(
          r'_(controller|providers?)\.dart$',
        ).hasMatch(path),
        _ => false,
      };
    }

    final roots = [
      for (final e in Directory('lib').listSync(recursive: true))
        if (e is File && e.path.endsWith('.dart') && isEngine(e.path)) e.path,
    ];
    expect(roots, isNotEmpty);

    final directive = RegExp(
      r"^(?:import|export)\s+'([^']+)'",
      multiLine: true,
    );
    final via = <String, String?>{};
    final pending = [for (final r in roots) (r, null as String?)];
    final problems = <String>[];
    while (pending.isNotEmpty) {
      final (file, parent) = pending.removeLast();
      if (via.containsKey(file)) continue;
      via[file] = parent;
      for (final m in directive.allMatches(File(file).readAsStringSync())) {
        final uri = m[1]!;
        if (flutterOnly.any(uri.startsWith)) {
          final chain = <String>[];
          for (String? f = file; f != null; f = via[f]) {
            chain.add(f);
          }
          problems.add('$uri\n    imported by ${chain.join('\n    <- ')}');
        } else if (uri.startsWith('package:floresta_desktop/')) {
          pending.add(('lib/${uri.substring(25)}', file));
        } else if (!uri.startsWith('package:') && !uri.startsWith('dart:')) {
          pending.add((
            File(file).parent.uri
                .resolve(uri)
                .toFilePath()
                .replaceFirst('${Directory.current.path}/', ''),
            file,
          ));
        }
      }
    }
    expect(problems, isEmpty, reason: problems.join('\n'));
  });
}

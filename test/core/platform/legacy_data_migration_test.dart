import 'dart:convert';
import 'dart:io';

import 'package:floresta_gui/core/platform/host_platform.dart';
import 'package:floresta_gui/core/platform/legacy_data_migration.dart';
import 'package:floresta_gui/core/storage/shared_preferences_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late Directory temp;
  late Directory oldRoot;
  late Directory newRoot;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('legacy-migration-');
    oldRoot = Directory('${temp.path}/old');
    newRoot = Directory('${temp.path}/support/new');
  });
  tearDown(() => temp.deleteSync(recursive: true));

  Future<SharedPreferencesStore> prefs([
    Map<String, Object> values = const {},
  ]) async {
    SharedPreferences.setMockInitialValues(values);
    return SharedPreferencesStore(await SharedPreferences.getInstance());
  }

  LegacyDataMigration migration(
    SharedPreferencesStore p, {
    Map<String, Object?> oldPrefs = const {},
  }) => LegacyDataMigration(
    legacy: LegacyLocations(dataRoot: oldRoot.path),
    newRoot: newRoot,
    preferences: p,
    readLegacyPreferences: () async => oldPrefs,
    os: HostOs.macos,
  );

  void writeOldInstall() {
    final bin = File('${oldRoot.path}/floresta/versions/0.9.0/florestad')
      ..createSync(recursive: true)
      ..writeAsStringSync('#!/bin/sh\n');
    Process.runSync('chmod', ['755', bin.path]);
    File('${oldRoot.path}/floresta/current.json').writeAsStringSync(
      jsonEncode({'version': '0.9.0', 'path': bin.path, 'sha256': 'ab'}),
    );
    File('${oldRoot.path}/wallet/bitcoin/a.json')
      ..createSync(recursive: true)
      ..writeAsStringSync('{}');
    File('${oldRoot.path}/updates/pkg.zip')
      ..createSync(recursive: true)
      ..writeAsStringSync('zip');
    File('${oldRoot.path}/floresta/.staging/x.part')
      ..createSync(recursive: true)
      ..writeAsStringSync('part');
  }

  test('copies the old folder, rewrites paths and keeps the old one', () async {
    writeOldInstall();
    final p = await prefs();
    final outcome = await migration(p).run();

    expect(outcome, LegacyMigrationOutcome.ran);
    final bin = File('${newRoot.path}/floresta/versions/0.9.0/florestad');
    expect(bin.existsSync(), isTrue);
    expect(bin.statSync().modeString(), 'rwxr-xr-x');
    final record =
        jsonDecode(
              File('${newRoot.path}/floresta/current.json').readAsStringSync(),
            )
            as Map<String, Object?>;
    expect(record['path'], bin.path);
    expect(File('${newRoot.path}/wallet/bitcoin/a.json').existsSync(), isTrue);
    expect(Directory('${newRoot.path}/updates').existsSync(), isFalse);
    expect(
      Directory('${newRoot.path}/floresta/.staging').existsSync(),
      isFalse,
    );
    expect(Directory('${newRoot.path}.migrating').existsSync(), isFalse);
    // The old data is never moved or deleted.
    expect(File('${oldRoot.path}/floresta/current.json').existsSync(), isTrue);
    expect(p.getBool(LegacyDataMigration.markerKey), isTrue);
  });

  test('leaves an existing new folder alone', () async {
    writeOldInstall();
    File('${newRoot.path}/mine.txt')
      ..createSync(recursive: true)
      ..writeAsStringSync('keep');
    final p = await prefs();
    await migration(p).run();

    expect(File('${newRoot.path}/mine.txt').readAsStringSync(), 'keep');
    expect(Directory('${newRoot.path}/floresta').existsSync(), isFalse);
  });

  test('imports only missing preferences the app owns', () async {
    final p = await prefs({'settings.network': 'signet'});
    await migration(
      p,
      oldPrefs: {
        'flutter.settings.network': 'bitcoin',
        'flutter.settings.onboardingComplete': true,
        'flutter.settings.rpcPort': 8332,
        'flutter.settings.executablePath':
            '${oldRoot.path}/floresta/versions/0.9.0/florestad',
        'flutter.settings.dataDir': '/Users/a/.floresta',
        'flutter.other.key': 'x',
        'NSWindow Frame main': '0 0 800 600',
      },
    ).run();

    expect(p.getString('settings.network'), 'signet');
    expect(p.getBool('settings.onboardingComplete'), isTrue);
    expect(p.getInt('settings.rpcPort'), 8332);
    expect(
      p.getString('settings.executablePath'),
      '${newRoot.path}/floresta/versions/0.9.0/florestad',
    );
    expect(p.getString('settings.dataDir'), '/Users/a/.floresta');
    expect(p.containsKey('other.key'), isFalse);
  });

  test('runs once: a later start imports nothing', () async {
    final p = await prefs({LegacyDataMigration.markerKey: true});
    final outcome = await migration(
      p,
      oldPrefs: {'flutter.settings.network': 'bitcoin'},
    ).run();

    expect(outcome, LegacyMigrationOutcome.alreadyDone);
    expect(p.containsKey('settings.network'), isFalse);
  });

  test('a failure is retried at the next start', () async {
    final p = await prefs();
    final outcome = await LegacyDataMigration(
      legacy: LegacyLocations(dataRoot: oldRoot.path),
      newRoot: newRoot,
      preferences: p,
      readLegacyPreferences: () async => throw const FileSystemException('x'),
      os: HostOs.macos,
    ).run();

    expect(outcome, LegacyMigrationOutcome.failed);
    expect(p.containsKey(LegacyDataMigration.markerKey), isFalse);
  });

  test('reads a Linux or Windows preferences file', () async {
    final file = File('${temp.path}/shared_preferences.json')
      ..writeAsStringSync(jsonEncode({'flutter.settings.network': 'bitcoin'}));
    expect(await LegacyDataMigration.readPreferencesFile(file.path), {
      'flutter.settings.network': 'bitcoin',
    });
    expect(
      await LegacyDataMigration.readPreferencesFile('${temp.path}/missing'),
      isEmpty,
    );
  });

  group('legacy locations', () {
    const mac = HostPlatform(HostOs.macos, CpuArch.arm64);
    const linux = HostPlatform(HostOs.linux, CpuArch.x64);
    const windows = HostPlatform(HostOs.windows, CpuArch.x64);

    test('match where the beta kept its files', () {
      final m = LegacyLocations.forPlatform(mac, {'HOME': '/Users/a'})!;
      expect(
        m.dataRoot,
        '/Users/a/Library/Application Support/'
        'io.github.cristiansolutchak.florestaDesktop',
      );
      expect(m.preferencesSuite, 'io.github.cristiansolutchak.florestaDesktop');

      final l = LegacyLocations.forPlatform(linux, {'HOME': '/home/a'})!;
      expect(l.dataRoot, '/home/a/.local/share/floresta-desktop');
      expect(
        l.preferencesFile,
        '/home/a/.local/share/io.github.cristiansolutchak.floresta_desktop/'
        'shared_preferences.json',
      );

      final w = LegacyLocations.forPlatform(windows, {
        'LOCALAPPDATA': r'C:\Users\a\AppData\Local',
        'APPDATA': r'C:\Users\a\AppData\Roaming',
      })!;
      expect(w.dataRoot, r'C:\Users\a\AppData\Local\floresta-desktop');
      expect(
        w.preferencesFile,
        r'C:\Users\a\AppData\Roaming\The Floresta Desktop contributors'
        r'\Floresta\shared_preferences.json',
      );
    });

    test('are skipped when tests isolate the data root', () {
      expect(
        LegacyLocations.forPlatform(mac, {
          'HOME': '/Users/a',
          'FLORESTA_GUI_DATA_ROOT': '/tmp/x',
        }),
        isNull,
      );
    });
  });
}

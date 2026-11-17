import 'dart:convert';
import 'dart:io';

import 'package:floresta_desktop/server/json_preferences_store.dart';
import 'package:floresta_desktop/server/pinned_preferences_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('prefs_'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('the JSON store keeps types and survives a reopen', () async {
    final file = File('${dir.path}/app/preferences.json');
    final store = await JsonPreferencesStore.open(file);
    expect(await store.setBool('b', true), isTrue);
    expect(await store.setInt('i', 7), isTrue);
    expect(await store.setString('s', 'x'), isTrue);
    expect(await store.remove('s'), isTrue);
    final again = await JsonPreferencesStore.open(file);
    expect(again.getBool('b'), isTrue);
    expect(again.getInt('i'), 7);
    expect(again.getString('s'), isNull);
    expect(again.getBool('i'), isNull, reason: 'types are not coerced');
    expect(jsonDecode(file.readAsStringSync()), {'b': true, 'i': 7});
  });

  test('pinned keys keep the server value whatever is written', () async {
    final inner = await JsonPreferencesStore.open(File('${dir.path}/p.json'));
    final store = PinnedPreferencesStore(inner, {
      'settings.executablePath': '/opt/florestad',
      'settings.useExistingNode': false,
    });
    expect(await store.setString('settings.executablePath', '/bin/sh'), isTrue);
    expect(await store.setBool('settings.useExistingNode', true), isTrue);
    expect(await store.remove('settings.executablePath'), isTrue);
    expect(store.getString('settings.executablePath'), '/opt/florestad');
    expect(store.getBool('settings.useExistingNode'), isFalse);
    expect(inner.containsKey('settings.executablePath'), isFalse);
    await store.setInt('settings.rpcPort', 9000);
    expect(store.getInt('settings.rpcPort'), 9000);
  });
}

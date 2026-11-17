import 'package:floresta_desktop/core/remote/server_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('request URIs carry no part of the page address', () {
    final client = AppServerClient(Uri.parse('http://127.0.0.1:8098/?#/node'));
    addTearDown(client.close);
    expect(
      client.webSocketUri('/api/events').toString(),
      'ws://127.0.0.1:8098/api/events',
    );
    expect(
      client.uri('/api/electrum', {'port': '50001'}).toString(),
      'http://127.0.0.1:8098/api/electrum?port=50001',
    );
  });

  test('https pages use wss', () {
    final client = AppServerClient(Uri.parse('https://umbrel.local/#/'));
    addTearDown(client.close);
    expect(
      client.webSocketUri('/api/events').toString(),
      'wss://umbrel.local/api/events',
    );
  });
}

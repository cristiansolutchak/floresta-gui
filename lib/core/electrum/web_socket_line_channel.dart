import 'dart:async';

import 'package:web_socket_channel/web_socket_channel.dart';

import '../remote/server_api.dart';
import '../remote/server_client.dart';
import 'electrum_channel.dart';
import 'electrum_transport.dart';

/// Electrum through the app's server (the web build): one WebSocket per
/// connection, one message per JSON line. The server reaches florestad's
/// Electrum port on its own loopback; [host] is ignored.
ElectrumConnector webSocketElectrumConnector(AppServerClient server) =>
    (host, port, timeout) async {
      final channel = WebSocketChannel.connect(
        server.webSocketUri(ServerApi.electrum, {'port': '$port'}),
      );
      try {
        await channel.ready.timeout(timeout);
      } on TimeoutException {
        rethrow;
      } on Object catch (e) {
        throw ElectrumConnectionException('connect', '$e');
      }
      return _WebSocketLineChannel(channel);
    };

class _WebSocketLineChannel implements LineChannel {
  _WebSocketLineChannel(this._channel);

  final WebSocketChannel _channel;

  @override
  Stream<String> get lines => _channel.stream.map((m) => '$m');

  @override
  void send(String line) => _channel.sink.add(line);

  @override
  Future<void> close() => _channel.sink.close();
}

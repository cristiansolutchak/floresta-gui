import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'electrum_channel.dart';
import 'electrum_transport.dart';

/// Electrum over plain TCP, as florestad serves it.
Future<LineChannel> connectSocket(
  String host,
  int port,
  Duration timeout,
) async {
  try {
    return _SocketLineChannel(
      await Socket.connect(host, port, timeout: timeout),
    );
  } on SocketException catch (e) {
    throw ElectrumConnectionException('connect', e.message);
  }
}

class _SocketLineChannel implements LineChannel {
  _SocketLineChannel(this._socket);

  final Socket _socket;

  @override
  Stream<String> get lines => _socket
      .cast<List<int>>()
      .transform(const Utf8Decoder(allowMalformed: true))
      .transform(const LineSplitter());

  @override
  void send(String line) => _socket.write('$line\n');

  @override
  Future<void> close() async => _socket.destroy();
}

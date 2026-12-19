import 'dart:async';

/// A connection that carries Electrum's newline-delimited JSON: TCP on the
/// desktop, a WebSocket to the app's server in the browser.
abstract interface class LineChannel {
  /// Lines received, without their newline. Ends when the connection does.
  Stream<String> get lines;

  /// Sends one line; the channel adds the newline it needs.
  void send(String line);

  Future<void> close();
}

/// Opens a [LineChannel] to an Electrum server. Throws an
/// `ElectrumConnectionException` or a `TimeoutException` when it cannot.
typedef ElectrumConnector =
    Future<LineChannel> Function(String host, int port, Duration timeout);

import 'dart:async';
import 'dart:convert';

import 'package:fpdart/fpdart.dart';
import 'package:http/http.dart' as http;
import 'package:web_socket_channel/web_socket_channel.dart';

import '../errors/failure.dart';
import 'server_api.dart';

/// Talks to the app's server (`bin/floresta_server.dart`) for the web
/// build: JSON requests, and one shared event stream that reconnects on its
/// own. Uses no `dart:io`, so it runs in a browser and in tests.
class AppServerClient {
  AppServerClient(this.base, {http.Client? client})
    : _http = client ?? http.Client();

  /// The server's origin, for example the page's own address.
  final Uri base;
  final http.Client _http;

  static const _timeout = Duration(seconds: 30);

  /// [path] on the server's origin. Built afresh, so nothing of the page's
  /// own address leaks in: an empty `#` fragment, harmless in HTTP, makes
  /// browsers refuse a WebSocket URL.
  Uri uri(String path, [Map<String, String>? query]) => Uri(
    scheme: base.scheme,
    host: base.host,
    port: base.hasPort ? base.port : null,
    path: path,
    queryParameters: query == null || query.isEmpty ? null : query,
  );

  /// `ws://` or `wss://` for [path], matching [base].
  Uri webSocketUri(String path, [Map<String, String>? query]) =>
      uri(path, query).replace(scheme: base.scheme == 'https' ? 'wss' : 'ws');

  Future<Map<String, Object?>> getJson(String path) async {
    final r = await _http.get(uri(path)).timeout(_timeout);
    return _decode(r);
  }

  Future<Map<String, Object?>> postJson(
    String path, [
    Object? body,
    Duration timeout = _timeout,
  ]) async {
    final r = await _http
        .post(
          uri(path),
          headers: const {'content-type': 'application/json'},
          body: jsonEncode(body ?? const {}),
        )
        .timeout(timeout);
    return _decode(r);
  }

  Future<Map<String, Object?>> putJson(String path, Object? body) async {
    final r = await _http
        .put(
          uri(path),
          headers: const {'content-type': 'application/json'},
          body: jsonEncode(body),
        )
        .timeout(_timeout);
    return _decode(r);
  }

  /// A server answer of the form `{"value": …}` or `{"failure": …}`.
  Future<Either<Failure, T>> call<T>(
    Future<Map<String, Object?>> request,
    T Function(Object? value) decode,
  ) async {
    try {
      final body = await request;
      if (body['failure'] case final Map<String, Object?> f) {
        return Left(RemoteFailure.fromJson(f));
      }
      return Right(decode(body['value']));
    } on Object catch (e) {
      return Left(unreachable(e));
    }
  }

  static Failure unreachable(Object e) => RemoteFailure(
    title: 'Cannot reach the server',
    message: 'The app could not talk to its server ($e).',
    recovery: 'Check that the app is running, then reload the page.',
  );

  Map<String, Object?> _decode(http.Response r) {
    final body = r.body.isEmpty
        ? const <String, Object?>{}
        : jsonDecode(r.body);
    if (body is! Map<String, Object?>) {
      throw FormatException('unexpected answer (HTTP ${r.statusCode})');
    }
    if (r.statusCode >= 500 && body['failure'] == null) {
      throw FormatException('${body['error'] ?? 'HTTP ${r.statusCode}'}');
    }
    return body;
  }

  StreamController<Map<String, Object?>>? _events;
  WebSocketChannel? _channel;
  bool _closed = false;

  /// Node events from the server ([ServerApi.events]). The first event of
  /// every connection is a snapshot; after a drop it reconnects with backoff.
  Stream<Map<String, Object?>> get events {
    final existing = _events;
    if (existing != null) return existing.stream;
    final c = _events = StreamController<Map<String, Object?>>.broadcast();
    unawaited(_connectEvents(c));
    return c.stream;
  }

  Future<void> _connectEvents(
    StreamController<Map<String, Object?>> out,
  ) async {
    var delay = const Duration(seconds: 1);
    while (!_closed) {
      try {
        final ch = _channel = WebSocketChannel.connect(
          webSocketUri(ServerApi.events),
        );
        await ch.ready;
        delay = const Duration(seconds: 1);
        await for (final m in ch.stream) {
          final decoded = jsonDecode('$m');
          if (decoded is Map<String, Object?>) out.add(decoded);
        }
      } on Object {
        // Reconnects below.
      }
      if (_closed) break;
      out.add(const {'type': 'disconnected'});
      await Future<void>.delayed(delay);
      if (delay < const Duration(seconds: 15)) delay *= 2;
    }
  }

  Future<void> close() async {
    _closed = true;
    await _channel?.sink.close();
    await _events?.close();
    _http.close();
  }
}

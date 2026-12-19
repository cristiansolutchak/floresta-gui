import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fpdart/fpdart.dart';
import 'package:riverpod/riverpod.dart';

import '../core/errors/failure.dart';
import '../core/platform/host_platform.dart';
import '../core/providers.dart';
import '../core/remote/server_api.dart';
import '../core/rpc/rpc_cookie.dart';
import '../features/installation/presentation/installation_providers.dart';
import '../features/node/data/p2p_version_probe.dart';
import '../features/node/data/swift_sync_hints.dart';
import '../features/node/data/utreexo_peer_finder.dart';
import '../features/node/domain/node_process_state.dart';
import '../features/node/domain/swift_sync.dart';
import '../features/node/domain/utreexo_peer.dart';
import '../features/node/presentation/node_controller.dart';
import '../features/settings/domain/bitcoin_network.dart';
import '../features/settings/domain/node_settings.dart';
import '../features/settings/presentation/settings_controller.dart';
import '../features/wallet/domain/wallet_sync_ports.dart';
import '../features/wallet/presentation/wallet_sync_controller.dart';
import 'json_preferences_store.dart';

/// The HTTP and WebSocket API that lets the web build run the same app
/// against this machine: the app's own native code does the work, through
/// the same providers as on the desktop.
///
/// The API speaks for the person who can reach it. It is meant to sit
/// behind a login (Umbrel's app proxy); it binds to loopback unless told
/// otherwise. florestad's RPC stays on loopback; this API forwards to it.
class FlorestaServer {
  FlorestaServer({
    required this.container,
    required this.preferences,
    required this.executablePath,
    this.pinned = const {},
    this.webRoot,
    this.hostLabel,
    HostPlatform? platform,
  }) : platform = platform ?? HostPlatform.current();

  /// The machine this server runs on, reported to the web build.
  final HostPlatform platform;

  /// What the machine is, when the packaging says so (`Umbrel`).
  final String? hostLabel;

  /// Settings the server holds to its own values (see
  /// `PinnedPreferencesStore`); the web app reads them like the others.
  final Map<String, Object> pinned;

  final ProviderContainer container;
  final JsonPreferencesStore preferences;

  /// The florestad this server runs, whatever the settings say.
  final String executablePath;

  /// The web build to serve, or null to serve the API only.
  final Directory? webRoot;

  HttpServer? _http;
  final _events = StreamController<Map<String, Object?>>.broadcast();
  final _subscriptions = <StreamSubscription<Object?>>[];
  Timer? _swiftTimer;
  SwiftSyncProgress _lastSwift = const SwiftSyncProgress();

  static const _maxBody = 1 << 20;

  NodeSettings get _settings => container.read(settingsControllerProvider);

  Future<int> start({required InternetAddress address, int port = 0}) async {
    final manager = container.read(nodeProcessManagerProvider);
    _subscriptions
      ..add(
        manager.states.listen(
          (s) =>
              _events.add({'type': ServerApi.eventState, 'state': s.toJson()}),
        ),
      )
      ..add(
        manager.logLines.listen(
          (l) => _events.add({'type': ServerApi.eventLog, 'line': l.toJson()}),
        ),
      );
    // Swift Sync progress changes with every block; a second is plenty.
    _swiftTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      final now = manager.swiftSync;
      if (now == _lastSwift) return;
      _lastSwift = now;
      _events.add({'type': ServerApi.eventSwiftSync, 'progress': now.toJson()});
    });
    final http = _http = await HttpServer.bind(address, port);
    http.listen((r) => unawaited(_handle(r)));
    return http.port;
  }

  Future<void> close() async {
    _swiftTimer?.cancel();
    for (final s in _subscriptions) {
      await s.cancel();
    }
    await _http?.close(force: true);
    await _events.close();
  }

  Future<void> _handle(HttpRequest req) async {
    try {
      final path = req.uri.path;
      if (path.startsWith('/api/')) {
        await _api(req, path);
      } else {
        await _static(req, path);
      }
    } on Object catch (e) {
      await _json(req, HttpStatus.internalServerError, {
        'failure': failureToJson(
          RemoteFailure(title: 'Server error', message: '$e'),
        ),
      });
    }
  }

  Future<void> _api(HttpRequest req, String path) async {
    final get = req.method == 'GET';
    final post = req.method == 'POST';
    final put = req.method == 'PUT';
    switch (path) {
      case ServerApi.prefs when get:
        return _json(req, 200, {...preferences.snapshot(), ...pinned});
      case ServerApi.prefs when post:
        return _setPreference(req);
      case ServerApi.rpc when post:
        return _forwardRpc(req);
      case ServerApi.electrum when get:
        return _electrumBridge(req);
      case ServerApi.events when get:
        return _eventStream(req);
      case ServerApi.process when get:
        return _json(req, 200, _processSnapshot());
      case ServerApi.processStart when post:
        return _startNode(req);
      case ServerApi.processStop when post:
        final stopped = await container.read(nodeProcessManagerProvider).stop();
        return _either(req, stopped, (_) => const {});
      case ServerApi.installation when get:
        final found = await container
            .read(installationRepositoryProvider)
            .detect(configuredPath: executablePath);
        return _either(req, found, (i) => i.toJson());
      case ServerApi.preflightGather when post:
        final facts = await container
            .read(preflightProbeProvider)
            .gather(_settings);
        return _json(req, 200, facts.toJson());
      case ServerApi.preflightRestrict when post:
        final ok = await container
            .read(preflightProbeProvider)
            .restrictDataDir(_settings);
        return _json(req, 200, {'ok': ok});
      case ServerApi.preflightDisk when post:
        final usage = await container
            .read(preflightProbeProvider)
            .diskUsage(_settings);
        return _json(req, 200, usage.toJson());
      case ServerApi.hintsPrepare when post:
        final outcome = await container
            .read(swiftSyncHintsProvider)
            .prepare(
              _settings,
              onProgress: (n) =>
                  _events.add({'type': ServerApi.eventHints, 'received': n}),
            );
        return _either(req, outcome, hintsOutcomeToJson);
      case ServerApi.peerProbe when post:
        return _probePeer(req);
      case ServerApi.resolveHost when post:
        return _resolve(req);
      case ServerApi.host when get:
        return _json(req, 200, {
          'platform': platform.toJson(),
          'host': hostLabel,
        });
    }
    if (path.startsWith('${ServerApi.walletStore}/') && (get || put)) {
      return _walletStore(req, path);
    }
    await _json(req, HttpStatus.notFound, {'error': 'not found'});
  }

  Map<String, Object?> _processSnapshot() {
    final manager = container.read(nodeProcessManagerProvider);
    final logs = manager.logs;
    return {
      'state': manager.state.toJson(),
      'swiftSync': manager.swiftSync.toJson(),
      'logs': [
        for (final l in logs.skip(logs.length > 500 ? logs.length - 500 : 0))
          l.toJson(),
      ],
    };
  }

  Future<void> _setPreference(HttpRequest req) async {
    final body = await _body(req);
    final key = body['key'];
    if (key is! String || key.isEmpty) {
      return _json(req, 400, {'error': 'key'});
    }
    final value = body['value'];
    final ok = switch (value) {
      null => await preferences.remove(key),
      final bool v => await preferences.setBool(key, v),
      final int v => await preferences.setInt(key, v),
      final String v => await preferences.setString(key, v),
      _ => false,
    };
    // The server's own controllers read settings too.
    container.invalidate(settingsControllerProvider);
    return _json(req, ok ? 200 : 400, {'ok': ok});
  }

  /// Starts the node with this server's executable and stored settings.
  Future<void> _startNode(HttpRequest req) async {
    final started = await container
        .read(nodeProcessManagerProvider)
        .start(executablePath: executablePath, settings: _settings);
    return _either(req, started, (_) => const {});
  }

  /// Forwards a JSON-RPC body to florestad on loopback, adding the cookie.
  Future<void> _forwardRpc(HttpRequest req) async {
    final body = await _rawBody(req);
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    try {
      final out = await client.postUrl(_settings.rpcEndpoint);
      out.headers.contentType = ContentType.json;
      // The browser holds no credentials; the node's cookie stays here.
      final env = container.read(environmentProvider);
      final auth = await cookieAuthorization(
        _settings.cookiePath(
          homeDir: env['HOME'] ?? env['USERPROFILE'],
          separator: Platform.pathSeparator,
        ),
      )();
      if (auth != null) out.headers.set(HttpHeaders.authorizationHeader, auth);
      out.add(body);
      final answer = await out.close().timeout(const Duration(seconds: 120));
      req.response.statusCode = answer.statusCode;
      req.response.headers.contentType = ContentType.json;
      await req.response.addStream(answer);
      await req.response.close();
    } on Object catch (e) {
      // What a client sees when nothing listens on the RPC port.
      await _json(req, HttpStatus.badGateway, {'error': '$e'});
    } finally {
      client.close(force: true);
    }
  }

  /// A WebSocket carrying Electrum's JSON lines to florestad's Electrum
  /// server on loopback. Only the networks' Electrum ports are reachable.
  Future<void> _electrumBridge(HttpRequest req) async {
    final port = int.tryParse(req.uri.queryParameters['port'] ?? '');
    final allowed = {for (final n in BitcoinNetwork.values) n.electrumPort};
    if (port == null || !allowed.contains(port)) {
      return _json(req, 400, {'error': 'port'});
    }
    final Socket tcp;
    try {
      tcp = await Socket.connect(
        InternetAddress.loopbackIPv4,
        port,
        timeout: const Duration(seconds: 5),
      );
    } on Object catch (e) {
      return _json(req, HttpStatus.badGateway, {'error': '$e'});
    }
    final ws = await WebSocketTransformer.upgrade(req);
    tcp
        .cast<List<int>>()
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .listen(ws.add, onDone: ws.close, onError: (_) => ws.close());
    ws.listen(
      (m) => tcp.write('$m\n'),
      onDone: tcp.destroy,
      onError: (_) => tcp.destroy(),
    );
  }

  /// Process states, log lines, Swift Sync progress and hints download
  /// progress, after a snapshot of the current ones.
  Future<void> _eventStream(HttpRequest req) async {
    final ws = await WebSocketTransformer.upgrade(req);
    ws.add(
      jsonEncode({'type': ServerApi.eventSnapshot, ..._processSnapshot()}),
    );
    final sub = _events.stream.listen((e) => ws.add(jsonEncode(e)));
    ws.listen(null, onDone: sub.cancel, onError: (_) => sub.cancel());
  }

  /// The P2P handshake the Utreexo peer finder runs, for public addresses
  /// only: this API must not become a way to reach the server's own network.
  Future<void> _probePeer(HttpRequest req) async {
    final body = await _body(req);
    final host = body['host'];
    final port = body['port'];
    final network = BitcoinNetwork.fromCliValue('${body['network']}');
    final ip = host is String ? InternetAddress.tryParse(host) : null;
    if (ip == null || port is! int || network == null || !_isPublic(ip)) {
      return _json(req, 400, {'error': 'public address and port required'});
    }
    final PeerProbe probe = await P2pVersionProbe().probe(
      host as String,
      port,
      network,
    );
    return _json(req, 200, probe.toJson());
  }

  /// DNS for the Utreexo seeds only.
  Future<void> _resolve(HttpRequest req) async {
    final body = await _body(req);
    final host = body['host'];
    final seeds = {
      for (final list in utreexoSeeds.values)
        for (final s in list) '$utreexoSeedFilter.$s',
    };
    if (host is! String || !seeds.contains(host)) {
      return _json(req, 400, {'error': 'unknown seed'});
    }
    return _json(req, 200, {'addresses': await resolveHost(host)});
  }

  Future<void> _walletStore(HttpRequest req, String path) async {
    final parts = path.substring(ServerApi.walletStore.length + 1).split('/');
    final network = parts.length == 2
        ? BitcoinNetwork.fromCliValue(parts[0])
        : null;
    if (network == null) return _json(req, 400, {'error': 'path'});
    final store = container.read(walletStoreFactoryProvider)(network);
    if (req.method == 'GET') {
      final loaded = await store.load(parts[1]);
      return _either(req, loaded, (d) => d.toJson());
    }
    final WalletSyncData data;
    try {
      data = WalletSyncData.fromJson(await _body(req));
    } on Object {
      return _json(req, 400, {'error': 'wallet data'});
    }
    final saved = await store.save(parts[1], data);
    return _either(req, saved, (_) => const {});
  }

  Future<void> _static(HttpRequest req, String path) async {
    final root = webRoot;
    if (root == null || req.method != 'GET') {
      return _json(req, HttpStatus.notFound, {'error': 'not found'});
    }
    final relative = path == '/' ? 'index.html' : path.substring(1);
    final segments = relative.split('/');
    if (segments.any((s) => s == '..' || s.startsWith('.'))) {
      return _json(req, HttpStatus.notFound, {'error': 'not found'});
    }
    var file = File('${root.path}/${segments.join('/')}');
    // A client-side route: the app itself decides what to show.
    if (!await file.exists()) file = File('${root.path}/index.html');
    final name = file.path.toLowerCase();
    req.response.headers.contentType = switch (name.split('.').last) {
      'html' => ContentType.html,
      'js' ||
      'mjs' => ContentType('application', 'javascript', charset: 'utf-8'),
      'json' => ContentType.json,
      'css' => ContentType('text', 'css', charset: 'utf-8'),
      'wasm' => ContentType('application', 'wasm'),
      'png' => ContentType('image', 'png'),
      'svg' => ContentType('image', 'svg+xml'),
      'ttf' || 'otf' => ContentType('font', name.split('.').last),
      _ => ContentType.binary,
    };
    // The entry points must never be stale after an update.
    if (name.endsWith('index.html') || name.endsWith('service_worker.js')) {
      req.response.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
    }
    await req.response.addStream(file.openRead());
    await req.response.close();
  }

  Future<void> _either<T>(
    HttpRequest req,
    Either<Failure, T> result,
    Object? Function(T) encode,
  ) => result.match(
    (f) => _json(req, 422, {'failure': failureToJson(f)}),
    (v) => _json(req, 200, {'value': encode(v)}),
  );

  Future<void> _json(HttpRequest req, int status, Object? body) async {
    req.response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..headers.set(HttpHeaders.cacheControlHeader, 'no-store')
      ..write(jsonEncode(body));
    await req.response.close();
  }

  Future<List<int>> _rawBody(HttpRequest req) async {
    final bytes = <int>[];
    await for (final chunk in req) {
      bytes.addAll(chunk);
      if (bytes.length > _maxBody) throw const FormatException('too large');
    }
    return bytes;
  }

  Future<Map<String, Object?>> _body(HttpRequest req) async {
    final raw = await _rawBody(req);
    if (raw.isEmpty) return const {};
    final decoded = jsonDecode(utf8.decode(raw));
    return decoded is Map<String, Object?> ? decoded : const {};
  }

  static bool _isPublic(InternetAddress ip) {
    if (ip.isLoopback || ip.isLinkLocal || ip.isMulticast) return false;
    final b = ip.rawAddress;
    if (ip.type == InternetAddressType.IPv4) {
      return !(b[0] == 10 ||
          b[0] == 0 ||
          (b[0] == 172 && b[1] >= 16 && b[1] <= 31) ||
          (b[0] == 192 && b[1] == 168) ||
          (b[0] == 100 && b[1] >= 64 && b[1] <= 127));
    }
    // fc00::/7 unique local.
    return (b[0] & 0xfe) != 0xfc;
  }
}

/// Keeps the node running while the app is installed: starts it once setup
/// is done, and again after an unexpected exit (at most [maxRestarts] an
/// hour). A stop the user asked for is respected.
class NodeKeeper {
  NodeKeeper(this.container, {this.maxRestarts = 5});

  final ProviderContainer container;
  final int maxRestarts;
  final _restarts = <DateTime>[];
  StreamSubscription<NodeProcessState>? _sub;

  Future<void> start() async {
    _sub = container.read(nodeProcessManagerProvider).states.listen((s) {
      if (s is ProcessCrashed) unawaited(_restartLater());
    });
    await _startIfReady();
  }

  Future<void> _startIfReady() async {
    if (!container.read(settingsControllerProvider).onboardingComplete) return;
    final node = container.read(nodeControllerProvider);
    if (!node.canStart) return;
    final result = await container
        .read(nodeControllerProvider.notifier)
        .start();
    if (result case Left(:final value)) {
      stderr.writeln('floresta-server: start failed: ${value.message}');
    }
  }

  Future<void> _restartLater() async {
    final now = DateTime.now();
    _restarts.removeWhere((t) => now.difference(t) > const Duration(hours: 1));
    if (_restarts.length >= maxRestarts) return;
    _restarts.add(now);
    await Future<void>.delayed(const Duration(seconds: 10));
    await _startIfReady();
  }

  Future<void> close() async => _sub?.cancel();
}

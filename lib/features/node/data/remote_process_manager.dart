import 'dart:async';

import 'package:fpdart/fpdart.dart';

import '../../../core/errors/failure.dart';
import '../../../core/logging/log_buffer.dart';
import '../../../core/remote/server_api.dart';
import '../../../core/remote/server_client.dart';
import '../../settings/domain/node_settings.dart';
import '../domain/node_process_manager.dart';
import '../domain/node_process_state.dart';
import '../domain/swift_sync.dart';

/// The florestad process the app's server supervises (the web build). The
/// server chooses the executable and the data folder; [start] only asks it
/// to start the node with the stored settings.
class RemoteNodeProcessManager implements NodeProcessManager {
  RemoteNodeProcessManager(this._server, {this.logCapacity = 2000}) {
    _sub = _server.events.listen(_onEvent);
  }

  final AppServerClient _server;
  final int logCapacity;
  late final StreamSubscription<Map<String, Object?>> _sub;

  NodeProcessState _state = const ProcessIdle();
  SwiftSyncProgress _swiftSync = const SwiftSyncProgress();
  final _logs = <LogLine>[];
  final _states = StreamController<NodeProcessState>.broadcast();
  final _lines = StreamController<LogLine>.broadcast();

  @override
  NodeProcessState get state => _state;
  @override
  Stream<NodeProcessState> get states => _states.stream;
  @override
  List<LogLine> get logs => List.unmodifiable(_logs);
  @override
  Stream<LogLine> get logLines => _lines.stream;
  @override
  SwiftSyncProgress get swiftSync => _swiftSync;

  void _onEvent(Map<String, Object?> e) {
    switch (e['type']) {
      case ServerApi.eventSnapshot:
        _logs
          ..clear()
          ..addAll([
            for (final l in (e['logs'] as List?) ?? const [])
              LogLine.fromJson((l as Map).cast<String, Object?>()),
          ]);
        _swiftSync = SwiftSyncProgress.fromJson(
          (e['swiftSync']! as Map).cast<String, Object?>(),
        );
        _setState(
          NodeProcessState.fromJson(
            (e['state']! as Map).cast<String, Object?>(),
          ),
        );
      case ServerApi.eventState:
        _setState(
          NodeProcessState.fromJson(
            (e['state']! as Map).cast<String, Object?>(),
          ),
        );
      case ServerApi.eventLog:
        final line = LogLine.fromJson(
          (e['line']! as Map).cast<String, Object?>(),
        );
        _logs.add(line);
        if (_logs.length > logCapacity) _logs.removeAt(0);
        if (!_lines.isClosed) _lines.add(line);
      case ServerApi.eventSwiftSync:
        _swiftSync = SwiftSyncProgress.fromJson(
          (e['progress']! as Map).cast<String, Object?>(),
        );
    }
  }

  void _setState(NodeProcessState s) {
    if (s == _state) return;
    _state = s;
    if (!_states.isClosed) _states.add(s);
  }

  @override
  Future<Either<Failure, Unit>> start({
    required String executablePath,
    required NodeSettings settings,
  }) => _server.call(_server.postJson(ServerApi.processStart), (_) => unit);

  @override
  Future<Either<Failure, Unit>> stop() => _server.call(
    // The server escalates after 30 s, 15 s and 5 s.
    _server.postJson(ServerApi.processStop, null, const Duration(seconds: 70)),
    (_) => unit,
  );

  /// The server keeps the node; there is nothing to take over here.
  @override
  Future<bool> reattach() async => false;

  @override
  Future<void> dispose() async {
    await _sub.cancel();
    await _states.close();
    await _lines.close();
  }
}

import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'api.dart';
import 'db.dart';

class SyncStatus {
  const SyncStatus({this.syncing = false, this.offline = false, this.message});
  final bool syncing, offline;
  final String? message;
}

/// Offline: changes wait in the outbox. Online: they upload automatically.
class SyncService {
  SyncService(this._db, this._api);
  final LeadsDb _db;
  final Api _api;

  final _status = StreamController<SyncStatus>.broadcast();
  Stream<SyncStatus> get status => _status.stream;
  void Function()? onSessionExpired;

  StreamSubscription<List<ConnectivityResult>>? _network;
  Timer? _retryTimer;
  Future<void>? _running;
  bool _stopped = true, _offline = true, _again = false, _needPull = false;
  int _failures = 0;

  Future<void> start() async {
    await _network?.cancel();
    _stopped = false;
    _offline = true;
    _network = Connectivity().onConnectivityChanged.listen(_onNetwork);
    _onNetwork(await Connectivity().checkConnectivity());
  }

  void _onNetwork(List<ConnectivityResult> result) {
    final wasOffline = _offline;
    _offline = result.every((r) => r == ConnectivityResult.none);
    _emit();
    if (wasOffline && !_offline) sync(pull: true);
  }

  void sync({bool pull = false}) {
    if (pull) _needPull = true;
    if (_stopped || _offline) return;
    if (_running != null) {
      _again = true;
      return;
    }
    _running = _run();
  }

  Future<void> _run() async {
    _retryTimer?.cancel();
    _emit(syncing: true);
    try {
      do {
        _again = false;
        await _push();
        if (_needPull && !_stopped) await _pull();
      } while (_again && !_stopped);
      _failures = 0;
      _emit();
    } on SessionExpired {
      onSessionExpired?.call();
    } on RetryLater {
      // 2, 4, 8 ... 60 seconds.
      final seconds = min(60, 2 << min(_failures++, 5));
      _emit(message: 'Server unreachable. Retrying in $seconds s');
      if (!_stopped) _retryTimer = Timer(Duration(seconds: seconds), sync);
    } catch (e) {
      _emit(message: 'Sync failed: $e');
    } finally {
      _running = null;
    }
  }

  Future<void> _push() async {
    while (!_stopped) {
      final op = await _db.nextOp();
      if (op == null) return;
      // Same opId on every retry, so the server applies it only once.
      final (status, body) = await _api.call('POST', '/sync', body: {
        'opId': op['op_id'],
        'type': op['type'],
        'leadId': op['lead_id'],
        'baseVersion': op['base_version'],
        'data': jsonDecode(op['payload'] as String),
      });
      if (status == 200) {
        await _db.completeOp(op, body['lead'] as Map<String, dynamic>?);
      } else if (status == 409) {
        await _db.overrule(op['lead_id'] as int, body['lead'] as Map<String, dynamic>);
      } else {
        await _db.failOp(op, '$status ${body['error']}');
      }
      _emit(syncing: true);
    }
  }

  Future<void> _pull() async {
    int? after = 0;
    while (after != null && !_stopped) {
      final body = await _api.retry(() async {
        final (status, body) = await _api.call('GET', '/leads?after=$after&limit=500');
        if (status != 200) throw RetryLater();
        return body;
      });
      await _db.savePage(body['leads'] as List<dynamic>);
      after = body['next'] as int?;
      _emit(syncing: true);
    }
    if (!_stopped) _needPull = false;
  }

  void _emit({bool syncing = false, String? message}) =>
      _status.add(SyncStatus(syncing: syncing, offline: _offline, message: message));

  Future<void> stop() async {
    _stopped = true;
    _retryTimer?.cancel();
    await _network?.cancel();
    await _running;
    _needPull = false;
    _failures = 0;
  }
}

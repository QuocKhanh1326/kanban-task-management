import 'dart:async';
import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/services/offline_sync_events.dart';
import 'pending_mutation_model.dart';
import 'mutation_queue_local_data_source.dart';

/// Một lượt gửi tại một thời điểm, dùng chung hợp đồng nhận lệnh với Repository.
class OfflineSyncWorker {
  final MutationQueueLocalDataSource queue;
  final Future<void> Function(PendingMutationModel) send;
  final Future<bool> Function() isConnected;
  final String? Function() accountId;
  final Future<void> Function(Future<bool> Function() sendPending)? reconcile;
  final Stream<bool>? connectivityChanges;
  final Stream<String?>? accountChanges;
  final Duration Function(int) retryDelay;

  final _errors = StreamController<String>.broadcast();
  Stream<String> get errors => _errors.stream;
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  Future<void>? _running;
  Timer? _retry;
  String? _recoveredAccount;
  bool _again = false;
  bool _disposed = false;
  bool _started = false;
  bool _active = true;
  int _retryAttempt = 0;

  void setActive(bool active) {
    _active = active;
    _retry?.cancel();
    if (active) {
      _retryAttempt = 0;
      unawaited(sync());
    }
  }

  OfflineSyncWorker({
    required this.queue,
    required this.send,
    required this.isConnected,
    required this.accountId,
    this.reconcile,
    this.connectivityChanges,
    this.accountChanges,
    Duration Function(int)? retryDelay,
  }) : retryDelay =
           retryDelay ??
           ((attempt) => Duration(
             seconds: min(120, 2 << attempt),
             milliseconds: Random().nextInt(500),
           ));

  void start() {
    if (_started || _disposed) return;
    _started = true;
    MutationQueueLocalDataSource.registerWorker(this, accountId);
    void request() {
      _retryAttempt = 0;
      _retry?.cancel();
      unawaited(sync());
    }

    _subscriptions.add(
      MutationQueueLocalDataSource.changes.stream.listen((id) {
        if (id == accountId()) request();
      }),
    );
    if (connectivityChanges != null) {
      _subscriptions.add(
        connectivityChanges!.listen((connected) {
          if (connected) request();
        }, onError: (Object _) {}),
      );
    }
    if (accountChanges != null) {
      _subscriptions.add(
        accountChanges!.listen((_) {
          // Không reset lệnh đang gửi khi chỉ làm mới token cùng tài khoản.
          request();
        }, onError: (Object _) {}),
      );
    }
    request();
  }

  Future<void> retryFailed() async {
    if (_disposed || accountId() == null) return;
    await AppDatabase.inAccount(queue.retryFailed);
    _retryAttempt = 0;
    await sync();
  }

  Future<void> sync() {
    if (_disposed) return Future.value();
    _again = true;
    return _running ??= _run().whenComplete(() {
      _running = null;
    });
  }

  /// Giao diện nhận lượt đối soát hiện hành, không chờ các lượt được nối thêm.
  Future<void> refresh() async {
    final account = accountId();
    if (_disposed || account == null) return;
    final completed = Completer<void>();
    final subscription = OfflineSyncEvents.completions.stream.listen((id) {
      if (id == account && accountId() == account && !completed.isCompleted) {
        completed.complete();
      }
    });
    try {
      await Future.any([_running ?? sync(), completed.future]);
    } finally {
      await subscription.cancel();
    }
  }

  Future<void> _run() async {
    do {
      _again = false;
      final account = accountId();
      if (account == null || _disposed) return;
      try {
        await AppDatabase.inAccount(() => _drain(account));
      } catch (_) {
        if (account == accountId() && !_disposed) _scheduleRetry();
      }
    } while (_again && !_disposed);
  }

  bool _current(String account) =>
      !_disposed && _active && account == accountId();

  Future<void> _drain(String account) async {
    if (!_current(account) || !await isConnected() || !_current(account)) {
      return;
    }
    if (_recoveredAccount != account) {
      await queue.resetSyncingToPending();
      _recoveredAccount = account;
      if ((await queue.getFailures()).isNotEmpty) {
        _errors.add(
          'Có thay đổi chưa đồng bộ được. Dữ liệu vẫn được giữ trên thiết bị.',
        );
      }
    }
    if (!await _sendPending(account)) return;
    var canContinue = true;
    if (reconcile != null) {
      await reconcile!(() async => canContinue = await _sendPending(account));
    }
    if (canContinue && _current(account)) {
      _retryAttempt = 0;
      OfflineSyncEvents.completions.add(account);
    }
  }

  Future<bool> _sendPending(String account) async {
    var progressed = false;
    do {
      progressed = false;
      PendingMutationModel? cursor;
      while (_current(account)) {
        final page = await queue.getPendingMutations(after: cursor);
        if (page.isEmpty || !_current(account)) break;
        cursor = page.last;
        for (final mutation in page) {
          if (!_current(account)) return false;
          try {
            final sent = await queue.dispatch(mutation, () async {
              if (!_current(account)) throw StateError('Phiên đã thay đổi.');
              await send(mutation);
              if (!_current(account)) throw StateError('Phiên đã thay đổi.');
              return true;
            }, fromWorker: true);
            if (sent == true) progressed = true;
          } catch (error) {
            if (!_current(account)) return false;
            if (error is AuthException ||
                (error is PostgrestException &&
                    [
                      'PGRST301',
                      'PGRST302',
                      'PGRST303',
                      '401',
                    ].contains(error.code))) {
              _errors.add(
                'Phiên đăng nhập chưa sẵn sàng. Các thay đổi vẫn được lưu trên thiết bị.',
              );
              _scheduleRetry();
              return false;
            }
            if (error is FormatException ||
                error is ArgumentError ||
                (error is PostgrestException &&
                    ((error.code ?? '').startsWith('22') ||
                        (error.code ?? '').startsWith('23') ||
                        (error.code ?? '').startsWith('42') ||
                        ['PGRST116', 'PGRST204'].contains(error.code)))) {
              final reason = error is FormatException
                  ? error.message
                  : 'Không thể đồng bộ thay đổi do quyền truy cập hoặc dữ liệu không còn hợp lệ.';
              if (await queue.failIfUnchanged(mutation, reason)) {
                _errors.add(reason);
                progressed = true;
              }
            } else {
              _scheduleRetry();
              return false;
            }
          }
        }
      }
    } while (progressed && _current(account));
    return _current(account);
  }

  void _scheduleRetry() {
    if (!_started || !_active || _disposed || _retryAttempt >= 3) return;
    _retry?.cancel();
    _retry = Timer(retryDelay(_retryAttempt++), () {
      unawaited(sync());
    });
  }

  Future<void> dispose() async {
    _disposed = true;
    MutationQueueLocalDataSource.unregisterWorker(this);
    _retry?.cancel();
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    await _running;
    await _errors.close();
  }
}

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/board/data/repositories/board_repository_impl.dart';
import '../features/board/data/sync/offline_sync_worker.dart';

/// Gắn vòng đời đồng bộ vào ứng dụng; không chạy bộ lập lịch nền của hệ điều hành.
class OfflineSyncScope extends StatefulWidget {
  final OfflineSyncWorker worker;
  final SupabaseClient client;
  final Widget child;
  final void Function(String, VoidCallback) onError;
  const OfflineSyncScope({
    super.key,
    required this.worker,
    required this.client,
    required this.child,
    required this.onError,
  });

  @override
  State<OfflineSyncScope> createState() => _OfflineSyncScopeState();
}

class _OfflineSyncScopeState extends State<OfflineSyncScope>
    with WidgetsBindingObserver {
  StreamSubscription<String>? _errors;
  StreamSubscription<AuthState>? _auth;
  RealtimeChannel? _channel;
  String? _account;
  String? _lastError;
  Timer? _realtimeRetry;
  int _realtimeAttempt = 0;
  int _generation = 0;
  Future<void> _retiring = Future<void>.value();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _bind();
  }

  void _bind() {
    final worker = widget.worker;
    final client = widget.client;
    _errors = worker.errors.listen((message) {
      if (!mounted ||
          !identical(widget.worker, worker) ||
          message == _lastError) {
        return;
      }
      _lastError = message;
      widget.onError(message, () {
        if (!mounted || !identical(widget.worker, worker)) return;
        _lastError = null;
        unawaited(worker.retryFailed());
      });
    });
    _auth = client.auth.onAuthStateChange.listen((state) {
      if (!mounted || !identical(widget.client, client)) return;
      _setRealtime(state.session?.user.id, force: _realtimeAttempt > 0);
    }, onError: (Object _) {});
    _setRealtime(widget.client.auth.currentUser?.id);
    widget.worker.start();
  }

  void _setRealtime(String? account, {bool force = false}) {
    if (!force && account == _account) return;
    _realtimeRetry?.cancel();
    if (account != _account) {
      BoardRepositoryImpl.clearMemoryCache();
      _realtimeAttempt = 0;
    }
    _account = account;
    _lastError = null;
    final generation = ++_generation;
    _retireChannel(widget.client);
    if (account == null) return;
    unawaited(_openRealtime(account, generation));
  }

  void _retireChannel(SupabaseClient client) {
    final channel = _channel;
    _channel = null;
    if (channel == null) return;
    _retiring = _retiring
        .then((_) async {
          await client.removeChannel(channel);
        })
        .catchError((Object _) {});
  }

  Future<void> _openRealtime(String account, int generation) async {
    await _retiring;
    if (!mounted || generation != _generation || account != _account) return;
    final channel = widget.client.channel('offline_sync:$account');
    _channel = channel;
    bool current() =>
        mounted &&
        generation == _generation &&
        identical(_channel, channel) &&
        _account == account;
    // Đăng ký theo schema để bảng chưa bật publication không làm hỏng cả kênh.
    const tables = {
      'boards',
      'board_members',
      'columns',
      'cards',
      'comments',
      'subtasks',
      'card_checklists',
      'labels',
      'card_labels',
      'card_assignees',
      'attachments',
      'activity_logs',
      'profiles',
    };
    channel.onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      callback: (payload) {
        if (current() && tables.contains(payload.table)) {
          unawaited(widget.worker.sync());
        }
      },
    );
    channel.onSystemEvents((payload) {
      if (current() && payload is Map && payload['status'] == 'ok') {
        _realtimeAttempt = 0;
        _realtimeRetry?.cancel();
        unawaited(widget.worker.sync());
      }
    });
    channel.subscribe((status, _) {
      if (current() &&
          (status == RealtimeSubscribeStatus.channelError ||
              status == RealtimeSubscribeStatus.timedOut) &&
          _realtimeAttempt < 3) {
        _realtimeRetry?.cancel();
        _realtimeRetry = Timer(Duration(seconds: 2 << _realtimeAttempt++), () {
          if (current()) {
            _setRealtime(account, force: true);
          }
        });
      }

      if (current() && status == RealtimeSubscribeStatus.subscribed) {
        unawaited(widget.worker.sync());
      }
    });
  }

  @override
  void didUpdateWidget(covariant OfflineSyncScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(oldWidget.worker, widget.worker) &&
        identical(oldWidget.client, widget.client)) {
      return;
    }
    _generation++;
    _realtimeRetry?.cancel();
    _errors?.cancel();
    _auth?.cancel();
    _retireChannel(oldWidget.client);
    _account = null;
    _realtimeAttempt = 0;
    _lastError = null;
    if (!identical(oldWidget.worker, widget.worker)) {
      unawaited(oldWidget.worker.dispose());
    }
    _bind();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _realtimeAttempt = 0;
      _setRealtime(widget.client.auth.currentUser?.id, force: true);
      widget.worker.setActive(true);
    }
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      widget.worker.setActive(false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _realtimeRetry?.cancel();
    _errors?.cancel();
    _auth?.cancel();
    _generation++;
    _retireChannel(widget.client);
    unawaited(widget.worker.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

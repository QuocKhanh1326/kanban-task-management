import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/widgets/app_snack_bar.dart';
import '../features/auth/presentation/bloc/auth_bloc.dart';
import '../features/auth/presentation/bloc/auth_state.dart';
import '../features/notification/presentation/bloc/notification_bloc.dart';
import '../features/notification/presentation/bloc/notification_event.dart';
import '../features/notification/data/services/push_notification_service.dart';
import '../features/notification/domain/repositories/notification_repository.dart';
import '../features/notification/presentation/notification_opener.dart';
import '../features/notification/presentation/screens/notification_screen.dart';
import 'navigation/app_navigation.dart';

// Giữ lượt bấm đến khi phiên và Navigator sẵn sàng; chỉ app quyết định route.
class NotificationPushScope extends StatefulWidget {
  final PushNotificationService service;
  final NotificationRepository repository;
  final Widget child;
  const NotificationPushScope({
    super.key,
    required this.service,
    required this.repository,
    required this.child,
  });
  @override
  State<NotificationPushScope> createState() => _NotificationPushScopeState();
}

class _NotificationPushScopeState extends State<NotificationPushScope>
    with WidgetsBindingObserver {
  Map<String, dynamic>? _pending;
  String? _account;
  bool _opening = false;
  bool _transportReady = false;
  int _sessionVersion = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.service.onNotificationTapCallback = _tap;
    _session(context.read<AuthBloc>().state);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_initializePush());
    });
  }

  Future<void> _initializePush() async {
    await widget.service.initialize();
    if (!mounted) return;
    _transportReady = true;
    _registerDevice();
  }

  void _registerDevice() {
    final account = _account;
    if (_transportReady && account != null) {
      unawaited(widget.service.registerDeviceToken(account));
    }
  }

  void _session(AuthState state) {
    if (state is AuthAuthenticated) {
      if (_account != state.user.id) _sessionVersion++;
      _account = state.user.id;
      _registerDevice();
      _schedule();
    } else if (state is AuthUnauthenticated && _account != null) {
      _sessionVersion++;
      final previous = _account!;
      _account = null;
      _pending = null;
      unawaited(widget.service.unregisterDeviceToken(previous));
    }
  }

  void _tap(Map<String, dynamic> data) {
    if (!mounted) return;
    _pending = Map<String, dynamic>.from(data);
    _schedule();
  }

  void _schedule() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_drain());
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> _drain() async {
    final account = _account;
    final sessionVersion = _sessionVersion;
    final data = _pending;
    final markReadOnly = data?['mark_read_only'] == true;
    final nav = appNavigatorKey.currentState;
    final navContext = appNavigatorKey.currentContext;
    if ((_opening && !markReadOnly) ||
        account == null ||
        data == null ||
        nav == null ||
        navContext == null) {
      return;
    }
    _pending = null;
    final id = (data['notification_id'] ?? data['id'])?.toString() ?? '';
    final recipient = (data['user_id'] ?? data['userId'])?.toString();
    if (id.isEmpty ||
        (recipient != null && recipient.isNotEmpty && recipient != account)) {
      return;
    }
    if (!markReadOnly) _opening = true;
    try {
      // Payload cũ có thể thiếu người nhận; xác minh bản ghi bằng phiên và RLS hiện hành.
      final lookup = await widget.repository.getNotificationById(id);
      if (!mounted ||
          _account != account ||
          sessionVersion != _sessionVersion ||
          !navContext.mounted) {
        return;
      }
      final notification = lookup.rightOrNull;
      if (notification == null) {
        showAppSnackBarOn(
          appScaffoldMessengerKey.currentState,
          lookup.leftOrNull!.message,
        );
        return;
      }
      if (notification.id != id || notification.userId != account) return;
      final result = await widget.repository.markAsRead(id);
      if (!mounted ||
          _account != account ||
          sessionVersion != _sessionVersion ||
          !navContext.mounted) {
        return;
      }
      if (result.isLeft) {
        showAppSnackBarOn(
          appScaffoldMessengerKey.currentState,
          result.leftOrNull!.message,
        );
        return;
      }
      navContext.read<NotificationBloc>().add(LoadNotifications(account));
      if (!mounted ||
          _account != account ||
          sessionVersion != _sessionVersion ||
          !navContext.mounted ||
          markReadOnly) {
        return;
      }
      if (notification.boardId.isEmpty) {
        await nav.push(
          MaterialPageRoute<void>(builder: (_) => const NotificationScreen()),
        );
      } else {
        await context.read<NotificationOpener>()(
          navContext,
          notification,
          isReply: data['is_reply_action'] == true,
        );
      }
    } finally {
      if (!markReadOnly) _opening = false;
      if (mounted && _pending != null) _schedule();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _account != null) {
      _registerDevice();
      _schedule();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.service.onNotificationTapCallback = null;
    unawaited(widget.service.dispose().catchError((Object _) {}));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => BlocListener<AuthBloc, AuthState>(
    listenWhen: (previous, current) =>
        previous is! AuthAuthenticated ||
        current is! AuthAuthenticated ||
        previous.user.id != current.user.id,
    listener: (_, state) => _session(state),
    child: widget.child,
  );
}

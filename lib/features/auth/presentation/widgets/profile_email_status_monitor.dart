import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/widgets/app_snack_bar.dart';
import '../bloc/auth_bloc.dart';
import '../bloc/auth_event.dart';
import '../bloc/auth_state.dart';

class ProfileEmailStatusMonitor extends StatefulWidget {
  const ProfileEmailStatusMonitor({
    super.key,
    required this.pendingAccountId,
    required this.child,
  });

  final String? pendingAccountId;
  final Widget child;

  @override
  State<ProfileEmailStatusMonitor> createState() =>
      _ProfileEmailStatusMonitorState();
}

class _ProfileEmailStatusMonitorState extends State<ProfileEmailStatusMonitor> {
  static const _interval = Duration(seconds: 5);
  late final AppLifecycleListener _lifecycle;
  Timer? _timer;
  bool _visible = false;
  late bool _foreground;

  @override
  void initState() {
    super.initState();
    final lifecycleState = WidgetsBinding.instance.lifecycleState;
    _foreground =
        lifecycleState == null || lifecycleState == AppLifecycleState.resumed;
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        final foreground = state == AppLifecycleState.resumed;
        if (_foreground == foreground) return;
        _foreground = foreground;
        _restart();
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = ModalRoute.isCurrentOf(context) != false;
    if (visible == _visible) return;
    _visible = visible;
    _restart();
  }

  @override
  void didUpdateWidget(covariant ProfileEmailStatusMonitor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.pendingAccountId != oldWidget.pendingAccountId) _restart();
  }

  void _restart() {
    _timer?.cancel();
    final accountId = widget.pendingAccountId;
    if (!_visible || !_foreground || accountId == null) return;

    final auth = context.read<AuthBloc>();
    auth.add(AuthEmailStatusCheckRequested(accountId));
    _timer = Timer.periodic(_interval, (_) {
      auth.add(AuthEmailStatusCheckRequested(accountId));
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => BlocListener<AuthBloc, AuthState>(
    listenWhen: (previous, current) =>
        _visible &&
        previous is AuthAuthenticated &&
        current is AuthAuthenticated &&
        previous.user.id == widget.pendingAccountId &&
        current.user.id == previous.user.id &&
        previous.user.email.trim().isEmpty &&
        current.user.email.trim().isNotEmpty &&
        !current.loggingOut,
    listener: (context, _) => showAppSnackBarOn(
      ScaffoldMessenger.maybeOf(context),
      'Đã liên kết email',
      kind: AppSnackBarKind.success,
    ),
    child: widget.child,
  );
}

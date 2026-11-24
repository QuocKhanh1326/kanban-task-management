import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/errors/failures.dart';
import '../core/widgets/app_snack_bar.dart';
import '../features/auth/presentation/bloc/auth_bloc.dart';
import '../features/auth/presentation/bloc/auth_event.dart';
import '../features/auth/presentation/bloc/auth_state.dart';
import '../features/auth/domain/entities/auth_session_change.dart';
import '../features/auth/domain/repositories/auth_repository.dart';
import '../features/auth/presentation/screens/login_screen.dart';
import '../features/auth/presentation/screens/reset_password_screen.dart';
import '../features/board/presentation/screens/dashboard_screen.dart';
import 'navigation/app_navigation.dart';
import 'board_invite_link_inbox.dart';
import 'board_invite_link_scope.dart';

// Cổng kiểm soát điều hướng phiên đăng nhập và lắng nghe sự kiện phục hồi
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  StreamSubscription<AuthSessionChange>? _authSubscription;
  String? _displayAccount;
  String? _emailLinkAccount;
  String? _openAccount;
  int _openAccountRevision = 0;

  AuthRepository get _repository => context.read<AuthBloc>().repository;

  @override
  void initState() {
    super.initState();
    final state = context.read<AuthBloc>().state;
    if (state is AuthAuthenticated) _displayAccount = state.user.id;
    _setupAuthListener();
  }

  void _setupAuthListener() {
    try {
      _authSubscription = _repository.sessionChanges.listen(
        (data) {
          if (!mounted) return;
          final event = data.type;
          if (event == AuthSessionChangeType.passwordRecovery) {
            appNavigatorKey.currentState?.push(
              MaterialPageRoute(builder: (_) => const ResetPasswordScreen()),
            );
          } else if (event == AuthSessionChangeType.emailLinked) {
            final accountId = data.accountId;
            final auth = context.read<AuthBloc>();
            final current = auth.state;
            if (accountId == null ||
                (current is AuthAuthenticated &&
                    (current.user.id != accountId || current.loggingOut))) {
              return;
            }
            _emailLinkAccount = accountId;
            if (current is AuthAuthenticated) _showLinkedEmail(current);
            auth.add(const AuthCheckRequested(keepProfileVisible: true));
          } else if (event == AuthSessionChangeType.facebookLinked) {
            final accountId = data.accountId;
            final current = context.read<AuthBloc>().state;
            if (current is AuthAuthenticated &&
                !current.loggingOut &&
                current.user.id == accountId) {
              _showAccountLinkResult(current.user.id, 'Đã liên kết Facebook');
            }
          } else if (event == AuthSessionChangeType.signedIn) {
            context.read<AuthBloc>().add(const AuthCheckRequested());
            final accountId = data.accountId;
            if (accountId != null && accountId.isNotEmpty) {
              if (_displayAccount != null && _displayAccount != accountId) {
                clearAppSnackBars(appScaffoldMessengerKey.currentState);
                appNavigatorKey.currentState?.popUntil(
                  (route) => route.isFirst,
                );
              }
              setState(() => _displayAccount = accountId);
            }
          } else if (event == AuthSessionChangeType.signedOut) {
            _emailLinkAccount = null;
            _openAccount = null;
            clearAppSnackBars(appScaffoldMessengerKey.currentState);
            setState(() => _displayAccount = null);
            appNavigatorKey.currentState?.popUntil((route) => route.isFirst);
            context.read<AuthBloc>().add(const AuthCheckRequested());
          }
        },
        onError: (Object error) {
          if (mounted && error is AuthFailure) {
            context.read<AuthBloc>().add(
              AuthSessionErrorReceived(error.message),
            );
          }
        },
      );
    } catch (_) {
      // Không chặn giao diện khi nguồn theo dõi phiên chưa sẵn sàng.
    }
  }

  void _showLinkedEmail(AuthAuthenticated state) {
    final accountId = state.user.id;
    if (_emailLinkAccount != accountId ||
        state.user.email.trim().isEmpty ||
        state.loggingOut) {
      return;
    }
    _emailLinkAccount = null;
    _showAccountLinkResult(accountId, 'Đã liên kết email');
  }

  void _showAccountLinkResult(String accountId, String message) {
    setState(() {
      _openAccount = accountId;
      _openAccountRevision++;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _displayAccount != accountId) return;
      appNavigatorKey.currentState?.popUntil((route) => route.isFirst);
      showAppSnackBarOn(
        appScaffoldMessengerKey.currentState,
        message,
        kind: AppSnackBarKind.success,
      );
    });
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<AuthBloc, AuthState>(
      listener: (context, state) {
        if (state is AuthAuthenticated) {
          if (_displayAccount != null && _displayAccount != state.user.id) {
            _emailLinkAccount = null;
            _openAccount = null;
            clearAppSnackBars(appScaffoldMessengerKey.currentState);
            appNavigatorKey.currentState?.popUntil((route) => route.isFirst);
          }
          _displayAccount = state.user.id;
          _showLinkedEmail(state);
        } else if (state is AuthUnauthenticated) {
          _emailLinkAccount = null;
          _openAccount = null;
          clearAppSnackBars(appScaffoldMessengerKey.currentState);
          _displayAccount = null;
          appNavigatorKey.currentState?.popUntil((route) => route.isFirst);
        }
      },
      child: BlocBuilder<AuthBloc, AuthState>(
        buildWhen: (previous, current) =>
            current is AuthAuthenticated ||
            current is AuthUnauthenticated ||
            current is AuthInitial,
        builder: (context, state) {
          if (state is AuthAuthenticated && state.user.id == _displayAccount) {
            // Đã xác thực thành công -> Điều hướng vào Dashboard chính
            final dashboard = DashboardScreen(
              key: ValueKey(state.user.id),
              currentUserId: state.user.id,
              openAccountRequest: _openAccount == state.user.id
                  ? _openAccountRevision
                  : null,
            );
            final inbox = context.read<BoardInviteLinkInbox?>();
            return inbox == null
                ? dashboard
                : BoardInviteLinkScope(
                    key: ValueKey(state.user.id),
                    inbox: inbox,
                    accountId: state.user.id,
                    child: dashboard,
                  );
          }

          // Mặc định hiển thị màn hình Đăng nhập
          return const LoginScreen();
        },
      ),
    );
  }
}

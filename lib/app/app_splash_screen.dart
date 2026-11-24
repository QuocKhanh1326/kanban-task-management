import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../features/auth/presentation/bloc/auth_bloc.dart';
import '../features/auth/presentation/bloc/auth_state.dart';
import '../features/splash/presentation/screens/splash_screen.dart';
import 'auth_gate.dart';

// Ghép màn hình khởi động với trạng thái phiên và màn hình đích của ứng dụng.
class AppSplashScreen extends StatelessWidget {
  final Duration totalDuration;

  const AppSplashScreen({
    super.key,
    this.totalDuration = SplashScreen.defaultDuration,
  });

  Future<void> _waitForAuth(BuildContext context) async {
    try {
      final authBloc = context.read<AuthBloc>();

      bool isResolved(AuthState state) {
        return state is AuthAuthenticated || state is AuthUnauthenticated;
      }

      if (isResolved(authBloc.state)) {
        return;
      }

      await authBloc.stream
          .firstWhere(isResolved)
          .timeout(const Duration(seconds: 4));
    } on TimeoutException {
      // AuthGate tiếp tục xử lý trạng thái xác thực.
    } catch (_) {
      // Không để lỗi kiểm tra phiên chặn splash vô thời hạn.
    }
  }

  @override
  Widget build(BuildContext context) {
    return SplashScreen(
      totalDuration: totalDuration,
      waitUntilReady: () => _waitForAuth(context),
      destinationBuilder: (_) => const AuthGate(),
    );
  }
}

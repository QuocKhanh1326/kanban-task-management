import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/foundation.dart';

import '../../../../core/errors/failures.dart';
import '../../domain/entities/user_profile.dart';
import '../../domain/repositories/auth_repository.dart';
import 'auth_event.dart';
import 'auth_state.dart';

// Một điểm tiếp nhận giữ đúng thứ tự yêu cầu giữa các loại sự kiện Auth.
class AuthBloc extends Bloc<AuthEvent, AuthState> {
  final AuthRepository repository;
  int _requestRevision = 0;
  bool _checkingEmail = false;

  AuthBloc({required this.repository}) : super(const AuthInitial()) {
    on<AuthEvent>(_onAuthEvent);
  }

  Future<void> _onAuthEvent(AuthEvent event, Emitter<AuthState> emit) async {
    final current = state;
    if (event is AuthEmailStatusCheckRequested) {
      await _checkEmailStatus(event.accountId, emit);
      return;
    }
    if (event is AuthResendVerificationRequested) {
      await _resendVerificationEmail(event.email, emit);
      return;
    }
    if (event is AuthSessionErrorReceived) {
      if (current is AuthUnauthenticated || current is AuthFailureState) {
        emit(AuthFailureState(event.message));
      }
      return;
    }
    if (event is AuthLogoutRequested &&
        current is AuthAuthenticated &&
        current.loggingOut) {
      return;
    }
    if (event is AuthProfileSaveRequested) {
      await _saveProfile(
        event.accountId,
        () => repository.updateProfile(
          accountId: event.accountId,
          fullName: event.fullName,
          bio: event.bio,
        ),
        emit,
      );
      return;
    }
    if (event is AuthAvatarSaveRequested) {
      await _saveProfile(
        event.accountId,
        () => repository.updateAvatar(
          accountId: event.accountId,
          bytes: event.bytes,
        ),
        emit,
      );
      return;
    }
    final revision = ++_requestRevision;
    Stopwatch? timing;
    assert(() {
      timing = Stopwatch()..start();
      return true;
    }());
    final keepVisible =
        event is AuthCheckRequested &&
        event.keepProfileVisible &&
        current is AuthAuthenticated &&
        !current.loggingOut;
    if (!keepVisible) {
      emit(
        event is AuthLogoutRequested && current is AuthAuthenticated
            ? AuthAuthenticated(current.user, loggingOut: true)
            : const AuthLoading(),
      );
    }
    final AuthState result;
    try {
      result = await _execute(event);
    } catch (error) {
      if (revision != _requestRevision || emit.isDone) return;
      emit(_failureState(event, error));
      return;
    } finally {
      assert(() {
        debugPrint(
          '[Đo tải] ${event.runtimeType}: ${timing!.elapsedMilliseconds} ms',
        );
        return true;
      }());
    }
    // Không hủy tác vụ SDK; chỉ kết quả của yêu cầu mới nhất được phát ra UI.
    if (revision == _requestRevision && !emit.isDone) emit(result);
  }

  Future<void> _checkEmailStatus(
    String accountId,
    Emitter<AuthState> emit,
  ) async {
    final current = state;
    if (_checkingEmail ||
        current is! AuthAuthenticated ||
        current.user.id != accountId ||
        current.user.email.trim().isNotEmpty ||
        current.profileSaving ||
        current.loggingOut ||
        repository.currentAccountId != accountId) {
      return;
    }

    final revision = _requestRevision;
    _checkingEmail = true;
    try {
      final profile = await repository.checkCurrentSession(
        onlyAfterEmailConfirmation: true,
      );
      if (revision == _requestRevision &&
          !emit.isDone &&
          profile != null &&
          profile.id == accountId &&
          profile.email.trim().isNotEmpty &&
          repository.currentAccountId == accountId) {
        emit(AuthAuthenticated(profile));
      }
    } catch (_) {
      // Khi mạng lỗi, giữ hồ sơ hiện tại để kiểm tra lại ở lượt sau.
    } finally {
      _checkingEmail = false;
    }
  }

  Future<void> _saveProfile(
    String accountId,
    Future<UserProfile> Function() save,
    Emitter<AuthState> emit,
  ) async {
    final current = state;
    if (current is! AuthAuthenticated ||
        current.user.id != accountId ||
        current.profileSaving ||
        current.loggingOut) {
      return;
    }

    final revision = ++_requestRevision;
    emit(AuthAuthenticated(current.user, profileSaving: true));
    final AuthAuthenticated result;
    try {
      final saved = await save();
      result = AuthAuthenticated(saved);
    } catch (error) {
      if (revision != _requestRevision || emit.isDone) return;
      emit(
        AuthAuthenticated(
          current.user,
          profileSaveError: error is Failure
              ? error.message
              : 'Không thể lưu hồ sơ. Vui lòng thử lại.',
        ),
      );
      return;
    }
    if (revision == _requestRevision && !emit.isDone) emit(result);
  }

  Future<void> _resendVerificationEmail(
    String email,
    Emitter<AuthState> emit,
  ) async {
    final current = state;
    if (current is AuthEmailVerificationRequired && current.resending) {
      return;
    }
    final revision = ++_requestRevision;
    emit(AuthEmailVerificationRequired(email, resending: true));
    try {
      await repository.resendVerificationEmail(email);
      if (revision != _requestRevision || emit.isDone) return;
      emit(
        AuthEmailVerificationRequired(
          email,
          infoMessage:
              'Đã gửi lại email xác minh. Vui lòng kiểm tra hộp thư đến hoặc thư rác.',
        ),
      );
    } catch (error) {
      if (revision != _requestRevision || emit.isDone) return;
      emit(
        AuthEmailVerificationRequired(
          email,
          errorMessage: error is Failure
              ? error.message
              : 'Không thể gửi lại email xác minh. Vui lòng thử lại.',
        ),
      );
    }
  }

  Future<AuthState> _execute(AuthEvent event) async {
    switch (event) {
      case AuthCheckRequested():
        return _userState(await repository.checkCurrentSession());
      case AuthLoginSubmitted():
        return AuthAuthenticated(
          await repository.login(email: event.email, password: event.password),
        );
      case AuthSignUpSubmitted():
        final result = await repository.register(
          email: event.email,
          password: event.password,
          fullName: event.fullName,
        );
        return result.requiresEmailVerification
            ? AuthEmailVerificationRequired(result.user.email)
            : AuthAuthenticated(result.user);
      case AuthForgotPasswordSubmitted():
        await repository.forgotPassword(event.email);
        return const AuthForgotPasswordSuccess();
      case AuthRecoveryOtpSubmitted():
        await repository.verifyRecoveryOtp(
          email: event.email,
          otp: event.otp,
        );
        return const AuthRecoveryOtpVerified();
      case AuthLogoutRequested():
        await repository.logout();
        return const AuthUnauthenticated();
      case AuthUpdatePasswordSubmitted():
        await repository.updatePassword(event.newPassword);
        return const AuthUpdatePasswordSuccess();
      case AuthGoogleSignInRequested():
        return _userState(await repository.signInWithGoogle());
      case AuthFacebookSignInRequested():
        return _userState(await repository.signInWithFacebook());
      case AuthAppleSignInRequested():
        return _userState(await repository.signInWithApple());
      default:
        throw ArgumentError('Sự kiện xác thực không được hỗ trợ.');
    }
  }

  AuthState _userState(UserProfile? user) => user == null
      // OAuth có thể đang chờ liên kết callback; giữ cách giải phóng trạng thái tải.
      ? const AuthUnauthenticated()
      : AuthAuthenticated(user);

  AuthState _failureState(AuthEvent event, Object error) {
    if (event is AuthCheckRequested || event is AuthLogoutRequested) {
      return const AuthUnauthenticated();
    }
    if (error is Failure) return AuthFailureState(error.message);
    return AuthFailureState(switch (event) {
      AuthSignUpSubmitted() => 'Lỗi đăng ký. Vui lòng thử lại.',
      AuthForgotPasswordSubmitted() => 'Lỗi gửi yêu cầu quên mật khẩu.',
      AuthRecoveryOtpSubmitted() =>
        'Mã xác nhận không đúng hoặc đã hết hạn. Vui lòng thử lại.',
      AuthUpdatePasswordSubmitted() => 'Lỗi cập nhật mật khẩu.',
      AuthGoogleSignInRequested() => 'Lỗi đăng nhập Google. Vui lòng thử lại.',
      AuthFacebookSignInRequested() =>
        'Lỗi đăng nhập Facebook. Vui lòng thử lại.',
      AuthAppleSignInRequested() => 'Lỗi đăng nhập Apple. Vui lòng thử lại.',
      _ => 'Lỗi không xác định. Vui lòng thử lại.',
    });
  }
}

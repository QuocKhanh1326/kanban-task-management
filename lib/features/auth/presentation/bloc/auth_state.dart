import '../../domain/entities/user_profile.dart';

// Các trạng thái phản hồi từ AuthBloc
abstract class AuthState {
  const AuthState();
}

// Trạng thái khởi tạo
class AuthInitial extends AuthState {
  const AuthInitial();
}

// Đang xử lý tác vụ xác thực
class AuthLoading extends AuthState {
  const AuthLoading();
}

// Đã xác thực thành công
class AuthAuthenticated extends AuthState {
  final UserProfile user;
  final bool profileSaving;
  final bool loggingOut;
  final String? profileSaveError;

  const AuthAuthenticated(
    this.user, {
    this.profileSaving = false,
    this.loggingOut = false,
    this.profileSaveError,
  });

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AuthAuthenticated &&
        other.user == user &&
        other.profileSaving == profileSaving &&
        other.loggingOut == loggingOut &&
        other.profileSaveError == profileSaveError;
  }

  @override
  int get hashCode =>
      Object.hash(user, profileSaving, profileSaveError, loggingOut);
}

// Chưa xác thực hoặc đã đăng xuất
class AuthUnauthenticated extends AuthState {
  const AuthUnauthenticated();
}

// Đã tạo tài khoản nhưng cần xác minh email trước khi có phiên đăng nhập
class AuthEmailVerificationRequired extends AuthState {
  final String email;
  final bool resending;
  final String? infoMessage;
  final String? errorMessage;

  const AuthEmailVerificationRequired(
    this.email, {
    this.resending = false,
    this.infoMessage,
    this.errorMessage,
  });

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AuthEmailVerificationRequired &&
        other.email == email &&
        other.resending == resending &&
        other.infoMessage == infoMessage &&
        other.errorMessage == errorMessage;
  }

  @override
  int get hashCode =>
      Object.hash(email, resending, infoMessage, errorMessage);
}

// Gửi yêu cầu quên mật khẩu thành công
class AuthForgotPasswordSuccess extends AuthState {
  const AuthForgotPasswordSuccess();
}

// Xác minh mã OTP khôi phục mật khẩu thành công
class AuthRecoveryOtpVerified extends AuthState {
  const AuthRecoveryOtpVerified();
}

// Cập nhật mật khẩu mới thành công
class AuthUpdatePasswordSuccess extends AuthState {
  const AuthUpdatePasswordSuccess();
}

// Xác thực thất bại kèm thông báo lỗi
class AuthFailureState extends AuthState {
  final String message;

  const AuthFailureState(this.message);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AuthFailureState && other.message == message;
  }

  @override
  int get hashCode => message.hashCode;
}

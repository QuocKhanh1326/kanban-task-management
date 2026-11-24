import 'dart:typed_data';

// Các sự kiện tương tác với AuthBloc
abstract class AuthEvent {
  const AuthEvent();
}

// Kiểm tra phiên đăng nhập khi khởi động ứng dụng
class AuthCheckRequested extends AuthEvent {
  const AuthCheckRequested({this.keepProfileVisible = false});

  final bool keepProfileVisible;
}

class AuthSessionErrorReceived extends AuthEvent {
  final String message;

  const AuthSessionErrorReceived(this.message);
}

class AuthEmailStatusCheckRequested extends AuthEvent {
  const AuthEmailStatusCheckRequested(this.accountId);

  final String accountId;
}

// Gửi yêu cầu đăng nhập bằng email và mật khẩu
class AuthLoginSubmitted extends AuthEvent {
  final String email;
  final String password;

  const AuthLoginSubmitted({required this.email, required this.password});
}

// Gửi yêu cầu đăng ký tài khoản mới
class AuthSignUpSubmitted extends AuthEvent {
  final String email;
  final String password;
  final String fullName;

  const AuthSignUpSubmitted({
    required this.email,
    required this.password,
    required this.fullName,
  });
}

// Yêu cầu gửi lại email xác minh đăng ký
class AuthResendVerificationRequested extends AuthEvent {
  final String email;

  const AuthResendVerificationRequested(this.email);
}

// Gửi yêu cầu quên mật khẩu
class AuthForgotPasswordSubmitted extends AuthEvent {
  final String email;

  const AuthForgotPasswordSubmitted(this.email);
}

// Xác minh mã OTP khôi phục mật khẩu ngay trong ứng dụng
class AuthRecoveryOtpSubmitted extends AuthEvent {
  final String email;
  final String otp;

  const AuthRecoveryOtpSubmitted({required this.email, required this.otp});
}

// Gửi yêu cầu đăng xuất khỏi hệ thống
class AuthLogoutRequested extends AuthEvent {
  const AuthLogoutRequested();
}

class AuthProfileSaveRequested extends AuthEvent {
  const AuthProfileSaveRequested({
    required this.accountId,
    required this.fullName,
    required this.bio,
  });

  final String accountId;
  final String fullName;
  final String bio;
}

class AuthAvatarSaveRequested extends AuthEvent {
  const AuthAvatarSaveRequested(this.accountId, this.bytes);

  final String accountId;
  final Uint8List bytes;
}

// Gửi yêu cầu cập nhật mật khẩu mới từ liên kết phục hồi
class AuthUpdatePasswordSubmitted extends AuthEvent {
  final String newPassword;

  const AuthUpdatePasswordSubmitted(this.newPassword);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AuthUpdatePasswordSubmitted &&
        other.newPassword == newPassword;
  }

  @override
  int get hashCode => newPassword.hashCode;
}

// Gửi yêu cầu đăng nhập bằng tài khoản Google
class AuthGoogleSignInRequested extends AuthEvent {
  const AuthGoogleSignInRequested();
}

class AuthFacebookSignInRequested extends AuthEvent {
  const AuthFacebookSignInRequested();
}

// Gửi yêu cầu đăng nhập bằng tài khoản Apple
class AuthAppleSignInRequested extends AuthEvent {
  const AuthAppleSignInRequested();
}

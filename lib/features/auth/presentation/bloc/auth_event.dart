import 'dart:typed_data';

abstract class AuthEvent {
  const AuthEvent();
}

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

class AuthLoginSubmitted extends AuthEvent {
  final String email;
  final String password;

  const AuthLoginSubmitted({required this.email, required this.password});
}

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

class AuthResendVerificationRequested extends AuthEvent {
  final String email;

  const AuthResendVerificationRequested(this.email);
}

class AuthForgotPasswordSubmitted extends AuthEvent {
  final String email;

  const AuthForgotPasswordSubmitted(this.email);
}

class AuthRecoveryOtpSubmitted extends AuthEvent {
  final String email;
  final String otp;

  const AuthRecoveryOtpSubmitted({required this.email, required this.otp});
}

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

class AuthGoogleSignInRequested extends AuthEvent {
  const AuthGoogleSignInRequested();
}

class AuthFacebookSignInRequested extends AuthEvent {
  const AuthFacebookSignInRequested();
}

class AuthAppleSignInRequested extends AuthEvent {
  const AuthAppleSignInRequested();
}

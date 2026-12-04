import '../../domain/entities/user_profile.dart';

abstract class AuthState {
  const AuthState();
}

class AuthInitial extends AuthState {
  const AuthInitial();
}

class AuthLoading extends AuthState {
  const AuthLoading();
}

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

class AuthUnauthenticated extends AuthState {
  const AuthUnauthenticated();
}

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

class AuthForgotPasswordSuccess extends AuthState {
  const AuthForgotPasswordSuccess();
}

class AuthRecoveryOtpVerified extends AuthState {
  const AuthRecoveryOtpVerified();
}

class AuthUpdatePasswordSuccess extends AuthState {
  const AuthUpdatePasswordSuccess();
}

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

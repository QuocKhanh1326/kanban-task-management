import 'user_profile.dart';

class AuthRegisterResult {
  final UserProfile user;
  final bool requiresEmailVerification;

  const AuthRegisterResult({
    required this.user,
    required this.requiresEmailVerification,
  });

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AuthRegisterResult &&
        other.user == user &&
        other.requiresEmailVerification == requiresEmailVerification;
  }

  @override
  int get hashCode => Object.hash(user, requiresEmailVerification);
}

import 'user_profile.dart';

/// Kết quả đăng ký tài khoản, phân biệt đăng nhập ngay và chờ xác minh email.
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

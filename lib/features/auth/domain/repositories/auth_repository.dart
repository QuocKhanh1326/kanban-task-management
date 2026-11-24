import 'dart:typed_data';

import '../entities/auth_register_result.dart';
import '../entities/user_profile.dart';
import '../entities/auth_session_change.dart';

/// Hợp đồng xác thực; phiên và ngoại lệ SDK được xử lý trong lớp dữ liệu.
abstract class AuthRepository {
  String? get currentAccountId;

  Stream<AuthSessionChange> get sessionChanges;

  Future<UserProfile> login({required String email, required String password});

  Future<AuthRegisterResult> register({
    required String email,
    required String password,
    String? fullName,
  });

  Future<void> resendVerificationEmail(String email);

  Future<void> logout();

  Future<void> forgotPassword(String email);

  Future<void> verifyRecoveryOtp({required String email, required String otp});

  String? pendingEmailFor(String accountId);

  Future<void> requestEmailLink({
    required String accountId,
    required String email,
  });

  Future<void> updatePassword(String newPassword);

  bool canChangePassword(String accountId);

  Future<void> changePassword({
    required String accountId,
    required String currentPassword,
    required String newPassword,
  });

  Future<UserProfile?> signInWithGoogle();

  Future<UserProfile?> signInWithFacebook();

  /// Tên Facebook rỗng biểu thị danh tính đã liên kết nhưng không có tên.
  String? facebookConnectionFor(String accountId);

  Future<bool> startFacebookLink(String accountId);

  Stream<String> watchFacebookLink(String accountId);

  Future<UserProfile?> signInWithApple();

  Future<UserProfile?> checkCurrentSession({
    bool onlyAfterEmailConfirmation = false,
  });

  Future<UserProfile> updateProfile({
    required String accountId,
    required String fullName,
    required String? bio,
  });

  Future<UserProfile> updateAvatar({
    required String accountId,
    required Uint8List bytes,
  });
}

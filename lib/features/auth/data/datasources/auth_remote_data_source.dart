import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/errors/failures.dart';
import '../../../../core/services/auth_redirect.dart';

import '../models/user_profile_model.dart';

// Giao diện nguồn dữ liệu xác thực từ xa
abstract class AuthRemoteDataSource {
  Stream<AuthState> get authStateChanges;

  Future<AuthResponse> signInWithPassword({
    required String email,
    required String password,
  });

  Future<AuthResponse> signUpWithPassword({
    required String email,
    required String password,
    String? fullName,
  });

  Future<void> resendSignUpEmail(String email);

  Future<void> signOut();

  Future<void> resetPasswordForEmail(String email);

  Future<AuthResponse> verifyRecoveryOtp({
    required String email,
    required String token,
  });

  Future<void> requestEmailLink(String email);

  Future<UserResponse> updatePassword(
    String newPassword, {
    String? currentPassword,
  });

  Future<bool> signInWithGoogle({String? redirectTo});

  Future<bool> signInWithFacebook({String? redirectTo});

  Future<bool> linkFacebook(String accountId);

  Future<bool> signInWithApple({String? redirectTo});

  User? getCurrentUser();

  Session? getCurrentSession();

  Future<UserProfileModel?> getUserProfile(String userId);

  Future<UserProfileModel?> updateProfile({
    required String accountId,
    required String fullName,
    required String? bio,
  });

  Future<UserProfileModel?> updateAvatar({
    required String accountId,
    required Uint8List bytes,
    required String contentType,
  });
}

// Triển khai nguồn dữ liệu xác thực kết nối trực tiếp GoTrue Auth SDK
class AuthRemoteDataSourceImpl implements AuthRemoteDataSource {
  static const _avatarsBucket = 'avatars';
  final SupabaseClient client;
  final AuthRedirect? authRedirect;

  AuthRemoteDataSourceImpl({required this.client, this.authRedirect});

  @override
  Future<UserProfileModel?> updateAvatar({
    required String accountId,
    required Uint8List bytes,
    required String contentType,
  }) async {
    final path = '$accountId/${const Uuid().v4()}';
    await client.storage
        .from(_avatarsBucket)
        .uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: contentType, cacheControl: '0'),
        );
    if (getCurrentUser()?.id != accountId) {
      throw const AuthFailure('Phiên đăng nhập đã thay đổi.');
    }
    final row = await client
        .from('profiles')
        .update({'avatar_url': '$_avatarsBucket/$path'})
        .eq('id', accountId)
        .select()
        .maybeSingle();
    return row == null ? null : UserProfileModel.fromMap(row);
  }

  String? get _redirectTo => kIsWeb ? null : AuthRedirect.mobileCallback;

  @override
  Stream<AuthState> get authStateChanges => client.auth.onAuthStateChange;

  @override
  Future<AuthResponse> signInWithPassword({
    required String email,
    required String password,
  }) async {
    return await client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
  }

  @override
  Future<AuthResponse> signUpWithPassword({
    required String email,
    required String password,
    String? fullName,
  }) async {
    return await client.auth.signUp(
      email: email.trim(),
      password: password,
      data: fullName != null ? {'full_name': fullName.trim()} : null,
      emailRedirectTo: _redirectTo,
    );
  }

  @override
  Future<void> resendSignUpEmail(String email) async {
    await client.auth.resend(
      type: OtpType.signup,
      email: email.trim(),
      emailRedirectTo: _redirectTo,
    );
  }

  @override
  Future<void> signOut() async {
    await client.auth.signOut();
  }

  @override
  Future<void> resetPasswordForEmail(String email) async {
    await client.auth.resetPasswordForEmail(
      email.trim(),
      redirectTo: _redirectTo,
    );
  }

  @override
  Future<AuthResponse> verifyRecoveryOtp({
    required String email,
    required String token,
  }) async {
    return await client.auth.verifyOTP(
      email: email.trim(),
      token: token.trim(),
      type: OtpType.recovery,
    );
  }

  @override
  Future<void> requestEmailLink(String email) async {
    await client.auth.updateUser(
      UserAttributes(email: email),
      emailRedirectTo: kIsWeb ? null : AuthRedirect.mobileEmailLink,
    );
  }

  @override
  Future<UserResponse> updatePassword(
    String newPassword, {
    String? currentPassword,
  }) {
    return client.auth.updateUser(
      UserAttributes(password: newPassword, currentPassword: currentPassword),
    );
  }

  @override
  Future<bool> signInWithGoogle({String? redirectTo}) async {
    return await client.auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: redirectTo ?? _redirectTo,
    );
  }

  @override
  Future<bool> signInWithFacebook({String? redirectTo}) {
    return client.auth.signInWithOAuth(
      OAuthProvider.facebook,
      redirectTo: redirectTo ?? _redirectTo,
    );
  }

  @override
  Future<bool> linkFacebook(String accountId) {
    if (getCurrentUser()?.id != accountId) {
      throw const AuthFailure('Phiên đăng nhập đã thay đổi.');
    }
    authRedirect?.expectFacebookLinkFor(accountId);
    return client.auth.linkIdentity(
      OAuthProvider.facebook,
      redirectTo: kIsWeb ? null : AuthRedirect.mobileFacebookLink,
    );
  }

  @override
  Future<bool> signInWithApple({String? redirectTo}) async {
    return await client.auth.signInWithOAuth(
      OAuthProvider.apple,
      redirectTo: redirectTo ?? _redirectTo,
    );
  }

  @override
  User? getCurrentUser() {
    return client.auth.currentUser;
  }

  @override
  Session? getCurrentSession() {
    return client.auth.currentSession;
  }

  @override
  Future<UserProfileModel?> getUserProfile(String userId) async {
    final response = await client
        .from('profiles')
        .select()
        .eq('id', userId)
        .maybeSingle();

    if (response == null) return null;
    return UserProfileModel.fromMap(response);
  }

  @override
  Future<UserProfileModel?> updateProfile({
    required String accountId,
    required String fullName,
    required String? bio,
  }) async {
    final response = await client
        .from('profiles')
        .update({'full_name': fullName, 'bio': bio})
        .eq('id', accountId)
        .select()
        .maybeSingle();
    return response == null ? null : UserProfileModel.fromMap(response);
  }
}

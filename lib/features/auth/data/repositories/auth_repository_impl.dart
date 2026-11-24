import 'dart:async';
import 'dart:io' show SocketException;
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/errors/failures.dart';
import '../../../../core/services/network_info_service.dart';
import '../../domain/entities/auth_register_result.dart';
import '../../domain/entities/user_profile.dart';
import '../../domain/entities/auth_session_change.dart';
import '../../domain/profile_avatar.dart';
import '../../domain/repositories/auth_repository.dart';
import '../datasources/auth_remote_data_source.dart';
import '../datasources/auth_local_data_source.dart';
import '../models/user_profile_model.dart';
import 'auth_exception_mapper.dart';

class AuthRepositoryImpl implements AuthRepository {
  final AuthRemoteDataSource remoteDataSource;
  final Future<void> Function(String accountId)? beforeLogout;
  final AuthLocalDataSource? localDataSource;
  final NetworkInfoService? networkInfo;
  final bool Function(User)? takeEmailLinkReturn;
  final bool Function(String)? takeFacebookLinkReturn;
  bool _verifyingRecoveryOtp = false;

  AuthRepositoryImpl({
    required this.remoteDataSource,
    this.beforeLogout,
    this.localDataSource,
    this.networkInfo,
    this.takeEmailLinkReturn,
    this.takeFacebookLinkReturn,
  });

  Future<void> _remember(UserProfileModel profile) async {
    if (currentAccountId != profile.id) {
      throw const AuthFailure('Phiên đăng nhập đã thay đổi.');
    }
    try {
      await localDataSource?.save(profile);
    } catch (_) {
      // Lỗi đĩa không biến một lần xác thực hoặc lưu trên máy chủ thành thất bại.
    }
    if (currentAccountId != profile.id) {
      throw const AuthFailure('Phiên đăng nhập đã thay đổi.');
    }
  }

  String? _resolveMetadataAvatar(User user) {
    final metaAvatar =
        (user.userMetadata?['avatar_url'] ?? user.userMetadata?['picture'])
            as String?;
    return (metaAvatar != null && metaAvatar.trim().isNotEmpty)
        ? metaAvatar.trim()
        : null;
  }

  /// Bổ sung ảnh đại diện từ metadata nếu trong hồ sơ chưa có.
  UserProfileModel? _resolveProfileWithMetadata(
    UserProfileModel? profile,
    User user,
  ) {
    if (profile == null) return null;
    if (profile.avatarUrl == null || profile.avatarUrl!.trim().isEmpty) {
      final metaAvatar = _resolveMetadataAvatar(user);
      if (metaAvatar != null) {
        return profile.copyWith(avatarUrl: metaAvatar);
      }
    }
    return profile;
  }

  @override
  String? get currentAccountId => remoteDataSource.getCurrentUser()?.id;

  @override
  Stream<AuthSessionChange> get sessionChanges => remoteDataSource
      .authStateChanges
      .map((state) {
        final user = state.session?.user;
        final type = switch (state.event) {
          AuthChangeEvent.signedIn
              when user != null &&
                  _facebookIdentityName(user, user.id) != null &&
                  takeFacebookLinkReturn?.call(user.id) == true =>
            AuthSessionChangeType.facebookLinked,
          AuthChangeEvent.signedIn || AuthChangeEvent.tokenRefreshed
              when user?.emailConfirmedAt != null &&
                  takeEmailLinkReturn?.call(user!) == true =>
            AuthSessionChangeType.emailLinked,
          AuthChangeEvent.signedIn when _verifyingRecoveryOtp => null,
          AuthChangeEvent.signedIn => AuthSessionChangeType.signedIn,
          AuthChangeEvent.signedOut => AuthSessionChangeType.signedOut,
          AuthChangeEvent.passwordRecovery =>
            AuthSessionChangeType.passwordRecovery,
          _ => null,
        };
        if (type == null) return null;
        return AuthSessionChange(
          type,
          accountId: type == AuthSessionChangeType.signedOut
              ? null
              : user?.id ?? currentAccountId,
        );
      })
      .where((change) => change != null)
      .cast<AuthSessionChange>()
      .handleError((Object error) {
        if (error is AuthException) throw mapAuthException(error);
        if (error is Failure) throw error;
        throw const ServerFailure('Không thể theo dõi phiên đăng nhập.');
      });

  @override
  Future<UserProfile> login({
    required String email,
    required String password,
  }) async {
    try {
      final response = await remoteDataSource.signInWithPassword(
        email: email,
        password: password,
      );

      final user = response.user;
      if (user == null) {
        throw const AuthFailure('Không tìm thấy thông tin người dùng.');
      }

      // Lấy hoặc tạo hồ sơ người dùng
      final rawProfile = await remoteDataSource.getUserProfile(user.id);
      if (currentAccountId != user.id) {
        throw const AuthFailure(
          'Phiên đăng nhập đã thay đổi. Vui lòng thử lại.',
        );
      }
      final profile = _resolveProfileWithMetadata(rawProfile, user);
      if (profile != null) await _remember(profile);
      return profile?.toEntity() ??
          UserProfile(
            id: user.id,
            email: user.email ?? email,
            fullName: user.userMetadata?['full_name'] as String?,
            avatarUrl: _resolveMetadataAvatar(user),
          );
    } on SocketException {
      throw const ServerFailure(
        'Không thể kết nối mạng. Vui lòng kiểm tra kết nối và thử lại.',
      );
    } on TimeoutException {
      throw const ServerFailure(
        'Không thể kết nối mạng. Vui lòng kiểm tra kết nối và thử lại.',
      );
    } on AuthException catch (e) {
      throw mapAuthException(e, context: AuthErrorContext.login);
    } on Failure {
      rethrow;
    } catch (e) {
      throw const ServerFailure(
        'Lỗi kết nối tới hệ thống Supabase. Vui lòng thử lại.',
      );
    }
  }

  @override
  Future<AuthRegisterResult> register({
    required String email,
    required String password,
    String? fullName,
  }) async {
    try {
      final response = await remoteDataSource.signUpWithPassword(
        email: email,
        password: password,
        fullName: fullName,
      );

      final user = response.user;
      if (user == null) {
        throw const AuthFailure('Đăng ký thất bại. Vui lòng thử lại.');
      }

      final profile = UserProfile(
        id: user.id,
        email: user.email ?? email.trim(),
        fullName: fullName?.trim(),
      );
      return AuthRegisterResult(
        user: profile,
        requiresEmailVerification: response.session == null,
      );
    } on AuthException catch (e) {
      throw mapAuthException(e, context: AuthErrorContext.register);
    } on Failure {
      rethrow;
    } catch (e) {
      throw const ServerFailure(
        'Lỗi kết nối tới hệ thống Supabase. Vui lòng thử lại.',
      );
    }
  }

  @override
  Future<void> resendVerificationEmail(String email) async {
    try {
      await remoteDataSource.resendSignUpEmail(email);
    } on AuthException catch (e) {
      throw mapAuthException(e, context: AuthErrorContext.register);
    } catch (_) {
      throw const ServerFailure(
        'Không thể gửi lại email xác minh. Vui lòng thử lại.',
      );
    }
  }

  @override
  Future<void> logout() async {
    try {
      final accountId = currentAccountId;
      final cleanup = beforeLogout;
      if (accountId != null && cleanup != null) {
        try {
          unawaited(
            cleanup(accountId)
                .timeout(const Duration(seconds: 2))
                .catchError((Object _) {}),
          );
        } catch (_) {
          // Lỗi tháo tài nguyên không ngăn người dùng đăng xuất cục bộ.
        }
        if (currentAccountId != accountId) return;
      }
      await remoteDataSource.signOut();
    } catch (e) {
      throw const ServerFailure('Không thể đăng xuất. Vui lòng thử lại.');
    }
  }

  @override
  Future<void> forgotPassword(String email) async {
    try {
      await remoteDataSource.resetPasswordForEmail(email);
    } on AuthException catch (e) {
      throw mapAuthException(e, context: AuthErrorContext.forgotPassword);
    } catch (e) {
      throw const ServerFailure(
        'Lỗi kết nối tới hệ thống Supabase. Vui lòng thử lại.',
      );
    }
  }

  @override
  Future<void> verifyRecoveryOtp({required String email, required String otp}) async {
    final normalizedOtp = otp.trim();
    if (!RegExp(r'^\d{6,8}$').hasMatch(normalizedOtp)) {
      throw const AuthFailure('Mã xác nhận phải gồm từ 6 đến 8 chữ số.');
    }
    const invalidOtp = AuthFailure('Mã xác nhận không đúng hoặc đã hết hạn. Vui lòng thử lại.');
    _verifyingRecoveryOtp = true;
    try {
      final res = await remoteDataSource.verifyRecoveryOtp(
        email: email.trim(),
        token: normalizedOtp,
      );
      if (res.session == null && res.user == null) throw invalidOtp;
    } on AuthException catch (e) {
      final lower = '${e.code ?? ''} ${e.message}'.toLowerCase();
      if (lower.contains('otp') || lower.contains('token') ||
          lower.contains('expired') || lower.contains('invalid')) {
        throw invalidOtp;
      }
      throw mapAuthException(e);
    } on SocketException {
      throw const ServerFailure('Không thể kết nối mạng. Vui lòng kiểm tra kết nối và thử lại.');
    } on Failure {
      rethrow;
    } catch (_) {
      throw const ServerFailure('Không thể xác minh mã OTP. Vui lòng thử lại.');
    } finally {
      _verifyingRecoveryOtp = false;
    }
  }

  @override
  Future<void> updatePassword(String newPassword) async {
    try {
      await remoteDataSource.updatePassword(newPassword);
    } on AuthException catch (e) {
      throw mapAuthException(e);
    } on Failure {
      rethrow;
    } catch (e) {
      throw const ServerFailure(
        'Lỗi kết nối tới hệ thống Supabase. Vui lòng thử lại.',
      );
    }
  }

  @override
  String? pendingEmailFor(String accountId) {
    final user = remoteDataSource.getCurrentUser();
    final pending = user?.newEmail?.trim();
    return user?.id == accountId && pending?.isNotEmpty == true
        ? pending
        : null;
  }

  @override
  Future<void> requestEmailLink({
    required String accountId,
    required String email,
  }) async {
    final user = remoteDataSource.getCurrentUser();
    const sessionChanged = AuthFailure('Phiên đăng nhập đã thay đổi.');
    if (user?.id != accountId) throw sessionChanged;
    if (user?.email?.trim().isNotEmpty == true) {
      throw const AuthFailure('Tài khoản đã có email liên kết.');
    }
    try {
      await remoteDataSource.requestEmailLink(email.trim().toLowerCase());
    } on AuthException catch (error) {
      if (error.code == 'email_exists' || error.code == 'user_already_exists') {
        throw const AuthFailure(
          'Email này đã thuộc một tài khoản. Hãy đăng nhập vào tài khoản đó.',
        );
      }
      throw mapAuthException(error);
    } catch (_) {
      throw const ServerFailure(
        'Không thể gửi thư xác nhận. Vui lòng thử lại.',
      );
    }
    if (currentAccountId != accountId) throw sessionChanged;
  }

  @override
  bool canChangePassword(String accountId) {
    final user = remoteDataSource.getCurrentUser();
    return user?.id == accountId &&
        (user?.identities?.any((identity) => identity.provider == 'email') ??
            false);
  }

  @override
  Future<void> changePassword({
    required String accountId,
    required String currentPassword,
    required String newPassword,
  }) async {
    if (!canChangePassword(accountId)) {
      throw const PermissionFailure(
        'Tài khoản hiện tại không thể đổi mật khẩu tại đây.',
      );
    }
    if (currentPassword.isEmpty || newPassword.isEmpty) {
      throw const ValidationFailure(
        'Vui lòng nhập mật khẩu hiện tại và mật khẩu mới.',
      );
    }
    try {
      await remoteDataSource.updatePassword(
        newPassword,
        currentPassword: currentPassword,
      );
    } on AuthException catch (error) {
      if (error.code == 'current_password_invalid' ||
          error.code == 'current_password_mismatch') {
        throw const AuthFailure('Mật khẩu hiện tại không chính xác.');
      }
      if (error.code == 'reauthentication_needed') {
        throw const AuthFailure(
          'Vui lòng đăng nhập lại trước khi đổi mật khẩu.',
        );
      }
      throw mapAuthException(error);
    } catch (_) {
      throw const ServerFailure('Không thể đổi mật khẩu. Vui lòng thử lại.');
    }
    if (currentAccountId != accountId) {
      throw const AuthFailure('Phiên đăng nhập đã thay đổi.');
    }
  }

  @override
  Future<UserProfile?> signInWithGoogle() =>
      _signInWithOAuth(remoteDataSource.signInWithGoogle);

  @override
  Future<UserProfile?> signInWithFacebook() =>
      _signInWithOAuth(remoteDataSource.signInWithFacebook);

  @override
  String? facebookConnectionFor(String accountId) =>
      _facebookIdentityName(remoteDataSource.getCurrentUser(), accountId);

  String? _facebookIdentityName(User? user, String accountId) {
    if (user?.id != accountId) return null;
    for (final identity in user?.identities ?? const <UserIdentity>[]) {
      if (identity.provider == 'facebook') {
        final name =
            identity.identityData?['full_name'] ??
            identity.identityData?['name'];
        return name is String ? name.trim() : '';
      }
    }
    return null;
  }

  @override
  Future<bool> startFacebookLink(String accountId) async {
    if (facebookConnectionFor(accountId) != null) {
      throw const AuthFailure('Tài khoản này đã liên kết Facebook.');
    }
    try {
      return await remoteDataSource.linkFacebook(accountId);
    } on AuthException catch (error) {
      throw mapAuthException(error);
    }
  }

  @override
  Stream<String> watchFacebookLink(String accountId) => remoteDataSource
      .authStateChanges
      .map((state) => _facebookIdentityName(state.session?.user, accountId))
      .where((name) => name != null)
      .cast<String>()
      .handleError((Object error) {
        if (error is AuthException) throw mapAuthException(error);
        throw error;
      });

  @override
  Future<UserProfile?> signInWithApple() =>
      _signInWithOAuth(remoteDataSource.signInWithApple);

  Future<UserProfile?> _signInWithOAuth(Future<bool> Function() launch) async {
    try {
      final success = await launch();
      if (!success) {
        throw const AuthFailure(
          'Không thể mở trình duyệt đăng nhập. Vui lòng thử lại.',
        );
      }

      final user = remoteDataSource.getCurrentUser();
      if (user == null) return null;

      final rawProfile = await remoteDataSource.getUserProfile(user.id);
      if (currentAccountId != user.id) {
        throw const AuthFailure(
          'Phiên đăng nhập đã thay đổi. Vui lòng thử lại.',
        );
      }
      final profile = _resolveProfileWithMetadata(rawProfile, user);
      if (profile != null) await _remember(profile);
      return profile?.toEntity() ??
          UserProfile(
            id: user.id,
            email: user.email ?? '',
            fullName: user.userMetadata?['full_name'] as String?,
            avatarUrl: _resolveMetadataAvatar(user),
          );
    } on AuthException catch (e) {
      throw mapAuthException(e);
    } on Failure {
      rethrow;
    } catch (e) {
      throw const ServerFailure(
        'Lỗi kết nối tới hệ thống Supabase. Vui lòng thử lại.',
      );
    }
  }

  @override
  Future<UserProfile> updateProfile({
    required String accountId,
    required String fullName,
    required String? bio,
  }) async {
    const sessionChanged = AuthFailure('Phiên đăng nhập đã thay đổi.');
    if (currentAccountId != accountId) throw sessionChanged;

    final name = fullName.trim();
    final biography = bio?.trim() ?? '';
    if (name.isEmpty || name.runes.length > 100) {
      throw const ValidationFailure('Tên hiển thị phải có từ 1 đến 100 ký tự.');
    }
    if (biography.runes.length > 255) {
      throw const ValidationFailure('Tiểu sử không được vượt quá 255 ký tự.');
    }

    try {
      final saved = await remoteDataSource.updateProfile(
        accountId: accountId,
        fullName: name,
        bio: biography.isEmpty ? null : biography,
      );
      if (currentAccountId != accountId) throw sessionChanged;
      if (saved?.id != accountId) {
        throw const PermissionFailure('Không thể cập nhật hồ sơ này.');
      }
      await _remember(saved!);
      return saved.toEntity();
    } on Failure {
      rethrow;
    } on AuthException catch (error) {
      throw mapAuthException(error);
    } on PostgrestException catch (error) {
      if (error.code == '42501') {
        throw const PermissionFailure('Không thể cập nhật hồ sơ này.');
      }
      throw const ServerFailure('Không thể lưu hồ sơ. Vui lòng thử lại.');
    } catch (_) {
      throw const ServerFailure('Không thể lưu hồ sơ. Vui lòng thử lại.');
    }
  }

  @override
  Future<UserProfile> updateAvatar({
    required String accountId,
    required Uint8List bytes,
  }) async {
    const changed = AuthFailure('Phiên đăng nhập đã thay đổi.');
    if (currentAccountId != accountId) throw changed;
    if (bytes.length > profileAvatarMaxBytes) {
      throw const ValidationFailure('Ảnh đại diện không được vượt quá 2 MiB.');
    }
    final contentType = profileAvatarContentType(bytes);
    if (contentType == null) {
      throw const ValidationFailure('Chọn ảnh định dạng JPEG, PNG hoặc WebP.');
    }
    try {
      final saved = await remoteDataSource.updateAvatar(
        accountId: accountId,
        bytes: bytes,
        contentType: contentType,
      );
      if (currentAccountId != accountId) throw changed;
      if (saved == null || saved.id != accountId) {
        throw const PermissionFailure('Không thể cập nhật ảnh đại diện này.');
      }
      await _remember(saved);
      return saved.toEntity();
    } on Failure {
      rethrow;
    } catch (_) {
      throw const ServerFailure(
        'Không thể lưu ảnh đại diện. Vui lòng thử lại.',
      );
    }
  }

  @override
  Future<UserProfile?> checkCurrentSession({
    bool onlyAfterEmailConfirmation = false,
  }) async {
    try {
      final user = remoteDataSource.getCurrentUser();
      if (user == null) return null;
      UserProfileModel? cached;
      try {
        cached = await localDataSource?.read(user.id);
      } catch (_) {}
      if (currentAccountId != user.id) return null;
      UserProfileModel? profile;
      try {
        if (networkInfo == null || await networkInfo!.isConnected) {
          profile = await remoteDataSource
              .getUserProfile(user.id)
              .timeout(const Duration(seconds: 3));
        }
      } catch (_) {
        // Lỗi tải hồ sơ không hủy phiên đã lưu trên thiết bị.
      }
      if (remoteDataSource.getCurrentUser()?.id != user.id) return null;
      if (onlyAfterEmailConfirmation &&
          profile?.email.trim().isNotEmpty != true) {
        return null;
      }
      final resolved = _resolveProfileWithMetadata(profile ?? cached, user);
      if (resolved != null && profile != null) await _remember(resolved);
      return resolved?.toEntity() ??
          UserProfile(
            id: user.id,
            email: user.email ?? '',
            fullName: user.userMetadata?['full_name'] as String?,
            avatarUrl: _resolveMetadataAvatar(user),
          );
    } catch (e) {
      return null;
    }
  }
}

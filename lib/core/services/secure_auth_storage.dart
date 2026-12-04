import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract class AuthKeyValueStore {
  Future<String?> read(String key);

  Future<void> write(String key, String value);

  Future<void> delete(String key);
}

class FlutterSecureKeyValueStore implements AuthKeyValueStore {
  FlutterSecureKeyValueStore({FlutterSecureStorage? storage})
    : _storage =
          storage ??
          const FlutterSecureStorage(
            aOptions: AndroidOptions(resetOnError: true),
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.first_unlock_this_device,
            ),
          );

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

class SharedPrefsKeyValueStore implements AuthKeyValueStore {
  SharedPreferences? _prefs;

  Future<SharedPreferences> _instance() async {
    final existing = _prefs;
    if (existing != null) return existing;
    WidgetsFlutterBinding.ensureInitialized();
    final created = await SharedPreferences.getInstance();
    _prefs = created;
    return created;
  }

  @override
  Future<String?> read(String key) async => (await _instance()).getString(key);

  @override
  Future<void> write(String key, String value) async {
    await (await _instance()).setString(key, value);
  }

  @override
  Future<void> delete(String key) async {
    await (await _instance()).remove(key);
  }
}

class SecureAuthLocalStorage extends LocalStorage {
  SecureAuthLocalStorage({
    required this.persistSessionKey,
    AuthKeyValueStore? secureStore,
    AuthKeyValueStore? legacyStore,
  }) : _secureStore = secureStore ?? FlutterSecureKeyValueStore(),
       _legacyStore = legacyStore ?? SharedPrefsKeyValueStore();

  factory SecureAuthLocalStorage.forSupabaseUrl(
    String supabaseUrl, {
    AuthKeyValueStore? secureStore,
    AuthKeyValueStore? legacyStore,
  }) {
    final ref = Uri.parse(supabaseUrl).host.split('.').first;
    return SecureAuthLocalStorage(
      persistSessionKey: 'sb-$ref-auth-token',
      secureStore: secureStore,
      legacyStore: legacyStore,
    );
  }

  final String persistSessionKey;
  final AuthKeyValueStore _secureStore;
  final AuthKeyValueStore _legacyStore;

  String get _loggedOutKey => '${persistSessionKey}__logged_out';

  static bool isValidSessionJson(String? raw) {
    if (raw == null || raw.trim().isEmpty) return false;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return false;
      final session = Session.fromJson(decoded);
      return session != null &&
          session.accessToken.isNotEmpty &&
          (session.refreshToken?.isNotEmpty ?? false);
    } catch (_) {
      return false;
    }
  }

  Future<bool> _isLogoutPending() async {
    try {
      return (await _legacyStore.read(_loggedOutKey)) == '1';
    } catch (_) {
      return false;
    }
  }

  Future<void> _tryClearPendingLogout() async {
    var secureCleared = false;
    var legacyCleared = false;
    try {
      await _secureStore.delete(persistSessionKey);
      final remaining = await _secureStore.read(persistSessionKey);
      secureCleared = remaining == null || remaining.isEmpty;
    } catch (_) {
      try {
        await _secureStore.write(persistSessionKey, '');
        final remaining = await _secureStore.read(persistSessionKey);
        secureCleared = remaining == null || remaining.isEmpty;
      } catch (_) {}
    }
    try {
      await _legacyStore.delete(persistSessionKey);
      final remaining = await _legacyStore.read(persistSessionKey);
      legacyCleared = remaining == null || remaining.isEmpty;
    } catch (_) {}
    if (secureCleared && legacyCleared) {
      try {
        await _legacyStore.delete(_loggedOutKey);
      } catch (_) {}
    }
  }

  @override
  Future<void> initialize() async {
    if (await _isLogoutPending()) {
      await _tryClearPendingLogout();
      return;
    }

    String? secureValue;
    try {
      secureValue = await _secureStore.read(persistSessionKey);
    } catch (_) {
      return;
    }

    String? legacyValue;
    try {
      legacyValue = await _legacyStore.read(persistSessionKey);
    } catch (_) {
      return;
    }

    if (legacyValue == null || legacyValue.isEmpty) {
      return;
    }

    if (isValidSessionJson(secureValue)) {
      await _safeDeleteLegacy();
      return;
    }

    if (!isValidSessionJson(legacyValue)) {
      return;
    }

    try {
      await _secureStore.write(persistSessionKey, legacyValue);
      final verified = await _secureStore.read(persistSessionKey);
      if (verified == legacyValue && isValidSessionJson(verified)) {
        await _safeDeleteLegacy();
      }
    } catch (error) {
      assert(() {
        debugPrint(
          '[Bảo mật phiên] Chưa thể chuyển phiên sang kho mã hóa: $error',
        );
        return true;
      }());
    }
  }

  @override
  Future<bool> hasAccessToken() async {
    final token = await accessToken();
    return token != null && token.isNotEmpty;
  }

  @override
  Future<String?> accessToken() async {
    if (await _isLogoutPending()) {
      return null;
    }

    try {
      final secureValue = await _secureStore.read(persistSessionKey);
      if (isValidSessionJson(secureValue)) {
        return secureValue;
      }
    } catch (_) {
      // Cho phép đọc dự phòng bản cũ nếu lần chuyển đổi trước bị gián đoạn.
    }

    try {
      final legacyValue = await _legacyStore.read(persistSessionKey);
      if (isValidSessionJson(legacyValue)) {
        return legacyValue;
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  @override
  Future<void> persistSession(String persistSessionString) async {
    await _secureStore.write(persistSessionKey, persistSessionString);
    final verified = await _secureStore.read(persistSessionKey);
    if (verified != persistSessionString) {
      throw StateError('Không thể xác minh phiên đã ghi vào kho bảo mật.');
    }
    await _safeDeleteLegacy();
    try {
      await _legacyStore.delete(_loggedOutKey);
    } catch (_) {}
  }

  @override
  Future<void> removePersistedSession() async {
    try {
      await _legacyStore.write(_loggedOutKey, '1');
    } catch (_) {}

    Object? secureError;
    Object? legacyError;

    try {
      await _secureStore.delete(persistSessionKey);
    } catch (error) {
      secureError = error;
      try {
        await _secureStore.write(persistSessionKey, '');
      } catch (_) {}
    }

    try {
      await _legacyStore.delete(persistSessionKey);
    } catch (error) {
      legacyError = error;
    }

    if (secureError != null || legacyError != null) {
      throw secureError ?? legacyError!;
    }

    final remainingSecure = await _secureStore.read(persistSessionKey);
    final remainingLegacy = await _legacyStore.read(persistSessionKey);
    if ((remainingSecure != null && remainingSecure.isNotEmpty) ||
        (remainingLegacy != null && remainingLegacy.isNotEmpty)) {
      throw StateError('Phiên đăng nhập vẫn còn sót trong kho lưu trữ.');
    }

    try {
      await _legacyStore.delete(_loggedOutKey);
    } catch (_) {}
  }

  Future<void> _safeDeleteLegacy() async {
    try {
      await _legacyStore.delete(persistSessionKey);
    } catch (_) {
      // Sẽ dọn lại ở lần khởi động hoặc đăng xuất tiếp theo.
    }
  }
}

class SecurePkceAsyncStorage extends GotrueAsyncStorage {
  SecurePkceAsyncStorage({
    AuthKeyValueStore? secureStore,
    AuthKeyValueStore? legacyStore,
  }) : _secureStore = secureStore ?? FlutterSecureKeyValueStore(),
       _legacyStore = legacyStore ?? SharedPrefsKeyValueStore();

  final AuthKeyValueStore _secureStore;
  final AuthKeyValueStore _legacyStore;

  @override
  Future<String?> getItem({required String key}) async {
    try {
      final secureValue = await _secureStore.read(key);
      if (secureValue != null && secureValue.isNotEmpty) {
        return secureValue;
      }
    } catch (_) {
      // Cho phép đọc dự phòng nếu phiên OAuth bắt đầu trước khi cập nhật ứng dụng.
    }
    try {
      return await _legacyStore.read(key);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> setItem({required String key, required String value}) async {
    await _secureStore.write(key, value);
    final verified = await _secureStore.read(key);
    if (verified != value) {
      throw StateError('Không thể xác minh khóa PKCE trong kho bảo mật.');
    }
    try {
      await _legacyStore.delete(key);
    } catch (_) {}
  }

  @override
  Future<void> removeItem({required String key}) async {
    Object? secureError;
    Object? legacyError;
    try {
      await _secureStore.delete(key);
    } catch (error) {
      secureError = error;
    }
    try {
      await _legacyStore.delete(key);
    } catch (error) {
      legacyError = error;
    }
    if (secureError != null || legacyError != null) {
      throw secureError ?? legacyError!;
    }
  }
}

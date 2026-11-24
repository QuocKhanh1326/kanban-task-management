import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../constants/supabase_constants.dart';
import 'auth_redirect.dart';
import 'secure_auth_storage.dart';

// Lớp dịch vụ khởi tạo và cung cấp singleton SupabaseClient
class SupabaseService {
  SupabaseService._();

  static final SupabaseService instance = SupabaseService._();
  final authRedirect = AuthRedirect();

  // Khởi tạo kết nối tới Backend Supabase với kho lưu phiên và PKCE mã hóa trên thiết bị di động
  static Future<void> initialize() async {
    SupabaseConstants.ensureConfigured();
    final secureStore = kIsWeb ? null : FlutterSecureKeyValueStore();
    final legacyStore = kIsWeb ? null : SharedPrefsKeyValueStore();

    await Supabase.initialize(
      url: SupabaseConstants.supabaseUrl,
      // ignore: deprecated_member_use
      anonKey: SupabaseConstants.supabaseAnonKey,
      authOptions: FlutterAuthClientOptions(
        localStorage: kIsWeb
            ? null
            : SecureAuthLocalStorage.forSupabaseUrl(
                SupabaseConstants.supabaseUrl,
                secureStore: secureStore,
                legacyStore: legacyStore,
              ),
        pkceAsyncStorage: kIsWeb
            ? null
            : SecurePkceAsyncStorage(
                secureStore: secureStore,
                legacyStore: legacyStore,
              ),
        detectSessionInUriPredicate: (uri) {
          final user = instance.currentUser;
          return instance.authRedirect.shouldHandle(
            uri,
            accountId: user?.id,
            pendingEmail: user?.newEmail,
            allowedWebOrigin: kIsWeb ? Uri.base.origin : null,
          );
        },
      ),
    );
  }

  // Lấy thể hiện SupabaseClient dùng chung
  SupabaseClient get client => Supabase.instance.client;

  // Lấy thông tin người dùng đang đăng nhập
  User? get currentUser => client.auth.currentUser;

  // Lấy thông tin phiên đăng nhập hiện tại
  Session? get currentSession => client.auth.currentSession;

  // Kiểm tra trạng thái xác thực hiện tại
  bool get isAuthenticated => currentSession != null;
}

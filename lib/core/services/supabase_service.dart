import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../constants/supabase_constants.dart';
import 'auth_redirect.dart';
import 'secure_auth_storage.dart';

class SupabaseService {
  SupabaseService._();

  static final SupabaseService instance = SupabaseService._();
  final authRedirect = AuthRedirect();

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

  SupabaseClient get client => Supabase.instance.client;

  User? get currentUser => client.auth.currentUser;

  Session? get currentSession => client.auth.currentSession;

  bool get isAuthenticated => currentSession != null;
}

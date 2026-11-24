import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;
import 'package:taks_management_kanban/core/services/auth_redirect.dart';
import 'package:taks_management_kanban/core/services/secure_auth_storage.dart';
import 'package:taks_management_kanban/features/auth/data/repositories/auth_exception_mapper.dart';
import 'package:taks_management_kanban/features/auth/domain/entities/auth_register_result.dart';
import 'package:taks_management_kanban/features/auth/domain/entities/user_profile.dart';
import 'package:taks_management_kanban/features/auth/domain/repositories/auth_repository.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_event.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_state.dart';
import 'package:taks_management_kanban/features/auth/presentation/screens/signup_screen.dart';
import 'package:taks_management_kanban/features/auth/presentation/validation/auth_validators.dart';

class _InMemoryStore implements AuthKeyValueStore {
  final Map<String, String> data = {};
  bool failWrite = false;
  bool failRead = false;
  bool failDelete = false;
  String? corruptAfterWrite;
  bool _wrote = false;

  @override
  Future<String?> read(String key) async {
    if (failRead) throw Exception('Read failed');
    if (_wrote && corruptAfterWrite != null) return corruptAfterWrite;
    return data[key];
  }

  @override
  Future<void> write(String key, String value) async {
    if (failWrite) throw Exception('Write failed');
    _wrote = true;
    data[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    if (failDelete) throw Exception('Delete failed');
    data.remove(key);
  }
}

class _MockAuthRepository extends Mock implements AuthRepository {}

String _sessionJson(String tag) =>
    '{"access_token":"acc-$tag","refresh_token":"ref-$tag","token_type":"bearer",'
    '"user":{"id":"uid-$tag","app_metadata":{},"user_metadata":{},'
    '"aud":"authenticated","created_at":"2026-11-21T00:00:00Z"}}';

void main() {
  group('SecureAuthLocalStorage & SecurePkceAsyncStorage', () {
    const key = 'sb-ohzmmhbffqzgvfnygdag-auth-token';

    test(
      'Chuyển phiên từ kho cũ sang kho bảo mật và chỉ xóa bản cũ khi đọc kiểm chứng khớp',
      () async {
        final secure = _InMemoryStore();
        final legacy = _InMemoryStore()..data[key] = _sessionJson('old');
        final storage = SecureAuthLocalStorage(
          persistSessionKey: key,
          secureStore: secure,
          legacyStore: legacy,
        );

        await storage.initialize();

        expect(secure.data[key], _sessionJson('old'));
        expect(legacy.data.containsKey(key), isFalse);
        expect(await storage.accessToken(), _sessionJson('old'));
      },
    );

    test(
      'Khi ghi kho bảo mật bị lỗi, không xóa bản cũ và vẫn khởi động ngoại tuyến được',
      () async {
        final secure = _InMemoryStore()..failWrite = true;
        final legacy = _InMemoryStore()..data[key] = _sessionJson('offline');
        final storage = SecureAuthLocalStorage(
          persistSessionKey: key,
          secureStore: secure,
          legacyStore: legacy,
        );

        await storage.initialize();

        expect(legacy.data[key], _sessionJson('offline'));
        expect(await storage.hasAccessToken(), isTrue);
        expect(await storage.accessToken(), _sessionJson('offline'));
      },
    );

    test(
      'Nếu đọc kiểm chứng sau khi ghi không khớp, giữ nguyên bản cũ',
      () async {
        final secure = _InMemoryStore()..corruptAfterWrite = '{corrupted';
        final legacy = _InMemoryStore()..data[key] = _sessionJson('good');
        final storage = SecureAuthLocalStorage(
          persistSessionKey: key,
          secureStore: secure,
          legacyStore: legacy,
        );

        await storage.initialize();

        expect(legacy.data[key], _sessionJson('good'));
      },
    );

    test(
      'Nếu kho bảo mật đang chứa JSON hỏng bắt đầu bằng "{", không xóa bản cũ mà khôi phục từ bản cũ',
      () async {
        final secure = _InMemoryStore()..data[key] = '{broken_json';
        final legacy = _InMemoryStore()..data[key] = _sessionJson('valid');
        final storage = SecureAuthLocalStorage(
          persistSessionKey: key,
          secureStore: secure,
          legacyStore: legacy,
        );

        await storage.initialize();

        expect(secure.data[key], _sessionJson('valid'));
        expect(legacy.data.containsKey(key), isFalse);
        expect(await storage.accessToken(), _sessionJson('valid'));
      },
    );

    test(
      'Ứng dụng bị đóng giữa migration (cả hai kho có session hợp lệ) sẽ dọn bản cũ ở lần mở sau',
      () async {
        final secure = _InMemoryStore()..data[key] = _sessionJson('migrated');
        final legacy = _InMemoryStore()..data[key] = _sessionJson('migrated');
        final storage = SecureAuthLocalStorage(
          persistSessionKey: key,
          secureStore: secure,
          legacyStore: legacy,
        );

        await storage.initialize();

        expect(secure.data[key], _sessionJson('migrated'));
        expect(legacy.data.containsKey(key), isFalse);
      },
    );

    test(
      'Đăng xuất xóa sạch cả hai kho và không thể phục hồi phiên sau khi xóa',
      () async {
        final secure = _InMemoryStore()..data[key] = _sessionJson('a');
        final legacy = _InMemoryStore()..data[key] = _sessionJson('a');
        final storage = SecureAuthLocalStorage(
          persistSessionKey: key,
          secureStore: secure,
          legacyStore: legacy,
        );

        await storage.removePersistedSession();

        expect(secure.data.containsKey(key), isFalse);
        expect(legacy.data.containsKey(key), isFalse);
        expect(await storage.hasAccessToken(), isFalse);
        expect(await storage.accessToken(), isNull);
      },
    );

    test(
      'Đăng xuất PHẢI báo lỗi nếu một kho xóa lỗi và lần mở lại sau không được phục hồi phiên cũ',
      () async {
        final secure = _InMemoryStore()
          ..data[key] = _sessionJson('a')
          ..failDelete = true;
        final legacy = _InMemoryStore()..data[key] = _sessionJson('a');
        final storage = SecureAuthLocalStorage(
          persistSessionKey: key,
          secureStore: secure,
          legacyStore: legacy,
        );

        await expectLater(
          storage.removePersistedSession(),
          throwsA(isA<Exception>()),
        );
        // Kho cũ vẫn được dọn dù kho bảo mật lỗi xóa.
        expect(legacy.data.containsKey(key), isFalse);

        // Ngay cả khi SDK bắt và bỏ qua lỗi xóa, lần mở lại sau tuyệt đối không phục hồi phiên cũ.
        final reopened = SecureAuthLocalStorage(
          persistSessionKey: key,
          secureStore: secure,
          legacyStore: legacy,
        );
        await reopened.initialize();
        expect(await reopened.hasAccessToken(), isFalse);
        expect(await reopened.accessToken(), isNull);
      },
    );

    test(
      'Nếu kho bảo mật chứa JSON mà SDK Session.fromJson không đọc được, khôi phục từ bản cũ hợp lệ',
      () async {
        const malformed = '{"access_token":"a","refresh_token":"b","user":{}}';
        final secure = _InMemoryStore()..data[key] = malformed;
        final legacy = _InMemoryStore()..data[key] = _sessionJson('valid');
        final storage = SecureAuthLocalStorage(
          persistSessionKey: key,
          secureStore: secure,
          legacyStore: legacy,
        );

        await storage.initialize();

        expect(secure.data[key], _sessionJson('valid'));
        expect(legacy.data.containsKey(key), isFalse);
        expect(await storage.accessToken(), _sessionJson('valid'));
      },
    );

    test(
      'Đổi tài khoản ghi phiên mới vào kho bảo mật và xóa sạch bản cũ',
      () async {
        final secure = _InMemoryStore()..data[key] = _sessionJson('userA');
        final legacy = _InMemoryStore()..data[key] = _sessionJson('userA');
        final storage = SecureAuthLocalStorage(
          persistSessionKey: key,
          secureStore: secure,
          legacyStore: legacy,
        );

        await storage.persistSession(_sessionJson('userB'));

        expect(secure.data[key], _sessionJson('userB'));
        expect(legacy.data.containsKey(key), isFalse);
      },
    );

    test(
      'SecurePkceAsyncStorage đọc dự phòng bản cũ và xóa sạch cả hai kho',
      () async {
        final secure = _InMemoryStore();
        final legacy = _InMemoryStore()..data['pkce_key'] = 'verifier-old';
        final pkce = SecurePkceAsyncStorage(
          secureStore: secure,
          legacyStore: legacy,
        );

        expect(await pkce.getItem(key: 'pkce_key'), 'verifier-old');

        await pkce.setItem(key: 'pkce_key', value: 'verifier-new');
        expect(secure.data['pkce_key'], 'verifier-new');
        expect(legacy.data.containsKey('pkce_key'), isFalse);

        await pkce.removeItem(key: 'pkce_key');
        expect(secure.data.containsKey('pkce_key'), isFalse);
        expect(await pkce.getItem(key: 'pkce_key'), isNull);
      },
    );
  });

  group('AuthValidators chính sách mật khẩu', () {
    test('Đăng nhập vẫn chấp nhận mật khẩu cũ 6 ký tự', () {
      expect(AuthValidators.validatePassword('123456'), isNull);
      expect(AuthValidators.validatePassword('12345'), isNotNull);
    });

    test(
      'Mật khẩu mới bắt buộc >= 8 ký tự, hoa, thường, số và ký tự đặc biệt',
      () {
        expect(AuthValidators.validateNewPassword('Ab1@567'), isNotNull);
        expect(AuthValidators.validateNewPassword('abcdefgh1@'), isNotNull);
        expect(AuthValidators.validateNewPassword('ABCDEFGH1@'), isNotNull);
        expect(AuthValidators.validateNewPassword('Abcdefgh@'), isNotNull);
        expect(AuthValidators.validateNewPassword('Abcdefgh1'), isNotNull);
        expect(AuthValidators.validateNewPassword('Kanban@2026'), isNull);
        expect(
          AuthValidators.validateConfirmNewPassword(
            'Kanban@2026',
            'Kanban@2026',
          ),
          isNull,
        );
        expect(
          AuthValidators.validateConfirmNewPassword('Khac@2026', 'Kanban@2026'),
          'Mật khẩu xác nhận không khớp.',
        );
      },
    );
  });

  group('Chống dò email và khóa AuthRedirect', () {
    test('mapAuthException không để lộ sự tồn tại của email', () {
      final loginNotFound = mapAuthException(
        const sb.AuthException('User not found'),
        context: AuthErrorContext.login,
      );
      expect(loginNotFound.message, 'Email hoặc mật khẩu không chính xác.');

      final regExists = mapAuthException(
        const sb.AuthException('User already registered'),
        context: AuthErrorContext.register,
      );
      expect(regExists.message.contains('đã được đăng ký'), isFalse);

      final pwned = mapAuthException(
        const sb.AuthException('Password is pwned'),
      );
      expect(pwned.message.contains('rò rỉ'), isTrue);
    });

    test(
      'AuthRedirect chặn userinfo, port lạ, web origin lạ và chỉ nhận callback hợp lệ',
      () {
        final redirect = AuthRedirect();
        expect(
          redirect.shouldHandle(
            Uri.parse('https://evil.example/login-callback/?code=123'),
            accountId: null,
            pendingEmail: null,
          ),
          isFalse,
        );
        expect(
          redirect.shouldHandle(
            Uri.parse('https://evil@kboard-links.pages.dev/login-callback?code=123'),
            accountId: null,
            pendingEmail: null,
          ),
          isFalse,
        );
        expect(
          redirect.shouldHandle(
            Uri.parse('https://kboard-links.pages.dev:8443/login-callback?code=123'),
            accountId: null,
            pendingEmail: null,
          ),
          isFalse,
        );
        expect(
          redirect.shouldHandle(
            Uri.parse('io.supabase.kanbanflow://login-callback/?code=123'),
            accountId: null,
            pendingEmail: null,
          ),
          isFalse,
        );
        expect(
          redirect.shouldHandle(
            Uri.parse('https://evil.example/?code=123'),
            accountId: null,
            pendingEmail: null,
            allowedWebOrigin: 'https://app.kanbanflow.vn',
          ),
          isFalse,
        );
        expect(
          redirect.shouldHandle(
            Uri.parse('http://app.kanbanflow.vn/?code=123'),
            accountId: null,
            pendingEmail: null,
            allowedWebOrigin: 'http://app.kanbanflow.vn',
          ),
          isFalse,
        );
        expect(
          redirect.shouldHandle(
            Uri.parse('https://app.kanbanflow.vn/?code=123'),
            accountId: null,
            pendingEmail: null,
            allowedWebOrigin: 'https://app.kanbanflow.vn',
          ),
          isTrue,
        );
        expect(
          redirect.shouldHandle(
            Uri.parse('https://kboard-links.pages.dev/login-callback?code=123'),
            accountId: null,
            pendingEmail: null,
          ),
          isTrue,
        );
      },
    );
  });

  group('Luồng chờ xác minh email (Confirm Email)', () {
    late _MockAuthRepository repo;
    late AuthBloc bloc;

    setUp(() {
      repo = _MockAuthRepository();
      bloc = AuthBloc(repository: repo);
    });

    tearDown(() => bloc.close());

    blocTest<AuthBloc, AuthState>(
      'Phát AuthEmailVerificationRequired khi đăng ký chưa có session và hỗ trợ gửi lại email',
      build: () {
        when(
          () => repo.register(
            email: 'verify@example.com',
            password: 'Kanban@2026',
            fullName: 'Người Dùng Mới',
          ),
        ).thenAnswer(
          (_) async => const AuthRegisterResult(
            user: UserProfile(
              id: 'u-1',
              email: 'verify@example.com',
              fullName: 'Người Dùng Mới',
            ),
            requiresEmailVerification: true,
          ),
        );
        when(
          () => repo.resendVerificationEmail('verify@example.com'),
        ).thenAnswer((_) async {});
        return bloc;
      },
      act: (b) async {
        b.add(
          const AuthSignUpSubmitted(
            email: 'verify@example.com',
            password: 'Kanban@2026',
            fullName: 'Người Dùng Mới',
          ),
        );
        await Future<void>.delayed(Duration.zero);
        b.add(const AuthResendVerificationRequested('verify@example.com'));
      },
      expect: () => [
        const AuthLoading(),
        const AuthEmailVerificationRequired('verify@example.com'),
        const AuthEmailVerificationRequired(
          'verify@example.com',
          resending: true,
        ),
        const AuthEmailVerificationRequired(
          'verify@example.com',
          infoMessage:
              'Đã gửi lại email xác minh. Vui lòng kiểm tra hộp thư đến hoặc thư rác.',
        ),
      ],
    );

    testWidgets('SignupScreen hiển thị giao diện chờ xác minh và nút gửi lại', (
      tester,
    ) async {
      when(
        () => repo.register(
          email: 'verify@example.com',
          password: 'Kanban@2026',
          fullName: 'Người Dùng Mới',
        ),
      ).thenAnswer(
        (_) async => const AuthRegisterResult(
          user: UserProfile(
            id: 'u-1',
            email: 'verify@example.com',
            fullName: 'Người Dùng Mới',
          ),
          requiresEmailVerification: true,
        ),
      );
      when(
        () => repo.resendVerificationEmail('verify@example.com'),
      ).thenAnswer((_) async {});

      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider.value(value: bloc, child: const SignupScreen()),
        ),
      );

      final pending = bloc.stream.firstWhere(
        (s) => s is AuthEmailVerificationRequired,
      );
      bloc.add(
        const AuthSignUpSubmitted(
          email: 'verify@example.com',
          password: 'Kanban@2026',
          fullName: 'Người Dùng Mới',
        ),
      );
      await tester.runAsync(() => pending);
      await tester.pumpAndSettle();

      expect(find.text('Xác minh địa chỉ email'), findsOneWidget);
      expect(find.text('Gửi lại email xác minh'), findsOneWidget);

      final resent = bloc.stream.firstWhere(
        (s) => s is AuthEmailVerificationRequired && s.infoMessage != null,
      );
      await tester.tap(find.text('Gửi lại email xác minh'));
      await tester.runAsync(() => resent);
      await tester.pumpAndSettle();

      verify(
        () => repo.resendVerificationEmail('verify@example.com'),
      ).called(1);
      expect(
        find.textContaining('Đã gửi lại email xác minh'),
        findsOneWidget,
      );
    });
  });
}

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:taks_management_kanban/core/errors/failures.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_event.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_state.dart';
import 'package:taks_management_kanban/features/auth/domain/entities/user_profile.dart';
import 'package:taks_management_kanban/features/auth/domain/repositories/auth_repository.dart';

class MockAuthRepository extends Mock implements AuthRepository {}

void main() {
  late MockAuthRepository mockRepository;
  late AuthBloc authBloc;

  const testUser = UserProfile(
    id: 'user-uuid-123',
    email: 'alex.rivera@acmestudio.io',
    fullName: 'Alex Rivera',
  );

  setUp(() {
    mockRepository = MockAuthRepository();
    authBloc = AuthBloc(repository: mockRepository);
  });

  tearDown(() {
    authBloc.close();
  });

  group('AuthBloc Enhancement Tests', () {
    blocTest<AuthBloc, AuthState>(
      'Facebook mở trình duyệt và xác thực khi app nhận phiên từ callback',
      build: () {
        when(() => mockRepository.signInWithFacebook())
            .thenAnswer((_) async => null);
        when(() => mockRepository.checkCurrentSession())
            .thenAnswer((_) async => testUser);
        return authBloc;
      },
      act: (bloc) async {
        final browserOpened = bloc.stream.firstWhere(
          (state) => state is AuthUnauthenticated,
        );
        bloc.add(const AuthFacebookSignInRequested());
        await browserOpened;
        bloc.add(const AuthCheckRequested());
      },
      expect: () => [
        const AuthLoading(),
        const AuthUnauthenticated(),
        const AuthLoading(),
        const AuthAuthenticated(testUser),
      ],
    );

    group(
      'TC_AUTH_BLOC_001 & TC_AUTH_BLOC_002: AuthUpdatePasswordSubmitted',
      () {
        blocTest<AuthBloc, AuthState>(
          'TC_AUTH_BLOC_001: Phát ra [AuthLoading, AuthUpdatePasswordSuccess] khi cập nhật mật khẩu thành công',
          build: () {
            when(() => mockRepository.updatePassword('newPass1234'))
                .thenAnswer((_) async {});
            return authBloc;
          },
          act: (bloc) =>
              bloc.add(const AuthUpdatePasswordSubmitted('newPass1234')),
          expect: () => [
            const AuthLoading(),
            const AuthUpdatePasswordSuccess(),
          ],
          verify: (_) {
            verify(() => mockRepository.updatePassword('newPass1234'))
                .called(1);
          },
        );

        blocTest<AuthBloc, AuthState>(
          'TC_AUTH_BLOC_002: Phát ra [AuthLoading, AuthFailureState] khi cập nhật mật khẩu thất bại',
          build: () {
            when(() => mockRepository.updatePassword('invalidPass'))
                .thenThrow(const AuthFailure('Liên kết khôi phục đã hết hạn.'));
            return authBloc;
          },
          act: (bloc) =>
              bloc.add(const AuthUpdatePasswordSubmitted('invalidPass')),
          expect: () => [
            const AuthLoading(),
            const AuthFailureState('Liên kết khôi phục đã hết hạn.'),
          ],
          verify: (_) {
            verify(() => mockRepository.updatePassword('invalidPass'))
                .called(1);
          },
        );
      },
    );

    group('TC_AUTH_BLOC_003, TC_AUTH_BLOC_003b, TC_AUTH_BLOC_004: AuthGoogleSignInRequested', () {
      blocTest<AuthBloc, AuthState>(
        'TC_AUTH_BLOC_003: Phát ra [AuthLoading, AuthAuthenticated] khi Google OAuth thành công',
        build: () {
          when(() => mockRepository.signInWithGoogle())
              .thenAnswer((_) async => testUser);
          return authBloc;
        },
        act: (bloc) => bloc.add(const AuthGoogleSignInRequested()),
        expect: () => [const AuthLoading(), const AuthAuthenticated(testUser)],
        verify: (_) {
          verify(() => mockRepository.signInWithGoogle()).called(1);
        },
      );

      blocTest<AuthBloc, AuthState>(
        'TC_AUTH_BLOC_003b: Phát ra [AuthLoading, AuthUnauthenticated] khi Google OAuth mở trình duyệt và trả về null (tránh treo BLoC)',
        build: () {
          when(() => mockRepository.signInWithGoogle())
              .thenAnswer((_) async => null);
          return authBloc;
        },
        act: (bloc) => bloc.add(const AuthGoogleSignInRequested()),
        expect: () => [const AuthLoading(), const AuthUnauthenticated()],
        verify: (_) {
          verify(() => mockRepository.signInWithGoogle()).called(1);
        },
      );

      blocTest<AuthBloc, AuthState>(
        'TC_AUTH_BLOC_004: Phát ra [AuthLoading, AuthFailureState] khi Google OAuth bị hủy hoặc thất bại',
        build: () {
          when(() => mockRepository.signInWithGoogle())
              .thenThrow(const AuthFailure('Người dùng đã hủy đăng nhập.'));
          return authBloc;
        },
        act: (bloc) => bloc.add(const AuthGoogleSignInRequested()),
        expect: () => [
          const AuthLoading(),
          const AuthFailureState('Người dùng đã hủy đăng nhập.'),
        ],
        verify: (_) {
          verify(() => mockRepository.signInWithGoogle()).called(1);
        },
      );
    });

    group('TC_AUTH_BLOC_005, TC_AUTH_BLOC_005b, TC_AUTH_BLOC_006: AuthAppleSignInRequested', () {
      blocTest<AuthBloc, AuthState>(
        'TC_AUTH_BLOC_005: Phát ra [AuthLoading, AuthAuthenticated] khi Apple OAuth thành công',
        build: () {
          when(() => mockRepository.signInWithApple())
              .thenAnswer((_) async => testUser);
          return authBloc;
        },
        act: (bloc) => bloc.add(const AuthAppleSignInRequested()),
        expect: () => [const AuthLoading(), const AuthAuthenticated(testUser)],
        verify: (_) {
          verify(() => mockRepository.signInWithApple()).called(1);
        },
      );

      blocTest<AuthBloc, AuthState>(
        'TC_AUTH_BLOC_005b: Phát ra [AuthLoading, AuthUnauthenticated] khi Apple OAuth mở trình duyệt và trả về null (tránh treo BLoC)',
        build: () {
          when(() => mockRepository.signInWithApple())
              .thenAnswer((_) async => null);
          return authBloc;
        },
        act: (bloc) => bloc.add(const AuthAppleSignInRequested()),
        expect: () => [const AuthLoading(), const AuthUnauthenticated()],
        verify: (_) {
          verify(() => mockRepository.signInWithApple()).called(1);
        },
      );

      blocTest<AuthBloc, AuthState>(
        'TC_AUTH_BLOC_006: Phát ra [AuthLoading, AuthFailureState] khi Apple OAuth thất bại',
        build: () {
          when(() => mockRepository.signInWithApple())
              .thenThrow(const AuthFailure('Đăng nhập Apple thất bại.'));
          return authBloc;
        },
        act: (bloc) => bloc.add(const AuthAppleSignInRequested()),
        expect: () => [
          const AuthLoading(),
          const AuthFailureState('Đăng nhập Apple thất bại.'),
        ],
        verify: (_) {
          verify(() => mockRepository.signInWithApple()).called(1);
        },
      );
    });

    group('TC_AUTH_BLOC_007: AuthForgotPasswordSubmitted', () {
      blocTest<AuthBloc, AuthState>(
        'TC_AUTH_BLOC_007: Phát ra [AuthLoading, AuthForgotPasswordSuccess] khi gửi email thành công',
        build: () {
          when(() => mockRepository.forgotPassword('user@test.com'))
              .thenAnswer((_) async {});
          return authBloc;
        },
        act: (bloc) =>
            bloc.add(const AuthForgotPasswordSubmitted('user@test.com')),
        expect: () => [const AuthLoading(), const AuthForgotPasswordSuccess()],
        verify: (_) {
          verify(() => mockRepository.forgotPassword('user@test.com'))
              .called(1);
        },
      );

      blocTest<AuthBloc, AuthState>(
        'Phát ra [AuthLoading, AuthFailureState] khi gửi email thất bại',
        build: () {
          when(
            () => mockRepository.forgotPassword('unknown@test.com'),
          ).thenThrow(const AuthFailure('Email không tồn tại trên hệ thống.'));
          return authBloc;
        },
        act: (bloc) =>
            bloc.add(const AuthForgotPasswordSubmitted('unknown@test.com')),
        expect: () => [
          const AuthLoading(),
          const AuthFailureState('Email không tồn tại trên hệ thống.'),
        ],
      );
    });

    group('TC_AUTH_BLOC_008: AuthLogoutRequested', () {
      blocTest<AuthBloc, AuthState>(
        'TC_AUTH_BLOC_008: Phát ra [AuthLoading, AuthUnauthenticated] khi đăng xuất thành công',
        build: () {
          when(() => mockRepository.logout()).thenAnswer((_) async {});
          return authBloc;
        },
        act: (bloc) => bloc.add(const AuthLogoutRequested()),
        expect: () => [const AuthLoading(), const AuthUnauthenticated()],
        verify: (_) {
          verify(() => mockRepository.logout()).called(1);
        },
      );
    });
  });
}

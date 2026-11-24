import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:taks_management_kanban/core/errors/failures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_event.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_state.dart';
import 'package:taks_management_kanban/features/auth/domain/entities/auth_register_result.dart';
import 'package:taks_management_kanban/features/auth/domain/entities/user_profile.dart';
import 'package:taks_management_kanban/features/auth/domain/repositories/auth_repository.dart';

class MockAuthRepository extends Mock implements AuthRepository {}

void main() {
  late MockAuthRepository mockRepository;
  late AuthBloc authBloc;

  const savedUser = UserProfile(
    id: 'persisted-uuid-789',
    email: 'persisted@acmestudio.io',
    fullName: 'Persisted User',
  );

  const nextUser = UserProfile(id: 'account-b', email: 'b@example.test');

  const oldActions = <String, AuthEvent>{
    'kiểm tra phiên': AuthCheckRequested(),
    'đăng nhập': AuthLoginSubmitted(
      email: 'a@example.test',
      password: 'pass-a',
    ),
    'đăng ký': AuthSignUpSubmitted(
      email: 'a@example.test',
      password: 'pass-a',
      fullName: 'A',
    ),
    'Google': AuthGoogleSignInRequested(),
    'Apple': AuthAppleSignInRequested(),
    'quên mật khẩu': AuthForgotPasswordSubmitted('a@example.test'),
    'đổi mật khẩu': AuthUpdatePasswordSubmitted('pass-new'),
    'đăng xuất': AuthLogoutRequested(),
  };

  for (final entry in oldActions.entries) {
    late Completer<UserProfile?> pending;
    late Completer<void> started;
    blocTest<AuthBloc, AuthState>(
      'RA-04C: Kết quả ${entry.key} cũ không thay trạng thái tài khoản mới',
      build: () {
        pending = Completer<UserProfile?>();
        started = Completer<void>();
        Future<UserProfile?> waitForOld() {
          started.complete();
          return pending.future;
        }

        when(() => mockRepository.checkCurrentSession())
            .thenAnswer((_) => waitForOld());
        when(
          () =>
              mockRepository.login(email: 'a@example.test', password: 'pass-a'),
        ).thenAnswer((_) async => (await waitForOld())!);
        when(
          () => mockRepository.register(
            email: 'a@example.test',
            password: 'pass-a',
            fullName: 'A',
          ),
        ).thenAnswer(
          (_) async => AuthRegisterResult(
            user: (await waitForOld())!,
            requiresEmailVerification: false,
          ),
        );
        when(() => mockRepository.signInWithGoogle())
            .thenAnswer((_) => waitForOld());
        when(() => mockRepository.signInWithApple())
            .thenAnswer((_) => waitForOld());
        when(() => mockRepository.forgotPassword('a@example.test'))
            .thenAnswer((_) async {
              await waitForOld();
            });
        when(() => mockRepository.updatePassword('pass-new'))
            .thenAnswer((_) async {
              await waitForOld();
            });
        when(() => mockRepository.logout()).thenAnswer((_) async {
          await waitForOld();
        });
        when(
          () =>
              mockRepository.login(email: 'b@example.test', password: 'pass-b'),
        ).thenAnswer((_) async => nextUser);
        return authBloc;
      },
      act: (bloc) async {
        bloc.add(entry.value);
        await started.future;
        final authenticated = bloc.stream.firstWhere(
          (state) => state is AuthAuthenticated && state.user == nextUser,
        );
        bloc.add(
          const AuthLoginSubmitted(email: 'b@example.test', password: 'pass-b'),
        );
        await authenticated;
        pending.complete(
          entry.key == 'Google' || entry.key == 'Apple' ? null : savedUser,
        );
      },
      expect: () => [const AuthLoading(), const AuthAuthenticated(nextUser)],
    );
  }

  blocTest<AuthBloc, AuthState>(
    'RA-04C: Lỗi đăng nhập đến sau đăng xuất không ghi đè trạng thái',
    build: () {
      return AuthBloc(repository: mockRepository);
    },
    act: (bloc) async {
      final pending = Completer<UserProfile>();
      final started = Completer<void>();
      when(
        () => mockRepository.login(email: 'a@example.test', password: 'pass-a'),
      ).thenAnswer((_) {
        started.complete();
        return pending.future;
      });
      when(() => mockRepository.logout()).thenAnswer((_) async {});
      bloc.add(
        const AuthLoginSubmitted(email: 'a@example.test', password: 'pass-a'),
      );
      await started.future;
      final loggedOut = bloc.stream.firstWhere(
        (state) => state is AuthUnauthenticated,
      );
      bloc.add(const AuthLogoutRequested());
      await loggedOut;
      pending.completeError(const AuthFailure('Lỗi của yêu cầu cũ.'));
    },
    expect: () => [const AuthLoading(), const AuthUnauthenticated()],
  );

  test(
    'RA-04C: Yêu cầu khác loại gửi liền nhau giữ kết quả yêu cầu sau',
    () async {
      final pending = Completer<UserProfile>();
      when(
        () => mockRepository.login(email: 'a@example.test', password: 'pass-a'),
      ).thenAnswer((_) => pending.future);
      when(() => mockRepository.checkCurrentSession())
          .thenAnswer((_) async => nextUser);
      final authenticated = authBloc.stream.firstWhere(
        (state) => state is AuthAuthenticated && state.user == nextUser,
      );
      authBloc.add(
        const AuthLoginSubmitted(email: 'a@example.test', password: 'pass-a'),
      );
      authBloc.add(const AuthCheckRequested());
      await authenticated;
      pending.complete(savedUser);
      await authBloc.close();
      expect(authBloc.state, const AuthAuthenticated(nextUser));
    },
  );

  setUp(() {
    mockRepository = MockAuthRepository();
    authBloc = AuthBloc(repository: mockRepository);
  });

  tearDown(() {
    authBloc.close();
  });

  group('TC_AUTH_004: Tu dong kiem tra va duy tri phien dang nhap', () {
    blocTest<AuthBloc, AuthState>(
      'Phat ra [AuthLoading, AuthAuthenticated] khi co phien dang nhap hop le da luu',
      build: () {
        when(() => mockRepository.checkCurrentSession())
            .thenAnswer((_) async => savedUser);
        return authBloc;
      },
      act: (bloc) => bloc.add(const AuthCheckRequested()),
      expect: () => [const AuthLoading(), const AuthAuthenticated(savedUser)],
      verify: (_) {
        verify(() => mockRepository.checkCurrentSession()).called(1);
      },
    );

    blocTest<AuthBloc, AuthState>(
      'Phat ra [AuthLoading, AuthUnauthenticated] khi chua tung dang nhap hoac phien da het han',
      build: () {
        when(() => mockRepository.checkCurrentSession())
            .thenAnswer((_) async => null);
        return authBloc;
      },
      act: (bloc) => bloc.add(const AuthCheckRequested()),
      expect: () => [const AuthLoading(), const AuthUnauthenticated()],
      verify: (_) {
        verify(() => mockRepository.checkCurrentSession()).called(1);
      },
    );
  });
}

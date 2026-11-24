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

  group('TC_AUTH_001: Dang nhap thanh cong', () {
    blocTest<AuthBloc, AuthState>(
      'Phat ra [AuthLoading, AuthAuthenticated] khi dang nhap thanh cong voi email va mat khau dung',
      build: () {
        when(
          () => mockRepository.login(
            email: 'alex.rivera@acmestudio.io',
            password: 'password123',
          ),
        ).thenAnswer((_) async => testUser);
        return authBloc;
      },
      act: (bloc) => bloc.add(
        const AuthLoginSubmitted(
          email: 'alex.rivera@acmestudio.io',
          password: 'password123',
        ),
      ),
      expect: () => [const AuthLoading(), const AuthAuthenticated(testUser)],
      verify: (_) {
        verify(
          () => mockRepository.login(
            email: 'alex.rivera@acmestudio.io',
            password: 'password123',
          ),
        ).called(1);
      },
    );
  });

  group('TC_AUTH_002: Dang nhap that bai', () {
    blocTest<AuthBloc, AuthState>(
      'Phat ra [AuthLoading, AuthFailureState] khi sai mat khau hoac tai khoan khong ton tai',
      build: () {
        when(
          () => mockRepository.login(
            email: 'alex.rivera@acmestudio.io',
            password: 'wrong_password',
          ),
        ).thenThrow(const AuthFailure('Email hoặc mật khẩu không chính xác.'));
        return authBloc;
      },
      act: (bloc) => bloc.add(
        const AuthLoginSubmitted(
          email: 'alex.rivera@acmestudio.io',
          password: 'wrong_password',
        ),
      ),
      expect: () => [
        const AuthLoading(),
        const AuthFailureState('Email hoặc mật khẩu không chính xác.'),
      ],
      verify: (_) {
        verify(
          () => mockRepository.login(
            email: 'alex.rivera@acmestudio.io',
            password: 'wrong_password',
          ),
        ).called(1);
      },
    );
  });
}

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:taks_management_kanban/core/errors/failures.dart';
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

  const newRegisteredUser = UserProfile(
    id: 'new-uuid-456',
    email: 'newuser@acmestudio.io',
    fullName: 'New User',
  );

  setUp(() {
    mockRepository = MockAuthRepository();
    authBloc = AuthBloc(repository: mockRepository);
  });

  tearDown(() {
    authBloc.close();
  });

  group('TC_AUTH_003: Dang ky tai khoan moi', () {
    blocTest<AuthBloc, AuthState>(
      'Phat ra [AuthLoading, AuthAuthenticated] khi dang ky thanh cong tai khoan moi',
      build: () {
        when(
          () => mockRepository.register(
            email: 'newuser@acmestudio.io',
            password: 'password123',
            fullName: 'New User',
          ),
        ).thenAnswer(
          (_) async => const AuthRegisterResult(
            user: newRegisteredUser,
            requiresEmailVerification: false,
          ),
        );
        return authBloc;
      },
      act: (bloc) => bloc.add(
        const AuthSignUpSubmitted(
          email: 'newuser@acmestudio.io',
          password: 'password123',
          fullName: 'New User',
        ),
      ),
      expect: () => [
        const AuthLoading(),
        const AuthAuthenticated(newRegisteredUser),
      ],
      verify: (_) {
        verify(
          () => mockRepository.register(
            email: 'newuser@acmestudio.io',
            password: 'password123',
            fullName: 'New User',
          ),
        ).called(1);
      },
    );

    blocTest<AuthBloc, AuthState>(
      'Phat ra [AuthLoading, AuthFailureState] khi dang ky voi email da ton tai',
      build: () {
        when(
          () => mockRepository.register(
            email: 'existing@acmestudio.io',
            password: 'password123',
            fullName: 'Existing User',
          ),
        ).thenThrow(
          const AuthFailure('Email này đã được đăng ký trên hệ thống.'),
        );
        return authBloc;
      },
      act: (bloc) => bloc.add(
        const AuthSignUpSubmitted(
          email: 'existing@acmestudio.io',
          password: 'password123',
          fullName: 'Existing User',
        ),
      ),
      expect: () => [
        const AuthLoading(),
        const AuthFailureState('Email này đã được đăng ký trên hệ thống.'),
      ],
      verify: (_) {
        verify(
          () => mockRepository.register(
            email: 'existing@acmestudio.io',
            password: 'password123',
            fullName: 'Existing User',
          ),
        ).called(1);
      },
    );
  });
}

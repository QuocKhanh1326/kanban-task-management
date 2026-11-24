import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;
import 'package:taks_management_kanban/core/errors/failures.dart';
import 'package:taks_management_kanban/core/theme/app_theme.dart';
import 'package:taks_management_kanban/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:taks_management_kanban/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:taks_management_kanban/features/auth/domain/entities/auth_session_change.dart';
import 'package:taks_management_kanban/features/auth/domain/repositories/auth_repository.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:taks_management_kanban/features/auth/presentation/screens/forgot_password_screen.dart';
import 'package:taks_management_kanban/features/auth/presentation/screens/reset_password_screen.dart';

class _MockAuthRemote extends Mock implements AuthRemoteDataSource {}

class _MockAuthRepo extends Mock implements AuthRepository {}

void main() {
  group('AuthRepositoryImpl.verifyRecoveryOtp', () {
    late _MockAuthRemote remote;
    late StreamController<sb.AuthState> authStream;
    late AuthRepositoryImpl repo;

    setUp(() {
      remote = _MockAuthRemote();
      authStream = StreamController<sb.AuthState>.broadcast();
      when(() => remote.authStateChanges).thenAnswer((_) => authStream.stream);
      repo = AuthRepositoryImpl(remoteDataSource: remote);
    });

    tearDown(() async {
      await authStream.close();
    });

    test('Từ chối mã OTP không đủ 6–8 chữ số mà không gọi máy chủ', () async {
      await expectLater(
        repo.verifyRecoveryOtp(email: 'user@example.com', otp: '12345'),
        throwsA(isA<AuthFailure>()),
      );
      await expectLater(
        repo.verifyRecoveryOtp(email: 'user@example.com', otp: 'abcdef'),
        throwsA(isA<AuthFailure>()),
      );
      verifyNever(
        () => remote.verifyRecoveryOtp(
          email: any(named: 'email'),
          token: any(named: 'token'),
        ),
      );
    });

    test('Xác minh OTP hợp lệ và chặn sự kiện signedIn nhảy sớm sang Dashboard', () async {
      final emitted = <AuthSessionChange>[];
      final sub = repo.sessionChanges.listen(emitted.add);
      addTearDown(sub.cancel);

      final user = sb.User(
        id: 'u-1',
        appMetadata: const {},
        userMetadata: const {},
        aud: 'authenticated',
        createdAt: '2026-11-23T00:00:00Z',
        email: 'user@example.com',
      );
      when(
        () => remote.verifyRecoveryOtp(
          email: 'user@example.com',
          token: '123456',
        ),
      ).thenAnswer((_) async {
        authStream.add(
          sb.AuthState(sb.AuthChangeEvent.signedIn, null),
        );
        return sb.AuthResponse(user: user);
      });

      await repo.verifyRecoveryOtp(email: ' user@example.com ', otp: ' 123456 ');
      await pumpEventQueue();

      expect(emitted, isEmpty);
      verify(
        () => remote.verifyRecoveryOtp(
          email: 'user@example.com',
          token: '123456',
        ),
      ).called(1);
    });

    test('Ánh xạ lỗi OTP hết hạn sang AuthFailure tiếng Việt', () async {
      when(
        () => remote.verifyRecoveryOtp(
          email: 'user@example.com',
          token: '654321',
        ),
      ).thenThrow(const sb.AuthException('Token has expired or is invalid'));

      await expectLater(
        repo.verifyRecoveryOtp(email: 'user@example.com', otp: '654321'),
        throwsA(
          isA<AuthFailure>().having(
            (e) => e.message,
            'message',
            contains('không đúng hoặc đã hết hạn'),
          ),
        ),
      );
    });
  });

  group('ForgotPasswordScreen luồng OTP', () {
    testWidgets(
      'Gửi email -> nhập mã OTP 6 chữ số -> chuyển thẳng sang ResetPasswordScreen',
      (tester) async {
        final repo = _MockAuthRepo();
        when(() => repo.forgotPassword(any())).thenAnswer((_) async {});
        when(
          () => repo.verifyRecoveryOtp(
            email: any(named: 'email'),
            otp: any(named: 'otp'),
          ),
        ).thenAnswer((_) async {});
        final bloc = AuthBloc(repository: repo);
        addTearDown(bloc.close);

        await tester.pumpWidget(
          BlocProvider.value(
            value: bloc,
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const ForgotPasswordScreen(),
            ),
          ),
        );

        await tester.enterText(
          find.byType(TextFormField),
          'khanh@example.com',
        );
        await tester.tap(find.text('Gửi mã xác nhận'));
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pumpAndSettle();

        expect(find.text('Nhập mã xác nhận (OTP)'), findsOneWidget);
        verify(() => repo.forgotPassword('khanh@example.com')).called(1);

        // Nhập OTP sai định dạng -> báo lỗi cục bộ
        await tester.enterText(find.byType(TextFormField), '123');
        await tester.tap(find.text('Xác nhận mã'));
        await tester.pump();
        expect(
          find.text('Mã xác nhận phải gồm từ 6 đến 8 chữ số.'),
          findsOneWidget,
        );

        // Nhập OTP hợp lệ -> gọi verifyRecoveryOtp và chuyển sang ResetPasswordScreen
        await tester.enterText(find.byType(TextFormField), '123456');
        await tester.tap(find.text('Xác nhận mã'));
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pumpAndSettle();

        verify(
          () => repo.verifyRecoveryOtp(
            email: 'khanh@example.com',
            otp: '123456',
          ),
        ).called(1);
        expect(find.byType(ResetPasswordScreen), findsOneWidget);
      },
    );
  });
}

import 'dart:async';
import 'dart:io';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthState;
import 'package:taks_management_kanban/core/errors/failures.dart';
import 'package:taks_management_kanban/features/auth/presentation/validation/auth_validators.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_event.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_state.dart';
import 'package:taks_management_kanban/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:taks_management_kanban/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:taks_management_kanban/features/auth/presentation/screens/login_screen.dart';
import 'package:taks_management_kanban/features/auth/presentation/screens/reset_password_screen.dart';

class MockAuthRemoteDataSource extends Mock implements AuthRemoteDataSource {}

class MockUser extends Mock implements User {}

class FakeUserResponse extends Fake implements UserResponse {}

class MockAuthBloc extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

class FakeAuthEvent extends Fake implements AuthEvent {}

void main() {
  setUpAll(() {
    registerFallbackValue(FakeAuthEvent());
  });

  group('Adversarial & Boundary Stress Tests for Auth Enhancement', () {
    // -------------------------------------------------------------
    // NHOM 1: KIEM THU BIEN CHO VALIDATORS (PASSWORD & CONFIRM)
    // -------------------------------------------------------------
    group('Nhom 1: Boundary & Adversarial Strings cho AuthValidators', () {
      test('TC_STRESS_VAL_001: Mật khẩu null và rỗng bị từ chối với thông báo chuẩn', () {
        expect(
          AuthValidators.validatePassword(null),
          equals('Vui lòng nhập mật khẩu.'),
        );
        expect(
          AuthValidators.validatePassword(''),
          equals('Vui lòng nhập mật khẩu.'),
        );
      });

      test('TC_STRESS_VAL_002: Các độ dài mật khẩu từ 1 đến 5 ký tự đều bị từ chối', () {
        const boundaryUnderMin = ['a', 'ab', 'abc', '1234', '12345'];
        for (final pwd in boundaryUnderMin) {
          expect(
            AuthValidators.validatePassword(pwd),
            equals('Mật khẩu phải có ít nhất 6 ký tự.'),
            reason: 'Độ dài ${pwd.length} phải bị chặn',
          );
        }
      });

      test('TC_STRESS_VAL_003: Đúng 6 ký tự (ngưỡng biên tối thiểu) được chấp nhận', () {
        const exactBoundary = ['123456', 'abcdef', 'A1@b2#', '______'];
        for (final pwd in exactBoundary) {
          expect(
            AuthValidators.validatePassword(pwd),
            isNull,
            reason: 'Độ dài ${pwd.length} phải được chấp nhận',
          );
        }
      });

      test('TC_STRESS_VAL_004: Chuỗi cực dài (100 ký tự và 1000 ký tự) không gây tràn bộ nhớ hoặc lỗi regex', () {
        final longPassword100 = 'A' * 100;
        final longPassword1000 = 'Secur3!P@ss' * 100; // 1100 ky tu

        expect(AuthValidators.validatePassword(longPassword100), isNull);
        expect(AuthValidators.validatePassword(longPassword1000), isNull);
      });

      test('TC_STRESS_VAL_005: Ký tự đặc biệt nguy hiểm và Unicode Tiếng Việt có dấu', () {
        const adversarialStrings = [
          '!@#\$%^&*()_+-=[]{}|;\':",./<>?~`',
          'MậtKhẩuBảoMật2026!@#',
          'TiếngViệtCóDấuHợpLệ123',
          '<script>alert("xss")</script>',
          'SELECT * FROM users WHERE 1=1;',
        ];
        for (final str in adversarialStrings) {
          expect(AuthValidators.validatePassword(str), isNull);
        }
      });

      test('TC_STRESS_VAL_006: Emoji trong mật khẩu được xử lý an toàn', () {
        const emojiPassword = '🔑🔒🛡️🔐✨🚀';
        expect(AuthValidators.validatePassword(emojiPassword), isNull);
      });

      test('TC_STRESS_VAL_007: Xác nhận mật khẩu null và rỗng bị từ chối', () {
        expect(
          AuthValidators.validateConfirmPassword(null, 'validPass123'),
          equals('Vui lòng xác nhận mật khẩu.'),
        );
        expect(
          AuthValidators.validateConfirmPassword('', 'validPass123'),
          equals('Vui lòng xác nhận mật khẩu.'),
        );
      });

      test('TC_STRESS_VAL_008: Xác nhận mật khẩu < 6 ký tự ưu tiên thông báo độ dài', () {
        expect(
          AuthValidators.validateConfirmPassword('12345', '123456'),
          equals('Mật khẩu phải có ít nhất 6 ký tự.'),
        );
      });

      test(
        'TC_STRESS_VAL_009: So sánh phân biệt hoa thường (Case-sensitivity)',
        () {
          expect(
            AuthValidators.validateConfirmPassword(
              'SecretPassword123',
              'secretpassword123',
            ),
            equals('Mật khẩu xác nhận không khớp.'),
          );
        },
      );

      test('TC_STRESS_VAL_010: Khác biệt dấu cách ở đầu hoặc cuối bị phát hiện không trùng', () {
        expect(
          AuthValidators.validateConfirmPassword(
            'validPassword123 ',
            'validPassword123',
          ),
          equals('Mật khẩu xác nhận không khớp.'),
        );
        expect(
          AuthValidators.validateConfirmPassword(
            ' validPassword123',
            'validPassword123',
          ),
          equals('Mật khẩu xác nhận không khớp.'),
        );
      });

      test(
        'TC_STRESS_VAL_011: Chuỗi con (Prefix/Suffix) khác biệt bị chặn',
        () {
          expect(
            AuthValidators.validateConfirmPassword(
              'validPassword',
              'validPassword123',
            ),
            equals('Mật khẩu xác nhận không khớp.'),
          );
          expect(
            AuthValidators.validateConfirmPassword(
              '123validPassword',
              'validPassword',
            ),
            equals('Mật khẩu xác nhận không khớp.'),
          );
        },
      );

      test(
        'TC_STRESS_VAL_012: Trùng khớp chuỗi dài, ký tự đặc biệt và emoji',
        () {
          final longStr = 'SuperSecureP@ssw0rd!#\$%' * 5;
          expect(
            AuthValidators.validateConfirmPassword(longStr, longStr),
            isNull,
          );

          const emojiStr = '🔑🔒🛡️🔐✨🚀2026';
          expect(
            AuthValidators.validateConfirmPassword(emojiStr, emojiStr),
            isNull,
          );
        },
      );
    });

    // -------------------------------------------------------------
    // NHOM 2: CHONG DOUBLE-SUBMIT VA TRANG THAI LOADING
    // -------------------------------------------------------------
    group(
      'Nhom 2: Chống Double-Submit và Trạng thái Loading trên Giao diện',
      () {
        late MockAuthBloc mockBloc;

        setUp(() {
          mockBloc = MockAuthBloc();
        });

        Widget makeTestableWidget(Widget child) {
          return MaterialApp(
            home: BlocProvider<AuthBloc>.value(value: mockBloc, child: child),
          );
        }

        testWidgets(
          'TC_STRESS_UI_001: ResetPasswordScreen vô hiệu hóa nút và hiện CircularProgressIndicator khi AuthLoading',
          (tester) async {
            when(() => mockBloc.state).thenReturn(const AuthLoading());

            await tester.pumpWidget(
              makeTestableWidget(const ResetPasswordScreen()),
            );
            await tester.pump();

            // 1. Phai tim thay CircularProgressIndicator
            expect(find.byType(CircularProgressIndicator), findsOneWidget);

            // 2. Chu "Cap nhat mat khau" khong xuat hien vi da bi thay bang spinner
            expect(find.text('Cập nhật mật khẩu'), findsNothing);

            // 3. Bam vao Container/InkWell khong gay bat ky event nao
            await tester.tap(find.byType(CircularProgressIndicator));
            await tester.pump();

            verifyNever(() => mockBloc.add(any()));
          },
        );

        testWidgets(
          'TC_STRESS_UI_002: Double tap lien tuc khi dang loading khong phat sinh event du thua',
          (tester) async {
            when(() => mockBloc.state).thenReturn(const AuthLoading());

            await tester.pumpWidget(
              makeTestableWidget(const ResetPasswordScreen()),
            );
            await tester.pump();

            // Tap lien tuc 5 lan vao vi tri spinner/nut dang loading
            for (int i = 0; i < 5; i++) {
              await tester.tap(find.byType(CircularProgressIndicator));
              await tester.pump(const Duration(milliseconds: 50));
            }

            verifyNever(() => mockBloc.add(any()));
          },
        );

        testWidgets(
          'TC_STRESS_UI_003: Nut duoc kich hoat tro lai sau khi loi (AuthFailureState)',
          (tester) async {
            when(() => mockBloc.state).thenReturn(
              const AuthFailureState(
                'Mật khẩu mới không được trùng với mật khẩu cũ.',
              ),
            );

            await tester.pumpWidget(
              makeTestableWidget(const ResetPasswordScreen()),
            );
            await tester.pumpAndSettle();

            // Nut va chu quay lai binh thuong
            expect(find.text('Cập nhật mật khẩu'), findsOneWidget);
            expect(find.byType(CircularProgressIndicator), findsNothing);

            // Nhap form hop le
            final fields = find.byType(TextFormField);
            await tester.enterText(fields.at(0), 'ValidPass@123');
            await tester.enterText(fields.at(1), 'ValidPass@123');
            await tester.tap(find.text('Cập nhật mật khẩu'));
            await tester.pumpAndSettle();

            // Goi dung 1 lan event
            verify(
              () => mockBloc.add(
                const AuthUpdatePasswordSubmitted('ValidPass@123'),
              ),
            ).called(1);
          },
        );

        testWidgets(
          'TC_STRESS_UI_004: Các nút đăng nhập đang hiển thị bị khóa khi đang tải',
          (tester) async {
            when(() => mockBloc.state).thenReturn(const AuthLoading());

            await tester.pumpWidget(makeTestableWidget(const LoginScreen()));
            await tester.pump();

            // Bam nut Google -> bi vo hieu hoa (onPressed == null)
            await tester.tap(find.text('Google'));
            await tester.pump();

            if (const bool.fromEnvironment('ENABLE_APPLE_LOGIN')) {
              await tester.tap(find.text('Apple'));
              await tester.pump();
            } else {
              expect(find.text('Apple'), findsNothing);
            }

            // Khong co event OAuth nao duoc gui di
            verifyNever(() => mockBloc.add(any()));
          },
        );
      },
    );

    // -------------------------------------------------------------
    // NHOM 3: ANH XA NGOAI LE VA MA LOI GOTRUE AUTH TRONG REPOSITORY
    // -------------------------------------------------------------
    group('Nhom 3: Ngoại lệ SDK GoTrue và Ánh xạ lỗi tiếng Việt', () {
      late MockAuthRemoteDataSource mockRemoteDataSource;
      late AuthRepositoryImpl repository;

      setUp(() {
        mockRemoteDataSource = MockAuthRemoteDataSource();
        repository = AuthRepositoryImpl(remoteDataSource: mockRemoteDataSource);
      });

      test('TC_STRESS_REPO_001: Trùng mật khẩu cũ dạng "should be different" chuyển đổi sang tiếng Việt chuẩn', () async {
        when(() => mockRemoteDataSource.updatePassword(any())).thenThrow(
          const AuthException(
            'New password should be different from the old password.',
          ),
        );

        expect(
          () => repository.updatePassword('samePassword123'),
          throwsA(
            isA<AuthFailure>().having(
              (e) => e.message,
              'message',
              'Mật khẩu mới không được trùng với mật khẩu cũ.',
            ),
          ),
        );
      });

      test('TC_STRESS_REPO_002: Trùng mật khẩu cũ dạng "same as old" chuyển đổi sang tiếng Việt chuẩn', () async {
        when(() => mockRemoteDataSource.updatePassword(any())).thenThrow(
          const AuthException('Password cannot be the same as old password.'),
        );

        expect(
          () => repository.updatePassword('samePassword123'),
          throwsA(
            isA<AuthFailure>().having(
              (e) => e.message,
              'message',
              'Mật khẩu mới không được trùng với mật khẩu cũ.',
            ),
          ),
        );
      });

      test('TC_STRESS_REPO_003: Ngoại lệ mật khẩu yếu (Weak password) chuyển đổi sang tiếng Việt chuẩn', () async {
        when(() => mockRemoteDataSource.updatePassword(any())).thenThrow(
          const AuthException(
            'Password is too weak: must contain at least 1 digit.',
          ),
        );

        expect(
          () => repository.updatePassword('noDigits'),
          throwsA(
            isA<AuthFailure>().having(
              (e) => e.message,
              'message',
              'Mật khẩu quá yếu. Vui lòng dùng ít nhất 8 ký tự gồm chữ hoa, chữ thường, chữ số và ký tự đặc biệt.',
            ),
          ),
        );
      });

      test('TC_STRESS_REPO_004: Ngoại lệ mạng SocketException chuyển đổi thành ServerFailure tiếng Việt', () async {
        when(() => mockRemoteDataSource.updatePassword(any())).thenThrow(
          const SocketException('Failed host lookup: db.supabase.co'),
        );

        expect(
          () => repository.updatePassword('validPass123'),
          throwsA(
            isA<ServerFailure>().having(
              (e) => e.message,
              'message',
              'Lỗi kết nối tới hệ thống Supabase. Vui lòng thử lại.',
            ),
          ),
        );
      });

      test('TC_STRESS_REPO_005: Ngoại lệ TimeoutException chuyển đổi thành ServerFailure tiếng Việt', () async {
        when(() => mockRemoteDataSource.updatePassword(any()))
            .thenThrow(TimeoutException('Connection timed out after 10000ms'));

        expect(
          () => repository.updatePassword('validPass123'),
          throwsA(
            isA<ServerFailure>().having(
              (e) => e.message,
              'message',
              'Lỗi kết nối tới hệ thống Supabase. Vui lòng thử lại.',
            ),
          ),
        );
      });

      test('TC_STRESS_REPO_006: Ngoại lệ mạng trong signInWithGoogle chuyển đổi thành ServerFailure', () async {
        when(() => mockRemoteDataSource.signInWithGoogle())
            .thenThrow(const SocketException('Network is unreachable'));

        expect(
          () => repository.signInWithGoogle(),
          throwsA(
            isA<ServerFailure>().having(
              (e) => e.message,
              'message',
              'Lỗi kết nối tới hệ thống Supabase. Vui lòng thử lại.',
            ),
          ),
        );
      });

      test('TC_STRESS_REPO_007: Ngoại lệ mạng trong signInWithApple chuyển đổi thành ServerFailure', () async {
        when(() => mockRemoteDataSource.signInWithApple())
            .thenThrow(const SocketException('Network is unreachable'));

        expect(
          () => repository.signInWithApple(),
          throwsA(
            isA<ServerFailure>().having(
              (e) => e.message,
              'message',
              'Lỗi kết nối tới hệ thống Supabase. Vui lòng thử lại.',
            ),
          ),
        );
      });

      test('TC_STRESS_REPO_008: Failure ném trực tiếp được rethrow không bị bọc lại', () async {
        when(() => mockRemoteDataSource.updatePassword(any()))
            .thenThrow(const AuthFailure('Lỗi kiểm tra quyền tùy chỉnh.'));

        expect(
          () => repository.updatePassword('pass123'),
          throwsA(
            isA<AuthFailure>().having(
              (e) => e.message,
              'message',
              'Lỗi kiểm tra quyền tùy chỉnh.',
            ),
          ),
        );
      });
    });
  });
}

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_event.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_state.dart';
import 'package:taks_management_kanban/core/widgets/kanban_logo.dart';
import 'package:taks_management_kanban/features/auth/presentation/screens/login_screen.dart';
import 'package:taks_management_kanban/features/auth/presentation/screens/reset_password_screen.dart';

class MockAuthBloc extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

class FakeAuthEvent extends Fake implements AuthEvent {}

void main() {
  late MockAuthBloc mockAuthBloc;

  setUpAll(() {
    registerFallbackValue(FakeAuthEvent());
  });

  setUp(() {
    mockAuthBloc = MockAuthBloc();
    when(() => mockAuthBloc.state).thenReturn(const AuthInitial());
  });

  Widget buildResetPasswordScreen() {
    return MaterialApp(
      home: BlocProvider<AuthBloc>.value(
        value: mockAuthBloc,
        child: const ResetPasswordScreen(),
      ),
    );
  }

  Widget buildLoginScreen() {
    return MaterialApp(
      home: BlocProvider<AuthBloc>.value(
        value: mockAuthBloc,
        child: const LoginScreen(),
      ),
    );
  }

  group('ResetPasswordScreen & Social Auth Widget Tests', () {
    testWidgets(
      'TC_AUTH_UI_001: ResetPasswordScreen hiển thị đầy đủ tiêu đề, các trường và nút',
      (tester) async {
        await tester.pumpWidget(buildResetPasswordScreen());
        await tester.pumpAndSettle();

        expect(find.byType(KanbanLogo), findsOneWidget);
        expect(find.text('Đặt lại mật khẩu mới'), findsOneWidget);
        expect(find.text('MẬT KHẨU MỚI'), findsOneWidget);
        expect(find.text('XÁC NHẬN MẬT KHẨU'), findsOneWidget);
        expect(find.text('Cập nhật mật khẩu'), findsOneWidget);
        expect(find.byType(TextFormField), findsNWidgets(2));
      },
    );

    testWidgets(
      'TC_AUTH_UI_002: Nút mắt ẩn/hiện mật khẩu toggle obscureText độc lập',
      (tester) async {
        await tester.pumpWidget(buildResetPasswordScreen());
        await tester.pumpAndSettle();

        var fields = tester
            .widgetList<TextField>(find.byType(TextField))
            .toList();
        expect(fields[0].obscureText, isTrue);
        expect(fields[1].obscureText, isTrue);
        expect(find.byIcon(Icons.visibility_off_outlined), findsNWidgets(2));

        // Bấm nút mắt của trường mật khẩu mới
        await tester.tap(find.byIcon(Icons.visibility_off_outlined).first);
        await tester.pumpAndSettle();

        fields = tester.widgetList<TextField>(find.byType(TextField)).toList();
        expect(fields[0].obscureText, isFalse);
        expect(fields[1].obscureText, isTrue);
        expect(find.byIcon(Icons.visibility_outlined), findsOneWidget);
        expect(find.byIcon(Icons.visibility_off_outlined), findsOneWidget);

        // Bấm nút mắt của trường xác nhận
        await tester.tap(find.byIcon(Icons.visibility_off_outlined).first);
        await tester.pumpAndSettle();

        fields = tester.widgetList<TextField>(find.byType(TextField)).toList();
        expect(fields[0].obscureText, isFalse);
        expect(fields[1].obscureText, isFalse);
        expect(find.byIcon(Icons.visibility_outlined), findsNWidgets(2));
      },
    );

    testWidgets(
      'TC_AUTH_UI_003: Validation chặn submit khi mật khẩu ngắn hoặc không trùng khớp',
      (tester) async {
        await tester.pumpWidget(buildResetPasswordScreen());
        await tester.pumpAndSettle();

        final textFormFields = find.byType(TextFormField);

        // Nhập mật khẩu ngắn 3 ký tự
        await tester.enterText(textFormFields.at(0), '123');
        await tester.enterText(textFormFields.at(1), '123');
        await tester.tap(find.text('Cập nhật mật khẩu'));
        await tester.pumpAndSettle();

        expect(
          find.text('Mật khẩu phải có ít nhất 8 ký tự.'),
          findsNWidgets(2),
        );
        verifyNever(() => mockAuthBloc.add(any()));

        // Nhập mật khẩu không khớp
        await tester.enterText(textFormFields.at(0), 'Password@123');
        await tester.enterText(textFormFields.at(1), 'Different@123');
        await tester.tap(find.text('Cập nhật mật khẩu'));
        await tester.pumpAndSettle();

        expect(find.text('Mật khẩu xác nhận không khớp.'), findsOneWidget);
        verifyNever(() => mockAuthBloc.add(any()));
      },
    );

    testWidgets(
      'TC_AUTH_UI_004: Submit form hợp lệ kích hoạt AuthUpdatePasswordSubmitted',
      (tester) async {
        await tester.pumpWidget(buildResetPasswordScreen());
        await tester.pumpAndSettle();

        final textFormFields = find.byType(TextFormField);

        await tester.enterText(textFormFields.at(0), 'NewValid@123');
        await tester.enterText(textFormFields.at(1), 'NewValid@123');
        await tester.tap(find.text('Cập nhật mật khẩu'));
        await tester.pumpAndSettle();

        verify(
          () => mockAuthBloc.add(
            const AuthUpdatePasswordSubmitted('NewValid@123'),
          ),
        ).called(1);
      },
    );

    testWidgets(
      'TC_AUTH_UI_005: Hiển thị SnackBar thành công và yêu cầu đăng xuất khi AuthUpdatePasswordSuccess',
      (tester) async {
        whenListen(
          mockAuthBloc,
          Stream.fromIterable([const AuthUpdatePasswordSuccess()]),
          initialState: const AuthInitial(),
        );

        await tester.pumpWidget(buildResetPasswordScreen());
        await tester.pump();

        expect(
          find.text(
            'Đặt lại mật khẩu thành công. Vui lòng đăng nhập bằng mật khẩu mới.',
          ),
          findsOneWidget,
        );
        verify(() => mockAuthBloc.add(const AuthLogoutRequested())).called(1);
      },
    );

    testWidgets('TC_AUTH_UI_006: Hiển thị lỗi ngay trong form đặt lại mật khẩu', (
      tester,
    ) async {
      whenListen(
        mockAuthBloc,
        Stream.fromIterable([
          const AuthFailureState('Liên kết khôi phục đã hết hạn.'),
        ]),
        initialState: const AuthInitial(),
      );

      await tester.pumpWidget(buildResetPasswordScreen());
      await tester.pump();

      expect(find.text('Liên kết khôi phục đã hết hạn.'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets(
      'TC_AUTH_UI_007: Nút OAuth được bật phát ra sự kiện trên màn Đăng nhập',
      (tester) async {
        await tester.pumpWidget(buildLoginScreen());
        await tester.pumpAndSettle();

        // Nút Google
        await tester.tap(find.text('Google'));
        await tester.pump();
        verify(() => mockAuthBloc.add(const AuthGoogleSignInRequested()))
            .called(1);

        if (const bool.fromEnvironment('ENABLE_APPLE_LOGIN')) {
          await tester.tap(find.text('Apple'));
          await tester.pump();
          verify(() => mockAuthBloc.add(const AuthAppleSignInRequested()))
              .called(1);
        } else {
          expect(find.text('Apple'), findsNothing);
          verifyNever(() => mockAuthBloc.add(const AuthAppleSignInRequested()));
        }
      },
    );
  });
}

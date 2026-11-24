import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:taks_management_kanban/features/auth/domain/entities/user_profile.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_event.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_state.dart';
import 'package:taks_management_kanban/features/auth/presentation/screens/signup_screen.dart';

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

  Widget buildSignupScreen() {
    return MaterialApp(
      home: BlocProvider<AuthBloc>.value(
        value: mockAuthBloc,
        child: const SignupScreen(),
      ),
    );
  }

  testWidgets('Đăng ký nhận xác thực hai lần vẫn giữ route gốc', (
    tester,
  ) async {
    final states = StreamController<AuthState>.broadcast();
    whenListen(mockAuthBloc, states.stream, initialState: const AuthInitial());
    await tester.pumpWidget(
      BlocProvider<AuthBloc>.value(
        value: mockAuthBloc,
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const SignupScreen()),
                ),
                child: const Text('Mở đăng ký'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Mở đăng ký'));
    await tester.pumpAndSettle();
    const user = UserProfile(
      id: 'signup-user',
      email: 'signup@example.com',
      fullName: 'Người thử',
    );
    states.add(const AuthAuthenticated(user));
    await tester.pump();
    states.add(const AuthAuthenticated(user));
    await tester.pumpAndSettle();
    expect(find.text('Mở đăng ký'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await states.close();
  });

  group('SignupScreen Widget & Validation Tests', () {
    testWidgets(
      'TC_AUTH_SIGNUP_UI_001: SignupScreen hiển thị đầy đủ tiêu đề và 4 trường nhập liệu',
      (tester) async {
        await tester.pumpWidget(buildSignupScreen());
        await tester.pumpAndSettle();

        expect(find.text('Tạo tài khoản'), findsOneWidget);
        expect(
          find.text('Bắt đầu quản lý công việc cùng đội ngũ.'),
          findsOneWidget,
        );
        expect(find.text('HỌ VÀ TÊN'), findsOneWidget);
        expect(find.text('EMAIL'), findsOneWidget);
        expect(find.text('MẬT KHẨU'), findsOneWidget);
        expect(find.text('NHẬP LẠI MẬT KHẨU'), findsOneWidget);
        expect(find.text('Đăng ký tài khoản'), findsOneWidget);
        expect(find.byType(TextFormField), findsNWidgets(4));
      },
    );

    testWidgets(
      'TC_AUTH_SIGNUP_UI_002: Nút mắt ẩn/hiện mật khẩu và nhập lại mật khẩu toggle độc lập',
      (tester) async {
        await tester.pumpWidget(buildSignupScreen());
        await tester.pumpAndSettle();

        // Trường 2 là Mật khẩu, Trường 3 là Nhập lại mật khẩu
        var textFields = tester
            .widgetList<TextField>(find.byType(TextField))
            .toList();
        expect(textFields[2].obscureText, isTrue);
        expect(textFields[3].obscureText, isTrue);
        expect(find.byIcon(Icons.visibility_off_outlined), findsNWidgets(2));

        // Bấm nút mắt của trường mật khẩu
        await tester.tap(find.byIcon(Icons.visibility_off_outlined).first);
        await tester.pumpAndSettle();

        textFields = tester
            .widgetList<TextField>(find.byType(TextField))
            .toList();
        expect(textFields[2].obscureText, isFalse);
        expect(textFields[3].obscureText, isTrue);

        // Bấm nút mắt của trường nhập lại mật khẩu
        await tester.tap(find.byIcon(Icons.visibility_off_outlined).first);
        await tester.pumpAndSettle();

        textFields = tester
            .widgetList<TextField>(find.byType(TextField))
            .toList();
        expect(textFields[2].obscureText, isFalse);
        expect(textFields[3].obscureText, isFalse);
      },
    );

    testWidgets(
      'TC_AUTH_SIGNUP_UI_003: Validation chặn submit khi mật khẩu nhập lại không trùng khớp',
      (tester) async {
        await tester.pumpWidget(buildSignupScreen());
        await tester.pumpAndSettle();

        final textFields = find.byType(TextFormField);

        // Điền họ tên và email hợp lệ
        await tester.enterText(textFields.at(0), 'Alex Rivera');
        await tester.enterText(textFields.at(1), 'alex@example.com');

        // Điền mật khẩu và mật khẩu nhập lại khác nhau
        await tester.enterText(textFields.at(2), 'password123');
        await tester.enterText(textFields.at(3), 'mismatched123');

        // Tích chọn đồng ý điều khoản dịch vụ
        await tester.ensureVisible(find.byType(Checkbox));
        await tester.tap(find.byType(Checkbox));
        await tester.pumpAndSettle();

        // Bấm nút Đăng ký tài khoản
        await tester.ensureVisible(find.text('Đăng ký tài khoản'));
        await tester.tap(find.text('Đăng ký tài khoản'));
        await tester.pumpAndSettle();

        // Kiểm tra thông báo lỗi tiếng Việt
        expect(find.text('Mật khẩu xác nhận không khớp.'), findsOneWidget);
        verifyNever(() => mockAuthBloc.add(any()));
      },
    );

    testWidgets(
      'TC_AUTH_SIGNUP_UI_004: Submit thành công gửi sự kiện AuthSignUpSubmitted khi dữ liệu khớp',
      (tester) async {
        await tester.pumpWidget(buildSignupScreen());
        await tester.pumpAndSettle();

        final textFields = find.byType(TextFormField);

        await tester.enterText(textFields.at(0), 'Alex Rivera');
        await tester.enterText(textFields.at(1), 'alex@example.com');
        await tester.enterText(textFields.at(2), 'Password@123');
        await tester.enterText(textFields.at(3), 'Password@123');

        // Tích chọn đồng ý điều khoản dịch vụ
        await tester.ensureVisible(find.byType(Checkbox));
        await tester.tap(find.byType(Checkbox));
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Đăng ký tài khoản'));
        await tester.tap(find.text('Đăng ký tài khoản'));
        await tester.pumpAndSettle();

        verify(
          () => mockAuthBloc.add(
            any(
              that: isA<AuthSignUpSubmitted>()
                  .having((e) => e.fullName, 'fullName', 'Alex Rivera')
                  .having((e) => e.email, 'email', 'alex@example.com')
                  .having((e) => e.password, 'password', 'Password@123'),
            ),
          ),
        ).called(1);
      },
    );

    testWidgets(
      'TC_AUTH_SIGNUP_UI_005: Hiện cảnh báo ngay tại điều khoản khi chưa đồng ý',
      (tester) async {
        await tester.pumpWidget(buildSignupScreen());
        await tester.pumpAndSettle();

        final textFields = find.byType(TextFormField);

        await tester.enterText(textFields.at(0), 'Alex Rivera');
        await tester.enterText(textFields.at(1), 'alex@example.com');
        await tester.enterText(textFields.at(2), 'password123');
        await tester.enterText(textFields.at(3), 'password123');

        // Bấm nút Đăng ký khi CHƯA tích chọn điều khoản
        await tester.ensureVisible(find.text('Đăng ký tài khoản'));
        await tester.tap(find.text('Đăng ký tài khoản'));
        await tester.pumpAndSettle();

        expect(
          find.text('Vui lòng đồng ý với Điều khoản dịch vụ.'),
          findsOneWidget,
        );
        expect(find.byType(SnackBar), findsNothing);
        verifyNever(() => mockAuthBloc.add(any()));
      },
    );
  });
}

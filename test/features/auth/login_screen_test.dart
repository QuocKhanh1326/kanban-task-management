import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_event.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_state.dart';
import 'package:taks_management_kanban/features/auth/presentation/screens/login_screen.dart';
import 'package:taks_management_kanban/features/auth/presentation/screens/signup_screen.dart';
import 'package:taks_management_kanban/features/auth/presentation/screens/forgot_password_screen.dart';

class MockAuthBloc extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

class FakeAuthEvent extends Fake implements AuthEvent {}

void main() {
  late MockAuthBloc bloc;
  late StreamController<AuthState> states;
  setUpAll(() => registerFallbackValue(FakeAuthEvent()));
  setUp(() {
    bloc = MockAuthBloc();
    states = StreamController<AuthState>.broadcast();
    whenListen(bloc, states.stream, initialState: const AuthUnauthenticated());
  });
  tearDown(() async => states.close());

  Widget screen() => BlocProvider<AuthBloc>.value(
    value: bloc,
    child: const MaterialApp(home: LoginScreen()),
  );

  testWidgets('Sai thông tin đăng nhập hiện ngay dưới hai ô nhập', (
    tester,
  ) async {
    await tester.pumpWidget(screen());
    const message = 'Email hoặc mật khẩu không đúng.';
    states.add(const AuthFailureState(message));
    await tester.pumpAndSettle();

    final error = find.text(message);
    final password = find.byType(TextFormField).last;
    final submit = find.text('Đăng nhập');
    expect(error, findsOneWidget);
    expect(
      tester.getTopLeft(error).dy,
      greaterThan(tester.getBottomLeft(password).dy),
    );
    expect(
      tester.getBottomLeft(error).dy,
      lessThan(tester.getTopLeft(submit).dy),
    );
    expect(find.byType(SnackBar), findsNothing);
    await tester.enterText(password, 'matkhau-moi');
    await tester.pump();
    expect(error, findsNothing);
  });

  testWidgets('RA-04: Đăng nhập chặn dữ liệu không hợp lệ', (tester) async {
    await tester.pumpWidget(screen());
    await tester.enterText(
      find.byType(TextFormField).at(0),
      'khong-phai-email',
    );
    await tester.enterText(find.byType(TextFormField).at(1), '123');
    await tester.ensureVisible(find.text('Đăng nhập'));
    await tester.tap(find.text('Đăng nhập'));
    await tester.pumpAndSettle();
    expect(find.text('Email không đúng định dạng.'), findsOneWidget);
    expect(find.text('Mật khẩu phải có ít nhất 6 ký tự.'), findsOneWidget);
    verifyNever(() => bloc.add(any()));
  });

  testWidgets(
    'RA-04: Ẩn hiện giữ bản nháp, gửi email chuẩn hóa và nguyên mật khẩu',
    (tester) async {
      await tester.pumpWidget(screen());
      await tester.enterText(
        find.byType(TextFormField).at(0),
        ' user@example.test ',
      );
      await tester.enterText(
        find.byType(TextFormField).at(1),
        '  matkhau123  ',
      );
      await tester.ensureVisible(find.byIcon(Icons.visibility_off_outlined));
      await tester.tap(find.byIcon(Icons.visibility_off_outlined));
      await tester.pump();
      final password = tester
          .widgetList<TextField>(find.byType(TextField))
          .last;
      expect(password.obscureText, isFalse);
      expect(password.controller!.text, '  matkhau123  ');
      await tester.ensureVisible(find.text('Đăng nhập'));
      await tester.tap(find.text('Đăng nhập'));
      final event =
          verify(() => bloc.add(captureAny())).captured.single
              as AuthLoginSubmitted;
      expect(event.email, 'user@example.test');
      expect(event.password, '  matkhau123  ');
    },
  );

  testWidgets('RA-04: OAuth khóa nút khi chờ và mở lại sau callback null', (
    tester,
  ) async {
    await tester.pumpWidget(screen());
    const appleEnabled = bool.fromEnvironment('ENABLE_APPLE_LOGIN');
    expect(find.text('Apple'), appleEnabled ? findsOneWidget : findsNothing);
    expect(find.byType(OutlinedButton), findsNWidgets(appleEnabled ? 3 : 2));
    await tester.ensureVisible(find.text('Google'));
    await tester.tap(find.text('Google'));
    verify(() => bloc.add(const AuthGoogleSignInRequested())).called(1);
    states.add(const AuthLoading());
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(
      tester
          .widgetList<OutlinedButton>(find.byType(OutlinedButton))
          .every((button) => button.onPressed == null),
      isTrue,
    );
    states.add(const AuthUnauthenticated());
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(
      tester
          .widgetList<OutlinedButton>(find.byType(OutlinedButton))
          .every((button) => button.onPressed != null),
      isTrue,
    );
  });

  testWidgets('Nút Facebook gửi yêu cầu đăng nhập', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(screen());
    final facebook = find.text('Facebook');
    expect(facebook, findsOneWidget);
    await tester.ensureVisible(facebook);
    await tester.tap(facebook);
    verify(() => bloc.add(const AuthFacebookSignInRequested())).called(1);
  });

  testWidgets('RA-04: Mở phục hồi và đăng ký, quay lại giữ dữ liệu đăng nhập', (
    tester,
  ) async {
    await tester.pumpWidget(screen());
    await tester.enterText(
      find.byType(TextFormField).first,
      'user@example.test',
    );
    await tester.ensureVisible(find.text('Quên mật khẩu?'));
    await tester.tap(find.text('Quên mật khẩu?'));
    await tester.pumpAndSettle();
    expect(find.byType(ForgotPasswordScreen), findsOneWidget);
    Navigator.of(tester.element(find.byType(ForgotPasswordScreen))).pop();
    await tester.pumpAndSettle();
    expect(
      tester
          .widgetList<TextField>(find.byType(TextField))
          .first
          .controller!
          .text,
      'user@example.test',
    );
    await tester.ensureVisible(find.text('Đăng ký ngay'));
    await tester.tap(find.text('Đăng ký ngay'));
    await tester.pumpAndSettle();
    expect(find.byType(SignupScreen), findsOneWidget);
  });
}

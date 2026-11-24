import 'dart:typed_data';
import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:image_picker/image_picker.dart';
import 'package:taks_management_kanban/core/errors/failures.dart';
import 'package:taks_management_kanban/core/theme/app_theme.dart';
import 'package:taks_management_kanban/core/theme/theme_cubit.dart';
import 'package:taks_management_kanban/features/auth/domain/entities/user_profile.dart';
import 'package:taks_management_kanban/features/auth/domain/repositories/auth_repository.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_event.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_state.dart';
import 'package:taks_management_kanban/features/auth/presentation/screens/profile_screen.dart';
import 'package:taks_management_kanban/features/auth/presentation/widgets/change_password_dialog.dart';
import 'package:taks_management_kanban/features/auth/presentation/widgets/profile_hero_card.dart';

class _Repository extends Mock implements AuthRepository {}

void main() {
  testWidgets('Liên kết Facebook cập nhật trên Tài khoản đang mở', (
    tester,
  ) async {
    const profile = UserProfile(id: 'a', email: 'an@example.test');
    final repository = _Repository();
    final linked = StreamController<String>();
    addTearDown(linked.close);
    when(repository.checkCurrentSession).thenAnswer((_) async => profile);
    when(() => repository.currentAccountId).thenReturn('a');
    when(() => repository.canChangePassword('a')).thenReturn(false);
    when(() => repository.watchFacebookLink('a'))
        .thenAnswer((_) => linked.stream);
    when(() => repository.startFacebookLink('a')).thenAnswer((_) async => true);
    final auth = AuthBloc(repository: repository)
      ..add(const AuthCheckRequested());
    addTearDown(auth.close);
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider.value(value: auth),
          BlocProvider(create: (_) => ThemeCubit()),
        ],
        child: const MaterialApp(home: Scaffold(body: ProfileScreen())),
      ),
    );
    await tester.pumpAndSettle();
    final link = find.text('+ Liên kết');
    await tester.ensureVisible(link);
    await tester.tap(link);
    await tester.pumpAndSettle();
    expect(find.text('Đã kết nối (Quốc Khanh)'), findsNothing);
    verify(() => repository.startFacebookLink('a')).called(1);

    linked.add('Quốc Khanh');
    await tester.pumpAndSettle();
    expect(find.text('Đã kết nối (Quốc Khanh)'), findsOneWidget);
    expect(link, findsNothing);
    expect((auth.state as AuthAuthenticated).user.id, 'a');
  });

  for (final resume in [true, false]) {
    testWidgets(
      resume
          ? 'Email đã xác minh tự cập nhật khi quay lại ứng dụng'
          : 'Email đã xác minh tự cập nhật khi đang xem Tài khoản',
      (tester) async {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        final repository = _Repository();
        const pending = UserProfile(id: 'a', email: '', fullName: 'An');
        const verified = UserProfile(
          id: 'a',
          email: 'an@example.test',
          fullName: 'An',
        );
        when(repository.checkCurrentSession).thenAnswer((_) async => pending);
        when(() => repository.currentAccountId).thenReturn('a');
        when(() => repository.pendingEmailFor('a'))
            .thenReturn('an@example.test');
        when(() => repository.canChangePassword('a')).thenReturn(false);
        UserProfile? confirmed;
        when(
          () =>
              repository.checkCurrentSession(onlyAfterEmailConfirmation: true),
        ).thenAnswer((_) async => confirmed);
        final auth = AuthBloc(repository: repository)
          ..add(const AuthCheckRequested());
        addTearDown(auth.close);
        await tester.pumpWidget(
          MultiBlocProvider(
            providers: [
              BlocProvider.value(value: auth),
              BlocProvider(create: (_) => ThemeCubit()),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const Scaffold(body: ProfileScreen()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        verify(
          () =>
              repository.checkCurrentSession(onlyAfterEmailConfirmation: true),
        ).called(1);
        expect(find.text('Đang chờ xác minh'), findsWidgets);
        expect(find.text('Đã liên kết email'), findsNothing);
        if (resume) {
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.inactive,
          );
          confirmed = verified;
          await tester.pump(const Duration(seconds: 10));
          verifyNever(
            () => repository.checkCurrentSession(
              onlyAfterEmailConfirmation: true,
            ),
          );
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.resumed,
          );
        } else {
          confirmed = verified;
          await tester.pump(const Duration(seconds: 5));
        }
        await tester.pumpAndSettle();
        expect(find.text('Đang chờ xác minh'), findsNothing);
        expect(find.text('an@example.test'), findsWidgets);
        expect(find.text('Đã liên kết email'), findsOneWidget);
        verify(
          () =>
              repository.checkCurrentSession(onlyAfterEmailConfirmation: true),
        ).called(1);
        await tester.pump(const Duration(seconds: 10));
        await tester.pumpAndSettle();
        expect(find.text('Đã liên kết email'), findsNothing);
        verifyNever(
          () =>
              repository.checkCurrentSession(onlyAfterEmailConfirmation: true),
        );
      },
    );
  }

  for (final brightness in Brightness.values) {
    testWidgets('Hiển thị mục thêm email khi hồ sơ trống ở $brightness', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(320, 700));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final repository = _Repository();
      const profile = UserProfile(id: 'a', email: '', fullName: 'An');
      when(repository.checkCurrentSession).thenAnswer((_) async => profile);
      when(() => repository.currentAccountId).thenReturn('a');
      when(() => repository.canChangePassword('a')).thenReturn(false);
      String? pendingEmail;
      when(() => repository.pendingEmailFor('a'))
          .thenAnswer((_) => pendingEmail);
      when(
        () => repository.requestEmailLink(
          accountId: 'a',
          email: 'an@example.test',
        ),
      ).thenAnswer((_) async => pendingEmail = 'an@example.test');
      when(
        () => repository.requestEmailLink(
          accountId: 'a',
          email: 'used@example.test',
        ),
      ).thenThrow(const AuthFailure('Email này đã thuộc một tài khoản.'));
      final auth = AuthBloc(repository: repository)
        ..add(const AuthCheckRequested());
      addTearDown(auth.close);
      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider.value(value: auth),
            BlocProvider(create: (_) => ThemeCubit()),
          ],
          child: MaterialApp(
            theme: brightness == Brightness.dark
                ? AppTheme.darkTheme
                : AppTheme.lightTheme,
            home: const Scaffold(body: ProfileScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Chưa liên kết email'), findsNWidgets(2));
      expect(find.text('LIÊN KẾT TÀI KHOẢN'), findsOneWidget);
      final linkButton = find.ancestor(
        of: find.text('Liên kết email ngay'),
        matching: find.byWidgetPredicate((widget) => widget is FilledButton),
      );
      final buttonSurface = find.descendant(
        of: linkButton,
        matching: find.byType(Material),
      );
      expect(tester.getSize(buttonSurface).height, 40);
      expect(tester.getSize(linkButton).height, greaterThanOrEqualTo(48));
      final emailRow = find.text('Địa chỉ email');
      await tester.ensureVisible(emailRow);
      await tester.tap(emailRow);
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Gửi xác nhận'));
      await tester.pumpAndSettle();
      expect(find.text('Vui lòng nhập email.'), findsOneWidget);
      await tester.enterText(find.byType(TextField), ' Used@example.test ');
      await tester.tap(find.widgetWithText(FilledButton, 'Gửi xác nhận'));
      await tester.pumpAndSettle();
      expect(find.text('Email này đã thuộc một tài khoản.'), findsOneWidget);
      expect(find.byType(BottomSheet), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'an@example.test');
      await tester.tap(find.widgetWithText(FilledButton, 'Gửi xác nhận'));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('Đang chờ xác minh'), findsWidgets);
      verify(
        () => repository.requestEmailLink(
          accountId: 'a',
          email: 'an@example.test',
        ),
      ).called(1);
      expect((auth.state as AuthAuthenticated).user.email, isEmpty);
    });
  }

  testWidgets(
    'Đăng xuất chậm giữ hồ sơ và hiển thị trạng thái chờ, không gửi lặp',
    (tester) async {
      final repository = _Repository();
      const profile = UserProfile(
        id: 'a',
        email: 'a@example.test',
        fullName: 'An',
      );
      when(repository.checkCurrentSession).thenAnswer((_) async => profile);
      when(() => repository.canChangePassword('a')).thenReturn(false);
      final pending = Completer<void>();
      when(repository.logout).thenAnswer((_) => pending.future);
      final auth = AuthBloc(repository: repository)
        ..add(const AuthCheckRequested());
      addTearDown(auth.close);
      addTearDown(() {
        if (!pending.isCompleted) pending.complete();
      });
      var picks = 0;
      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider.value(value: auth),
            BlocProvider(create: (_) => ThemeCubit()),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: ProfileScreen(
                pickAvatar: () async {
                  picks++;
                  return null;
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Địa chỉ email'), findsOneWidget);
      expect(find.text('a@example.test'), findsNWidgets(2));
      expect(find.text('Liên kết email ngay'), findsNothing);
      final logout = find.text('Đăng xuất');
      await tester.scrollUntilVisible(
        logout.hitTestable(),
        160,
        scrollable: find.byType(Scrollable),
      );
      await tester.tap(logout);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Đăng xuất'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Không có thông tin hồ sơ.'), findsNothing);
      expect(find.text('An'), findsOneWidget);
      expect(find.text('Đang đăng xuất…'), findsOneWidget);
      expect(
        tester
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, 'Đang đăng xuất…'),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.byTooltip('Đổi ảnh đại diện'), warnIfMissed: false);
      expect(picks, 0);
      auth.add(const AuthLogoutRequested());
      await tester.pump();
      verify(repository.logout).called(1);
      pending.complete();
      await tester.pumpAndSettle();
      expect(auth.state, isA<AuthUnauthenticated>());
    },
  );
  testWidgets('Ảnh đại diện hồ sơ không có viền màu và quầng sáng', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ProfileHeroCard(
            profile: const UserProfile(id: 'a', email: 'a@example.test'),
            onChooseAvatar: () {},
          ),
        ),
      ),
    );
    final circles = tester
        .widgetList<Container>(
          find.descendant(
            of: find.byType(ProfileHeroCard),
            matching: find.byType(Container),
          ),
        )
        .where(
          (widget) =>
              widget.decoration is BoxDecoration &&
              (widget.decoration! as BoxDecoration).shape == BoxShape.circle,
        );
    expect(circles, isNotEmpty);
    for (final circle in circles) {
      final decoration = circle.decoration! as BoxDecoration;
      expect(decoration.gradient, isNull);
      expect(decoration.boxShadow, isNull);
      expect(decoration.border, isNull);
    }
    await tester.tap(find.byTooltip('Đổi ảnh đại diện'));
  });
  testWidgets('Chọn ảnh hợp lệ, xem trước và lưu đúng một lần', (tester) async {
    final repository = _Repository();
    const profile = UserProfile(id: 'a', email: 'a@example.test');
    when(repository.checkCurrentSession).thenAnswer((_) async => profile);
    when(() => repository.canChangePassword('a')).thenReturn(false);
    final png = (await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder)
          .drawColor(const ui.Color(0xFFFFFFFF), ui.BlendMode.src);
      final picture = recorder.endRecording();
      final image = await picture.toImage(1, 1);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      picture.dispose();
      return data!.buffer.asUint8List();
    }))!;
    registerFallbackValue(Uint8List(0));
    when(
      () => repository.updateAvatar(
        accountId: 'a',
        bytes: any(named: 'bytes'),
      ),
    ).thenAnswer((_) async => profile);
    final auth = AuthBloc(repository: repository)
      ..add(const AuthCheckRequested());
    addTearDown(auth.close);
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider.value(value: auth),
          BlocProvider(create: (_) => ThemeCubit()),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: ProfileScreen(pickAvatar: () async => XFile.fromData(png)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(() => tester.tap(find.byTooltip('Đổi ảnh đại diện')));
    for (var i = 0; i < 25 && find.text('Lưu ảnh').evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.text('Xem trước ảnh đại diện'), findsOneWidget);
    expect(
      Theme.of(tester.element(find.text('Xem trước ảnh đại diện'))).brightness,
      Brightness.dark,
    );
    await tester.tap(find.text('Lưu ảnh'));
    await tester.pumpAndSettle();
    expect(find.text('Xem trước ảnh đại diện'), findsNothing);
    final sent = verify(
      () => repository.updateAvatar(
        accountId: 'a',
        bytes: captureAny(named: 'bytes'),
      ),
    );
    sent.called(1);
    expect(sent.captured.single, png);
  });
  testWidgets('Chặn ảnh quá 2 MiB trước khi mở xem trước', (tester) async {
    final repository = _Repository();
    const profile = UserProfile(id: 'a', email: 'a@example.test');
    when(repository.checkCurrentSession).thenAnswer((_) async => profile);
    when(() => repository.canChangePassword('a')).thenReturn(false);
    final auth = AuthBloc(repository: repository)
      ..add(const AuthCheckRequested());
    addTearDown(auth.close);
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider.value(value: auth),
          BlocProvider(create: (_) => ThemeCubit()),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: ProfileScreen(
              pickAvatar: () async =>
                  XFile.fromData(Uint8List(2 * 1024 * 1024 + 1)),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Đổi ảnh đại diện'));
    await tester.pumpAndSettle();
    expect(
      find.text('Ảnh đại diện không được vượt quá 2 MiB.'),
      findsOneWidget,
    );
    expect(find.text('Lưu ảnh'), findsNothing);
  });
  testWidgets('Tab Tài khoản chỉ mở thao tác đổi ảnh cho phần hồ sơ', (
    tester,
  ) async {
    final repository = _Repository();
    const profile = UserProfile(
      id: 'a',
      email: 'a@example.test',
      fullName: 'An',
      bio: 'Tiểu sử hiện tại',
    );
    when(repository.checkCurrentSession).thenAnswer((_) async => profile);
    when(() => repository.canChangePassword('a')).thenReturn(false);
    final auth = AuthBloc(repository: repository)
      ..add(const AuthCheckRequested());
    addTearDown(auth.close);
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider.value(value: auth),
          BlocProvider(create: (_) => ThemeCubit()),
        ],
        child: MaterialApp(
          theme: ThemeData.dark(),
          home: const Scaffold(body: ProfileScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sửa hồ sơ'), findsNothing);
    expect(find.text('Tiểu sử hiện tại'), findsOneWidget);
    expect(find.text('Đổi mật khẩu'), findsNothing);
    expect(find.byType(Switch), findsNothing);
    final camera = find.byTooltip('Đổi ảnh đại diện');
    expect(camera, findsOneWidget);
    expect(Theme.of(tester.element(camera)).brightness, Brightness.dark);
  });
  testWidgets(
    'Đổi mật khẩu kiểm tra xác nhận và chỉ báo thành công sau khi lưu',
    (tester) async {
      final repository = _Repository();
      const profile = UserProfile(id: 'a', email: 'a@example.test');
      when(repository.checkCurrentSession).thenAnswer((_) async => profile);
      when(() => repository.canChangePassword('a')).thenReturn(true);
      when(() => repository.currentAccountId).thenReturn('a');
      when(
        () => repository.changePassword(
          accountId: 'a',
          currentPassword: 'Old123!',
          newPassword: 'NewPass123!',
        ),
      ).thenAnswer((_) async {});
      final auth = AuthBloc(repository: repository)
        ..add(const AuthCheckRequested());
      addTearDown(auth.close);
      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider.value(value: auth),
            BlocProvider(create: (_) => ThemeCubit()),
          ],
          child: const MaterialApp(home: Scaffold(body: ProfileScreen())),
        ),
      );
      await tester.pumpAndSettle();
      final changePassword = find.text('Đổi mật khẩu');
      await tester.scrollUntilVisible(
        changePassword.hitTestable(),
        160,
        scrollable: find.byType(Scrollable),
      );
      await tester.tap(changePassword);
      await tester.pumpAndSettle();
      expect(find.byType(ChangePasswordDialog), findsOneWidget);
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'Old123!');
      await tester.enterText(fields.at(1), 'NewPass123!');
      await tester.enterText(fields.at(2), 'Mismatch123!');
      await tester.tap(find.text('Cập nhật'));
      await tester.pumpAndSettle();
      expect(find.text('Mật khẩu xác nhận không khớp.'), findsOneWidget);
      await tester.enterText(fields.at(2), 'NewPass123!');
      await tester.tap(find.text('Cập nhật'));
      await tester.pumpAndSettle();
      expect(find.byType(ChangePasswordDialog), findsNothing);
      expect(find.text('Đã đổi mật khẩu.'), findsOneWidget);
      verify(
        () => repository.changePassword(
          accountId: 'a',
          currentPassword: 'Old123!',
          newPassword: 'NewPass123!',
        ),
      ).called(1);
    },
  );
}

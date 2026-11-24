import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taks_management_kanban/core/theme/app_theme.dart';
import 'package:taks_management_kanban/core/theme/theme_cubit.dart';
import 'package:taks_management_kanban/features/auth/domain/entities/user_profile.dart';
import 'package:taks_management_kanban/features/auth/domain/repositories/auth_repository.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_event.dart';
import 'package:taks_management_kanban/features/auth/presentation/screens/profile_screen.dart';

class _Preferences extends Mock implements SharedPreferencesAsync {}

class _Repository extends Mock implements AuthRepository {}

void main() {
  testWidgets(
    'Modal đánh dấu chế độ hiện tại; đóng ngoài hoặc Back không lưu',
    (tester) async {
      for (final mode in [ThemeMode.light, ThemeMode.dark]) {
        final preferences = _Preferences();
        final theme = ThemeCubit(preferences: preferences, initialMode: mode);
        addTearDown(theme.close);
        await _pump(tester, theme, false);
        await tester.tap(find.text('Chế độ hiển thị'));
        await tester.pumpAndSettle();
        expect(find.byType(SimpleDialog), findsOneWidget);
        final selected = mode == ThemeMode.light ? 'Sáng' : 'Tối';
        final option = find.descendant(
          of: find.byType(SimpleDialog),
          matching: find.widgetWithText(ListTile, selected),
        );
        expect(tester.widget<ListTile>(option).selected, isTrue);
        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();
        expect(find.byType(SimpleDialog), findsNothing);
        expect(theme.state, mode);
        await tester.tap(find.text('Chế độ hiển thị'));
        await tester.pumpAndSettle();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(SimpleDialog), findsNothing);
        expect(theme.state, mode);
        verifyNever(() => preferences.setString(any(), any()));
      }
    },
  );

  for (final canChangePassword in [true, false]) {
    testWidgets('Chọn và khôi phục ba chế độ, bảo mật $canChangePassword', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final preferences = _Preferences();
      String? saved;
      when(() => preferences.getString(any())).thenAnswer((_) async => saved);
      when(() => preferences.setString(any(), any())).thenAnswer((call) async {
        saved = call.positionalArguments[1] as String;
      });
      final theme = ThemeCubit(preferences: preferences);
      addTearDown(theme.close);
      await _pump(tester, theme, canChangePassword);
      expect(
        tester.getTopLeft(find.text('GIAO DIỆN')).dy,
        lessThan(tester.getTopLeft(find.text('Đăng xuất')).dy),
      );
      for (final entry in {
        'Tối': ThemeMode.dark,
        'Theo hệ thống': ThemeMode.system,
        'Sáng': ThemeMode.light,
      }.entries) {
        await tester.tap(find.text('Chế độ hiển thị'));
        await tester.pumpAndSettle();
        expect(find.byType(SimpleDialog), findsOneWidget);
        for (final label in ['Sáng', 'Tối', 'Theo hệ thống']) {
          expect(find.text(label), findsWidgets);
        }
        await tester.tap(find.text(entry.key).last);
        await tester.pumpAndSettle();
        expect(theme.state, entry.value);
        expect(find.byType(SimpleDialog), findsNothing);
        expect(
          Theme.of(tester.element(find.text('Chế độ hiển thị'))).brightness,
          entry.value == ThemeMode.dark ? Brightness.dark : Brightness.light,
        );
        final restored = await ThemeCubit.restore(preferences: preferences);
        expect(restored.state, entry.value);
        await restored.close();
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Ghi lỗi vẫn đổi giao diện và báo chưa lưu', (tester) async {
    final preferences = _Preferences();
    when(() => preferences.setString(any(), any()))
        .thenThrow(StateError('Lỗi ghi'));
    final theme = ThemeCubit(preferences: preferences);
    addTearDown(theme.close);
    await _pump(tester, theme, false);
    await tester.tap(find.text('Chế độ hiển thị'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tối').last);
    await tester.pumpAndSettle();
    expect(theme.state, ThemeMode.dark);
    expect(
      find.text(
        'Chưa lưu được lựa chọn giao diện. Chế độ vẫn áp dụng trong phiên này.',
      ),
      findsOneWidget,
    );
  });
}

Future<void> _pump(WidgetTester tester, ThemeCubit theme, bool security) async {
  final repository = _Repository();
  const profile = UserProfile(id: 'a', email: 'a@example.test', fullName: 'An');
  when(repository.checkCurrentSession).thenAnswer((_) async => profile);
  when(() => repository.canChangePassword('a')).thenReturn(security);
  final auth = AuthBloc(repository: repository)
    ..add(const AuthCheckRequested());
  addTearDown(auth.close);
  await tester.pumpWidget(
    MultiBlocProvider(
      providers: [
        BlocProvider.value(value: theme),
        BlocProvider.value(value: auth),
      ],
      child: BlocBuilder<ThemeCubit, ThemeMode>(
        builder: (_, mode) => MaterialApp(
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: mode,
          home: const Scaffold(body: ProfileScreen()),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

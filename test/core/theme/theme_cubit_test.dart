import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taks_management_kanban/core/theme/theme_cubit.dart';

class _Preferences extends Mock implements SharedPreferencesAsync {}

void main() {
  const key = 'appearance.theme_mode';
  late _Preferences preferences;
  setUp(() {
    preferences = _Preferences();
    when(() => preferences.getString(key)).thenAnswer((_) async => null);
    when(() => preferences.setString(key, any())).thenAnswer((_) async {});
  });

  for (final entry in <String?, ThemeMode>{
    null: ThemeMode.light,
    'không hợp lệ': ThemeMode.light,
    'light': ThemeMode.light,
    'dark': ThemeMode.dark,
    'system': ThemeMode.system,
  }.entries) {
    test('Khôi phục giá trị ${entry.key} thành ${entry.value.name}', () async {
      when(() => preferences.getString(key)).thenAnswer((_) async => entry.key);
      final cubit = await ThemeCubit.restore(preferences: preferences);
      addTearDown(cubit.close);
      expect(cubit.state, entry.value);
      verifyNever(() => preferences.setString(any(), any()));
    });
  }

  test('Lỗi đọc hoặc sai kiểu dữ liệu dùng sáng', () async {
    when(() => preferences.getString(key))
        .thenAnswer((_) async => throw StateError('Không đọc được'));
    final cubit = await ThemeCubit.restore(preferences: preferences);
    addTearDown(cubit.close);
    expect(cubit.state, ThemeMode.light);
  });

  test('Khóa có kiểu dữ liệu cũ không làm lỗi khởi động', () async {
    when(() => preferences.getString(key))
        .thenAnswer((_) async => throw TypeError());
    final cubit = await ThemeCubit.restore(preferences: preferences);
    addTearDown(cubit.close);
    expect(cubit.state, ThemeMode.light);
  });

  testWidgets('Đọc quá hạn không chặn mở app hoặc ghi đè lựa chọn mới', (
    tester,
  ) async {
    final read = Completer<String?>();
    when(() => preferences.getString(key)).thenAnswer((_) => read.future);
    ThemeCubit? cubit;
    final restored = ThemeCubit.restore(
      preferences: preferences,
      timeout: const Duration(milliseconds: 100),
    ).then((value) => cubit = value);
    await tester.pump(const Duration(milliseconds: 101));
    await restored;
    addTearDown(cubit!.close);
    expect(cubit!.state, ThemeMode.light);
    await cubit!.selectMode(ThemeMode.system);
    read.complete('dark');
    await tester.pump();
    expect(cubit!.state, ThemeMode.system);
  });

  test('Đổi ngay trong RAM, lưu đúng khóa và phục hồi sau tạo lại', () async {
    String? saved;
    when(
      () => preferences.setString(key, any()),
    ).thenAnswer((call) async => saved = call.positionalArguments[1] as String);
    when(() => preferences.getString(key)).thenAnswer((_) async => saved);
    final cubit = ThemeCubit(preferences: preferences);
    final saving = cubit.selectMode(ThemeMode.dark);
    expect(cubit.state, ThemeMode.dark);
    expect(await saving, isTrue);
    await cubit.close();
    final restored = await ThemeCubit.restore(preferences: preferences);
    addTearDown(restored.close);
    expect(restored.state, ThemeMode.dark);
    expect(saved, 'dark');
  });

  test('Chọn liên tục giữ lựa chọn cuối dù lần ghi trước đang chờ', () async {
    final first = Completer<void>();
    final written = <String>[];
    when(() => preferences.setString(key, any())).thenAnswer((call) async {
      final value = call.positionalArguments[1] as String;
      if (value == 'dark') await first.future;
      written.add(value);
    });
    final cubit = ThemeCubit(preferences: preferences);
    addTearDown(cubit.close);
    final a = cubit.selectMode(ThemeMode.dark);
    await Future<void>.delayed(Duration.zero);
    final b = cubit.selectMode(ThemeMode.light);
    final c = cubit.selectMode(ThemeMode.system);
    expect(cubit.state, ThemeMode.system);
    expect(written, isEmpty);
    first.complete();
    expect(await Future.wait([a, b, c]), everyElement(isTrue));
    expect(written, ['dark', 'light', 'system']);
  });

  test(
    'Ghi lỗi trả thất bại, giữ chế độ đang chọn và cho phép thử lại',
    () async {
      var attempts = 0;
      when(() => preferences.setString(key, any())).thenAnswer((_) async {
        if (++attempts == 1) throw StateError('Không lưu được');
      });
      final cubit = ThemeCubit(preferences: preferences);
      addTearDown(cubit.close);
      expect(await cubit.selectMode(ThemeMode.dark), isFalse);
      expect(cubit.state, ThemeMode.dark);
      expect(await cubit.selectMode(ThemeMode.dark), isTrue);
      expect(attempts, 2);
    },
  );

  test(
    'Đóng trong lúc ghi không phát state muộn hoặc nhận lựa chọn mới',
    () async {
      final pending = Completer<void>();
      when(() => preferences.setString(key, any()))
          .thenAnswer((_) => pending.future);
      final cubit = ThemeCubit(preferences: preferences);
      final saving = cubit.selectMode(ThemeMode.dark);
      await Future<void>.delayed(Duration.zero);
      await cubit.close();
      pending.complete();
      expect(await saving, isTrue);
      expect(await cubit.selectMode(ThemeMode.light), isFalse);
      expect(cubit.state, ThemeMode.dark);
      verify(() => preferences.setString(key, 'dark')).called(1);
      verifyNever(() => preferences.setString(key, 'light'));
    },
  );
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taks_management_kanban/core/theme/app_colors.dart';
import 'package:taks_management_kanban/core/theme/app_theme.dart';
import 'package:taks_management_kanban/core/theme/app_typography.dart';

double _contrast(Color first, Color second) {
  final a = first.computeLuminance();
  final b = second.computeLuminance();
  return a > b ? (a + 0.05) / (b + 0.05) : (b + 0.05) / (a + 0.05);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Kiểu chữ dùng chung không khóa màu sáng', () {
    for (final style in [
      AppTypography.h1,
      AppTypography.h2,
      AppTypography.h3,
      AppTypography.bodyLarge,
      AppTypography.bodyMedium,
      AppTypography.bodySmall,
      AppTypography.label,
    ]) {
      expect(style.color, isNull);
    }
  });

  for (final dark in [false, true]) {
    final name = dark ? 'Tối' : 'Sáng';
    test('$name: chữ, ô nhập và thao tác đủ tương phản', () {
      final theme = dark ? AppTheme.darkTheme : AppTheme.lightTheme;
      final scheme = theme.colorScheme;
      expect(scheme.surface, dark ? AppDarkColors.surface : AppColors.surface);
      expect(theme.textTheme.bodyMedium!.color, scheme.onSurface);
      expect(theme.textTheme.bodySmall!.color, scheme.onSurfaceVariant);
      expect(
        _contrast(scheme.onSurface, scheme.surface),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrast(scheme.onSurfaceVariant, scheme.surfaceContainerHigh),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrast(
          theme.inputDecorationTheme.hintStyle!.color!,
          theme.inputDecorationTheme.fillColor!,
        ),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrast(scheme.secondary, scheme.surface),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrast(scheme.primary, scheme.surface),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrast(scheme.onPrimary, scheme.primary),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrast(scheme.error, scheme.surface),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrast(scheme.onError, scheme.error),
        greaterThanOrEqualTo(4.5),
      );
      final button = theme.elevatedButtonTheme.style!;
      expect(button.backgroundColor!.resolve({}), AppColors.primary);
      expect(
        _contrast(
          button.foregroundColor!.resolve({})!,
          button.backgroundColor!.resolve({})!,
        ),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        theme.appBarTheme.systemOverlayStyle!.statusBarIconBrightness,
        dark ? Brightness.light : Brightness.dark,
      );
      expect(
        theme.appBarTheme.systemOverlayStyle!.systemNavigationBarIconBrightness,
        dark ? Brightness.light : Brightness.dark,
      );
      expect(
        theme.appBarTheme.systemOverlayStyle!.systemNavigationBarColor,
        theme.scaffoldBackgroundColor,
      );
    });

    testWidgets('$name: form, menu và hộp thoại kế thừa màu chung', (
      tester,
    ) async {
      final theme = dark ? AppTheme.darkTheme : AppTheme.lightTheme;
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Builder(
              builder: (context) => Column(
                children: [
                  const Text('Nội dung kiểm chứng'),
                  const TextField(
                    decoration: InputDecoration(hintText: 'Nhập nội dung'),
                  ),
                  ElevatedButton(
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) =>
                          const AlertDialog(title: Text('Xác nhận')),
                    ),
                    child: const Text('Mở hộp thoại'),
                  ),
                  PopupMenuButton<String>(
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'a', child: Text('Lựa chọn')),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        DefaultTextStyle.of(tester.element(find.text('Nội dung kiểm chứng')))
            .style
            .color,
        theme.colorScheme.onSurface,
      );
      await tester.tap(find.text('Mở hộp thoại'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Material>(
              find
                  .descendant(
                    of: find.byType(AlertDialog),
                    matching: find.byType(Material),
                  )
                  .first,
            )
            .color,
        theme.colorScheme.surface,
      );
      expect(tester.takeException(), isNull);
      Navigator.of(tester.element(find.byType(AlertDialog))).pop();
      await tester.pumpAndSettle();
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      expect(
        DefaultTextStyle.of(tester.element(find.text('Lựa chọn'))).style.color,
        theme.colorScheme.onSurface,
      );
      expect(tester.takeException(), isNull);
    });
  }
}

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taks_management_kanban/core/theme/app_colors.dart';
import 'package:taks_management_kanban/core/theme/app_theme.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/card_dates_section.dart';

Widget dates({
  DateTime? start,
  DateTime? due,
  bool completed = false,
  VoidCallback? pickStart,
  VoidCallback? clearStart,
  VoidCallback? pickDue,
  VoidCallback? clearDue,
  double width = 360,
}) {
  return MaterialApp(
    theme: AppTheme.lightTheme,
    home: Scaffold(
      body: SizedBox(
        width: width,
        child: CardDatesSection(
          startDate: start,
          dueDate: due,
          isCompleted: completed,
          onPickStartDate: pickStart ?? () {},
          onClearStartDate: clearStart ?? () {},
          onPickDueDate: pickDue ?? () {},
          onClearDueDate: clearDue ?? () {},
        ),
      ),
    ),
  );
}

void main() {
  testWidgets(
    'RA-06A: Ngày trống chỉ mở bộ chọn, ngày có giá trị cho phép xóa',
    (tester) async {
      var starts = 0, dues = 0, clearedStarts = 0, clearedDues = 0;
      await tester.pumpWidget(
        dates(pickStart: () => starts++, pickDue: () => dues++),
      );
      expect(find.byIcon(Icons.close), findsNothing);
      await tester.tap(find.text('Ngày bắt đầu'));
      await tester.tap(find.text('Ngày hết hạn'));
      expect([starts, dues], [1, 1]);
      await tester.pumpWidget(
        dates(
          start: DateTime(2026, 1, 2),
          due: DateTime(2026, 3, 4),
          clearStart: () => clearedStarts++,
          clearDue: () => clearedDues++,
        ),
      );
      expect(find.text('02/01/2026'), findsOneWidget);
      expect(find.text('04/03/2026'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close).at(0));
      await tester.tap(find.byIcon(Icons.close).at(1));
      expect([clearedStarts, clearedDues], [1, 1]);
    },
  );

  testWidgets('RA-06A: Màu hạn chót giữ quy tắc ngày lịch và hoàn thành', (
    tester,
  ) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    for (final sample in [
      (
        date: today.subtract(const Duration(days: 2)),
        done: false,
        color: AppTheme.lightTheme.colorScheme.error,
      ),
      (date: today, done: false, color: const Color(0xFF92400E)),
      (
        date: today.add(const Duration(days: 1)),
        done: false,
        color: const Color(0xFF92400E),
      ),
      (
        date: today.add(const Duration(days: 3)),
        done: false,
        color: const Color(0xFF475569),
      ),
      (
        date: today.subtract(const Duration(days: 2)),
        done: true,
        color: const Color(0xFF475569),
      ),
    ]) {
      await tester.pumpWidget(dates(due: sample.date, completed: sample.done));
      expect(
        tester.widget<Icon>(find.byIcon(Icons.calendar_today_outlined)).color,
        sample.color,
      );
      expect(
        tester.widget<Icon>(find.byIcon(Icons.event_outlined)).color,
        const Color(0xFF475569),
      );
    }
    await tester.pumpWidget(dates());
    expect(
      tester.widget<Icon>(find.byIcon(Icons.calendar_today_outlined)).color,
      const Color(0xFF475569),
    );
    final chips = tester
        .widgetList<Container>(find.byType(Container))
        .where((widget) => widget.decoration is BoxDecoration);
    expect(
      chips.any(
        (chip) =>
            (chip.decoration! as BoxDecoration).color ==
            AppColors.surfaceElevated,
      ),
      isTrue,
    );
  });

  testWidgets('RA-06A: Hai ngày tự xuống hàng ở vùng hẹp, giữ kích thước cũ', (
    tester,
  ) async {
    for (final width in [220.0, 360.0, 700.0]) {
      await tester.pumpWidget(
        dates(
          start: DateTime(2026, 10, 28),
          due: DateTime(2026, 11, 1),
          width: width,
        ),
      );
      expect(tester.takeException(), isNull);
      final wrap = tester.widget<Wrap>(find.byType(Wrap));
      expect([wrap.spacing, wrap.runSpacing], [10, 8]);
      final chips = find.descendant(
        of: find.byType(Wrap),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Container && widget.constraints?.maxHeight == 32,
        ),
      );
      expect(chips, findsNWidgets(2));
      if (width == 220) {
        expect(
          tester.getTopLeft(chips.at(1)).dy,
          greaterThan(tester.getTopLeft(chips.at(0)).dy),
        );
      }
    }
  });

  test('RA-06A: Vùng ngày của thẻ chỉ trình bày dữ liệu và callback', () {
    final file = File(
      'lib/features/board/presentation/widgets/card_dates_section.dart',
    );
    expect(file.existsSync(), isTrue);
    final source = file.readAsStringSync();
    for (final forbidden in [
      'CardModel',
      'Repository',
      'Bloc',
      'showDatePicker',
      'data/',
    ]) {
      expect(source, isNot(contains(forbidden)));
    }
    final screen = File(
      'lib/features/board/presentation/widgets/card_editor.dart',
    ).readAsStringSync();
    expect(screen, contains('CardDatesSection('));
    expect(screen, isNot(contains('_resolveDueDateVisuals')));
  });
}

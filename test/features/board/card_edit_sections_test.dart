import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taks_management_kanban/core/theme/app_colors.dart';
import 'package:taks_management_kanban/core/theme/app_theme.dart';
import 'package:taks_management_kanban/features/board/domain/entities/card_subtask.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/card_description_section.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/card_subtasks_section.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/card_title_section.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/card_labels_section.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/card_assignees_section.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board_label.dart';
import 'package:taks_management_kanban/features/board/domain/entities/card_assignee.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board_member.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/card_assignee_picker.dart';

void main() {
  testWidgets('RA-06F: Trình chọn phát đúng thành viên và trạng thái đã gán', (
    tester,
  ) async {
    const members = [
      BoardMember(id: 'a', boardId: 'b', userId: 'user-a', fullName: 'An'),
      BoardMember(
        id: 'b',
        boardId: 'b',
        userId: 'user-b',
        email: 'b@example.test',
      ),
    ];
    final calls = <(String, bool)>[];
    Widget build(List<String> assigned) => MaterialApp(
      theme: AppTheme.lightTheme,
      home: Scaffold(
        body: CardAssigneePicker(
          members: members,
          assignedIds: assigned,
          onToggle: (member, selected) => calls.add((member.userId, selected)),
        ),
      ),
    );
    await tester.pumpWidget(build(['user-a']));
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
    await tester.tap(find.text('An'));
    await tester.tap(find.text('b@example.test'));
    expect(calls, [('user-a', true), ('user-b', false)]);
    await tester.pumpWidget(build(['user-b']));
    await tester.pumpAndSettle();
    final selectedRow = find.ancestor(
      of: find.text('b@example.test'),
      matching: find.byType(AnimatedContainer),
    );
    expect(
      find.descendant(
        of: selectedRow,
        matching: find.byIcon(Icons.check_circle_rounded),
      ),
      findsOneWidget,
    );
    expect(members, hasLength(2));
  });

  testWidgets('RA-06F: Trình chọn rỗng và khoảng tránh đáy giữ nguyên', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: MediaQuery(
            data: const MediaQueryData(padding: EdgeInsets.only(bottom: 24)),
            child: CardAssigneePicker(
              members: const [],
              assignedIds: const [],
              onToggle: (_, _) {},
            ),
          ),
        ),
      ),
    );
    expect(find.text('Bảng hiện chưa có thành viên nào khác.'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_rounded), findsNothing);
    final padding = tester.widget<SliverPadding>(
      find
          .descendant(
            of: find.byType(CardAssigneePicker),
            matching: find.byType(SliverPadding),
          )
          .first,
    );
    expect(padding.padding, const EdgeInsets.fromLTRB(20, 20, 20, 40));
  });

  testWidgets('RA-06F: Tên thành viên rỗng không gây lỗi lấy chữ đầu', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: CardAssigneePicker(
            members: const [
              BoardMember(id: 'a', boardId: 'b', userId: 'u', fullName: ''),
            ],
            assignedIds: const [],
            onToggle: (_, _) {},
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('U'), findsOneWidget);
  });

  testWidgets('RA-06F: Danh sách dài cuộn được trong giới hạn modal', (
    tester,
  ) async {
    String? selected;
    final members = [
      for (var i = 0; i < 50; i++)
        BoardMember(
          id: '$i',
          boardId: 'b',
          userId: '$i',
          fullName: 'Thành viên $i',
        ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showModalBottomSheet(
                context: context,
                builder: (_) => CardAssigneePicker(
                  members: members,
                  assignedIds: const [],
                  onToggle: (member, _) => selected = member.userId,
                ),
              ),
              child: const Text('Mở'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Mở'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Thành viên 0'), findsOneWidget);
    final builtRows = find.byType(CircleAvatar).evaluate().length;
    expect(builtRows, lessThan(20));
    final last = find.text('Thành viên 49');
    await tester.scrollUntilVisible(last, 225);
    await tester.tap(last);
    expect(selected, '49');
    await tester.pumpWidget(const SizedBox());
  });
  test(
    'RA-06F: Trình chọn giao việc không sở hữu nghiệp vụ hoặc dữ liệu thẻ',
    () {
      final file = File(
        'lib/features/board/presentation/widgets/card_assignee_picker.dart',
      );
      expect(file.existsSync(), isTrue);
      final source = file.readAsStringSync();
      for (final forbidden in [
        'Repository',
        'Bloc',
        'data/',
        'Navigator.',
        'KanbanCard',
        'setState(',
      ]) {
        expect(source, isNot(contains(forbidden)));
      }
      final screen = File(
        'lib/features/board/presentation/widgets/card_editor.dart',
      ).readAsStringSync();
      expect(screen, contains('CardAssigneePicker('));
      expect(screen, isNot(contains('GIAO VIỆC CHO THÀNH VIÊN')));
    },
  );
  testWidgets(
    'RA-06E: Nhãn giữ tên/màu dự phòng và callback ở nhãn lẫn nút thêm',
    (tester) async {
      var opens = 0;
      const labels = [
        BoardLabel(
          id: 'a',
          boardId: 'b',
          name: '  Đang làm  ',
          colorHex: '#abcdef',
        ),
        BoardLabel(id: 'b', boardId: 'b', name: ' ', colorHex: 'không hợp lệ'),
      ];
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: SizedBox(
              width: 220,
              child: CardLabelsSection(labels: labels, onManage: () => opens++),
            ),
          ),
        ),
      );
      expect(find.text('Đang làm'), findsOneWidget);
      final unnamed = find.byWidgetPredicate(
        (widget) =>
            widget is Container &&
            widget.constraints?.maxWidth == 24 &&
            widget.constraints?.maxHeight == 28,
      );
      expect(
        (tester.widget<Container>(unnamed).decoration! as BoxDecoration).color,
        AppColors.primary,
      );
      final named = tester
          .widgetList<Container>(find.byType(Container))
          .where(
            (widget) =>
                widget.decoration is BoxDecoration &&
                (widget.decoration! as BoxDecoration).color ==
                    const Color(0xffabcdef),
          );
      expect(named, hasLength(1));
      await tester.tap(find.text('Đang làm'));
      await tester.tap(unnamed);
      await tester.tap(find.text('Thêm nhãn'));
      expect(opens, 3);
      expect(labels.first.name, '  Đang làm  ');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'RA-06E: Người phụ trách giữ chữ viết tắt, tên trống và cuộn ngang',
    (tester) async {
      var opens = 0;
      final people = [
        const CardAssignee(id: 'a', name: 'Khánh'),
        const CardAssignee(id: 'b'),
        for (var i = 0; i < 6; i++)
          CardAssignee(id: '$i', name: 'Thành viên $i'),
      ];
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: SizedBox(
              width: 120,
              child: CardAssigneesSection(
                assignees: people,
                onManage: () => opens++,
              ),
            ),
          ),
        ),
      );
      expect(find.text('K'), findsOneWidget);
      expect(find.text('U'), findsOneWidget);
      expect(
        tester
            .widget<SingleChildScrollView>(find.byType(SingleChildScrollView))
            .scrollDirection,
        Axis.horizontal,
      );
      await tester.tap(find.byTooltip('Khánh'));
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(-500, 0),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.person_add_alt_1_outlined));
      expect(opens, 2);
      expect(people, hasLength(8));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('RA-06E: Vùng quan hệ rỗng vẫn mở được trình quản lý', (
    tester,
  ) async {
    var labels = 0, people = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: Column(
            children: [
              CardLabelsSection(labels: const [], onManage: () => labels++),
              CardAssigneesSection(
                assignees: const [],
                onManage: () => people++,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.text('Thêm nhãn'));
    await tester.tap(find.byIcon(Icons.person_add_alt_1_outlined));
    expect([labels, people], [1, 1]);
    expect(find.byType(CircleAvatar), findsNothing);
  });
  test('RA-06E: Nhãn và người phụ trách chỉ trình bày entity qua callback', () {
    for (final name in ['card_labels_section', 'card_assignees_section']) {
      final file = File('lib/features/board/presentation/widgets/$name.dart');
      expect(file.existsSync(), isTrue);
      final source = file.readAsStringSync();
      for (final forbidden in [
        'Repository',
        'Bloc',
        'data/',
        'showModalBottomSheet',
        'Navigator.',
        'KanbanCard',
      ]) {
        expect(source, isNot(contains(forbidden)));
      }
    }
    final screen = File(
      'lib/features/board/presentation/widgets/card_editor.dart',
    ).readAsStringSync();
    expect(screen, contains('CardLabelsSection('));
    expect(screen, contains('CardAssigneesSection('));
  });
  testWidgets(
    'RA-06D: Tiêu đề giữ bản nháp/focus và gửi callback nhập/hoàn thành',
    (tester) async {
      final controller = TextEditingController(text: 'Tiêu đề cũ');
      final focus = FocusNode();
      addTearDown(controller.dispose);
      addTearDown(focus.dispose);
      var submits = 0, toggles = 0;
      Widget build(bool completed) => MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: CardTitleSection(
            controller: controller,
            focusNode: focus,
            isCompleted: completed,
            onSubmit: () => submits++,
            onToggleCompletion: () => toggles++,
          ),
        ),
      );
      await tester.pumpWidget(build(false));
      await tester.tap(find.byType(TextFormField));
      await tester.enterText(find.byType(TextFormField), 'Bản nháp');
      await tester.pumpWidget(build(true));
      expect(controller.text, 'Bản nháp');
      expect(focus.hasFocus, isTrue);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      expect(submits, 1);
      await tester.tap(find.byIcon(Icons.check));
      expect(toggles, 1);
      await tester.pumpWidget(const SizedBox());
      controller.text = 'Còn dùng được';
      focus.addListener(() {});
    },
  );

  testWidgets(
    'RA-06D: Tiêu đề hoàn thành giữ kiểu gạch ngang và bố cục nhiều dòng',
    (tester) async {
      final controller = TextEditingController(
        text: 'Tiêu đề dài tự xuống dòng trong chiều rộng màn hình',
      );
      final focus = FocusNode();
      addTearDown(controller.dispose);
      addTearDown(focus.dispose);
      for (final completed in [false, true]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: SizedBox(
                width: 320,
                child: CardTitleSection(
                  controller: controller,
                  focusNode: focus,
                  isCompleted: completed,
                  onSubmit: () {},
                  onToggleCompletion: () {},
                ),
              ),
            ),
          ),
        );
        final field = tester.widget<EditableText>(find.byType(EditableText));
        expect(
          field.style.decoration,
          completed ? TextDecoration.lineThrough : TextDecoration.none,
        );
        expect(
          field.style.color,
          completed ? AppColors.textSecondary : AppColors.textPrimary,
        );
        expect(field.maxLines, isNull);
        expect(
          find.byIcon(Icons.check),
          completed ? findsOneWidget : findsNothing,
        );
        expect(find.byType(RepaintBoundary), findsWidgets);
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox());
    },
  );
  test('RA-06D: Tiêu đề chỉ nhận controller/focus/trạng thái và callback', () {
    final file = File(
      'lib/features/board/presentation/widgets/card_title_section.dart',
    );
    expect(file.existsSync(), isTrue);
    final source = file.readAsStringSync();
    for (final forbidden in [
      'Repository',
      'Bloc',
      'KanbanCard',
      'TextEditingController()',
      'FocusNode()',
      '.dispose()',
    ]) {
      expect(source, isNot(contains(forbidden)));
    }
    expect(
      File('lib/features/board/presentation/widgets/card_editor.dart')
          .readAsStringSync(),
      contains('CardTitleSection('),
    );
  });
  testWidgets('RA-06C: Mô tả giữ controller, focus và bản nháp khi dựng lại', (
    tester,
  ) async {
    final controller = TextEditingController(text: 'Mô tả ban đầu');
    final focus = FocusNode();
    addTearDown(controller.dispose);
    addTearDown(focus.dispose);
    Widget build(bool editing) => MaterialApp(
      theme: AppTheme.lightTheme,
      home: Scaffold(
        body: CardDescriptionSection(
          controller: controller,
          focusNode: focus,
          isEditing: editing,
        ),
      ),
    );
    await tester.pumpWidget(build(false));
    final field = tester.widget<TextFormField>(find.byType(TextFormField));
    expect(field.controller, same(controller));
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).focusNode,
      same(focus),
    );
    await tester.tap(find.byType(TextFormField));
    await tester.enterText(find.byType(TextFormField), 'Bản nháp chưa lưu');
    await tester.pumpWidget(build(true));
    expect(controller.text, 'Bản nháp chưa lưu');
    expect(focus.hasFocus, isTrue);
    final border =
        tester
                .widgetList<Container>(find.byType(Container))
                .map((c) => c.decoration)
                .whereType<BoxDecoration>()
                .single
                .border!
            as Border;
    expect(border.top, const BorderSide(color: AppColors.primary, width: 1.5));
    await tester.pumpWidget(const SizedBox());
    controller.text = 'Controller vẫn thuộc màn hình';
    focus.addListener(() {});
    expect(controller.text, 'Controller vẫn thuộc màn hình');
  });

  testWidgets('Mô tả định dạng vùng chọn và hiển thị đậm khi xem', (
    tester,
  ) async {
    final controller = TextEditingController(text: 'Quan trọng');
    final focus = FocusNode();
    addTearDown(controller.dispose);
    addTearDown(focus.dispose);
    Widget build(bool editing) => MaterialApp(
      home: Scaffold(
        body: CardDescriptionSection(
          controller: controller,
          focusNode: focus,
          isEditing: editing,
        ),
      ),
    );
    await tester.pumpWidget(build(true));
    controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: controller.text.length,
    );
    await tester.tap(find.byTooltip('In đậm'));
    expect(controller.text, '**Quan trọng**');
    await tester.pumpWidget(build(false));
    expect(find.text('Quan trọng', findRichText: true), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);
  });

  testWidgets('RA-06C: Checklist tính tiến độ và gửi đúng chỉ số thao tác', (
    tester,
  ) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    int? toggled, deleted;
    var adds = 0;
    const tasks = [
      CardSubtask(
        id: 'a',
        cardId: 'c',
        title: 'Đã xong',
        position: 1,
        isCompleted: true,
      ),
      CardSubtask(id: 'b', cardId: 'c', title: 'Chưa xong', position: 2),
    ];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: CardSubtasksSection(
            subtasks: tasks,
            controller: controller,
            onToggle: (index) => toggled = index,
            onDelete: (index) => deleted = index,
            onAdd: () => adds++,
          ),
        ),
      ),
    );
    expect(find.text('50%'), findsOneWidget);
    expect(
      tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      .5,
    );
    expect(
      tester.widget<Text>(find.text('Đã xong')).style!.decoration,
      TextDecoration.lineThrough,
    );
    final toggles = find.byWidgetPredicate(
      (widget) =>
          widget is Container &&
          widget.constraints?.maxWidth == 16 &&
          widget.constraints?.maxHeight == 16,
    );
    await tester.tap(toggles.at(1));
    expect(toggled, 1);
    await tester.tap(find.byIcon(Icons.close).first);
    expect(deleted, 0);
    await tester.enterText(find.byType(TextField), 'Việc mới');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.tap(find.byIcon(Icons.add));
    expect(adds, 2);
    expect(controller.text, 'Việc mới');
    expect(tasks, hasLength(2));
    await tester.pumpWidget(const SizedBox());
    controller.text = 'Vẫn dùng được';
  });

  testWidgets('RA-06C: Checklist rỗng an toàn và giữ ô nhập khi dữ liệu đổi', (
    tester,
  ) async {
    final controller = TextEditingController(text: 'Đang nhập');
    addTearDown(controller.dispose);
    Widget build(List<CardSubtask> tasks) => MaterialApp(
      theme: AppTheme.lightTheme,
      home: Scaffold(
        body: SizedBox(
          width: 320,
          child: CardSubtasksSection(
            subtasks: tasks,
            controller: controller,
            onToggle: (_) {},
            onDelete: (_) {},
            onAdd: () {},
          ),
        ),
      ),
    );
    await tester.pumpWidget(build([]));
    expect(find.text('0%'), findsOneWidget);
    expect(
      tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      0,
    );
    await tester.pumpWidget(
      build(const [
        CardSubtask(
          id: 'a',
          cardId: 'c',
          title: 'Việc mới từ nơi khác',
          position: 1,
          isCompleted: true,
        ),
      ]),
    );
    expect(find.text('100%'), findsOneWidget);
    expect(controller.text, 'Đang nhập');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  test('RA-06C: Mô tả và việc phụ là widget không sở hữu nghiệp vụ lưu', () {
    for (final name in ['card_description_section', 'card_subtasks_section']) {
      final file = File('lib/features/board/presentation/widgets/$name.dart');
      expect(file.existsSync(), isTrue);
      final source = file.readAsStringSync();
      for (final forbidden in [
        'Repository',
        'Bloc',
        'data/',
        'TextEditingController()',
        'FocusNode()',
        '.dispose()',
        'UuidService',
      ]) {
        expect(source, isNot(contains(forbidden)));
      }
    }
    final screen = File(
      'lib/features/board/presentation/widgets/card_editor.dart',
    ).readAsStringSync();
    expect(screen, contains('CardDescriptionSection('));
    expect(screen, contains('CardChecklistsSection('));
  });
}

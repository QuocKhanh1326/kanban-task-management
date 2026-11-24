import 'dart:io';

import 'package:flutter/material.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/label_list_content.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board_label.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/label_state.dart';

import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('RA-05H: Danh sách lọc đúng, hiển thị đã gán và phát callback', (
    tester,
  ) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    String? toggled, edited, searched;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LabelListContent(
            state: const LabelLoaded(
              labels: [
                BoardLabel(
                  id: 'a',
                  boardId: 'b',
                  name: 'Đang làm',
                  colorHex: '#123456',
                ),
                BoardLabel(
                  id: 'c',
                  boardId: 'b',
                  name: 'Chờ',
                  colorHex: '#654321',
                ),
              ],
            ),
            query: 'đang',
            isCard: true,
            assignedIds: const ['a', 'a'],
            searchController: controller,
            onSearchChanged: (value) => searched = value,
            onToggle: (label) => toggled = label.id,
            onEdit: (label) => edited = label.id,
          ),
        ),
      ),
    );
    expect(find.text('Chờ'), findsNothing);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    expect(find.text('Đã chọn: 2'), findsOneWidget);
    await tester.tap(find.text('Đang làm'));
    expect(toggled, 'a');
    await tester.tap(find.byIcon(Icons.edit_square));
    expect(edited, 'a');
    await tester.enterText(find.byType(TextField), 'Tìm mới');
    expect(searched, 'Tìm mới');
    expect(controller.text, 'Tìm mới');
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('RA-05H: Giữ nhãn cũ khi lỗi, phân biệt đang tải với rỗng', (
    tester,
  ) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    Widget build(LabelState state) => MaterialApp(
      home: Scaffold(
        body: LabelListContent(
          state: state,
          query: '',
          isCard: false,
          assignedIds: const [],
          searchController: controller,
          onSearchChanged: (_) {},
          onToggle: (_) {},
          onEdit: (_) {},
        ),
      ),
    );
    await tester.pumpWidget(
      build(
        const LabelFailureState(
          message: 'Lỗi thử',
          previousLabels: [
            BoardLabel(
              id: 'a',
              boardId: 'b',
              name: 'Nhãn cũ',
              colorHex: '#123456',
            ),
          ],
        ),
      ),
    );
    expect(find.text('Nhãn cũ'), findsOneWidget);
    await tester.pumpWidget(build(LabelLoading()));
    expect(find.textContaining('Chưa có nhãn nào'), findsNothing);
    await tester.pumpWidget(build(const LabelLoaded(labels: [])));
    expect(find.textContaining('Chưa có nhãn nào'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
  test('RA-05H: Danh sách nhãn là thành phần riêng không giữ hạ tầng', () {
    final file = File(
      'lib/features/board/presentation/widgets/label_list_content.dart',
    );
    expect(file.existsSync(), isTrue);
    final source = file.readAsStringSync();
    expect(source.contains('context.read<'), isFalse);
    expect(source.contains('TextEditingController()'), isFalse);
  });
}

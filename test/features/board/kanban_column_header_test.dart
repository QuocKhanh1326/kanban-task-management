import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/kanban_column_header.dart';

void main() {
  testWidgets(
    'Tiêu đề cột: lưu tên đã cắt khoảng trắng và giữ bản nháp khi dữ liệu đổi',
    (tester) async {
      final renamed = <String>[];
      Widget host(String title) => MaterialApp(
        home: Scaffold(
          body: KanbanColumnHeader(
            title: title,
            cardCount: 3,
            onRename: renamed.add,
            onCreateCard: () {},
            onDelete: () {},
          ),
        ),
      );
      await tester.pumpWidget(host('Cột cũ'));
      await tester.tap(find.text('Cột cũ'));
      await tester.pump();
      await tester.enterText(find.byType(TextField), '  Bản nháp  ');
      await tester.pumpWidget(host('Tên mới từ xa'));
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '  Bản nháp  ',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(renamed, ['Bản nháp']);
      expect(find.text('3'), findsOneWidget);
    },
  );

  testWidgets(
    'Tiêu đề cột: tên rỗng phục hồi tên hiện tại, thêm/xóa đúng callback',
    (tester) async {
      final renamed = <String>[];
      var created = 0;
      var deleted = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: KanbanColumnHeader(
              title: 'Cột',
              cardCount: 0,
              onRename: renamed.add,
              onCreateCard: () => created++,
              onDelete: () => deleted++,
            ),
          ),
        ),
      );
      await tester.tap(find.text('Cột'));
      await tester.pump();
      await tester.enterText(find.byType(TextField), ' ');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(renamed, isEmpty);
      expect(find.text('Cột'), findsOneWidget);
      await tester.tap(find.byTooltip('Thêm thẻ'));
      expect(created, 1);
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xóa cột'));
      await tester.pumpAndSettle();
      expect(deleted, 1);
    },
  );
}

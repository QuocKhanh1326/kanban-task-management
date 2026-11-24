import 'dart:io';

import 'package:flutter/material.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/board_delete_dialog.dart';

import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'RA-05D: Hủy không xác nhận, đồng ý đóng dialog rồi gọi callback',
    (tester) async {
      var confirmations = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showDialog(
                  context: context,
                  builder: (_) => BoardDeleteDialog(
                    boardTitle: 'Bảng thử',
                    onConfirm: () => confirmations++,
                  ),
                ),
                child: const Text('Mở xác nhận'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Mở xác nhận'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hủy'));
      await tester.pumpAndSettle();
      expect(confirmations, 0);
      expect(find.byType(BoardDeleteDialog), findsNothing);
      await tester.tap(find.text('Mở xác nhận'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Xóa bảng'));
      await tester.pumpAndSettle();
      expect(confirmations, 1);
      expect(find.byType(BoardDeleteDialog), findsNothing);
    },
  );
  test('RA-05D: Dashboard không đăng ký FCM hoặc giữ nội dung dialog', () {
    final source = File(
      'lib/features/board/presentation/screens/dashboard_screen.dart',
    ).readAsStringSync();
    expect(source, isNot(contains('PushNotificationService')));
    expect(source, isNot(contains('SupabaseService')));
    expect(source, isNot(contains('return AlertDialog(')));
    expect(
      File('lib/features/board/presentation/widgets/board_delete_dialog.dart')
          .existsSync(),
      isTrue,
    );
  });
}

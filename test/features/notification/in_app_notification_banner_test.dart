import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taks_management_kanban/features/notification/presentation/widgets/in_app_notification_banner.dart';
import 'package:taks_management_kanban/core/widgets/kanban_logo.dart';

void main() {
  group('InAppNotificationWidget Tests', () {
    testWidgets(
      'TC_BANNER_001: Hiển thị đúng thông báo thông thường với 1 nút Đánh dấu đã đọc không icon',
      (tester) async {
        bool markAsReadCalled = false;
        bool tapCalled = false;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Stack(
                children: [
                  InAppNotificationWidget(
                    title: 'KBoard',
                    message: 'Nguyễn Văn A đã thêm bạn vào dự án mới',
                    type: 'ASSIGNED',
                    actorName: 'Nguyễn Văn A',
                    createdAt: DateTime.now(),
                    notificationId: 'notif-1',
                    onTap: () => tapCalled = true,
                    onReply: () {},
                    onMarkAsRead: () => markAsReadCalled = true,
                    onDismissed: () {},
                  ),
                ],
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        // Kiểm tra Logo app
        expect(find.byType(KanbanLogo), findsOneWidget);

        // Kiểm tra Header
        expect(find.text('KBoard'), findsOneWidget);
        expect(find.text('Vừa xong'), findsOneWidget);

        // Kiểm tra Body
        expect(
          find.text('Nguyễn Văn A đã thêm bạn vào dự án mới'),
          findsOneWidget,
        );

        // Kiểm tra nút Đánh dấu đã đọc
        expect(find.text('Đánh dấu đã đọc'), findsOneWidget);

        // Xác nhận không có nút Trả lời đối với thông báo thường
        expect(find.text('Trả lời'), findsNothing);

        // Kiểm tra Avatar viết tắt NA (Nguyễn Văn A)
        expect(find.text('NA'), findsOneWidget);

        // Bấm nút Đánh dấu đã đọc
        await tester.tap(find.text('Đánh dấu đã đọc'));
        await tester.pumpAndSettle();
        expect(markAsReadCalled, isTrue);
        expect(tapCalled, isFalse);
      },
    );

    testWidgets(
      'TC_BANNER_002: Hiển thị đúng thông báo tag tên với @ABC và 2 nút Trả lời + Đánh dấu đã đọc không icon',
      (tester) async {
        bool replyCalled = false;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Stack(
                children: [
                  InAppNotificationWidget(
                    title: 'KBoard',
                    message: 'Hãy xem lại API này nhé',
                    type: 'COMMENT_MENTION',
                    actorName: 'Trần Thị B',
                    createdAt: DateTime.now(),
                    notificationId: 'notif-2',
                    onTap: () {},
                    onReply: () => replyCalled = true,
                    onMarkAsRead: () {},
                    onDismissed: () {},
                  ),
                ],
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        // Kiểm tra Header
        expect(find.text('KBoard'), findsOneWidget);

        // Kiểm tra định dạng @Trần Thị B
        expect(find.textContaining('@Trần Thị B'), findsOneWidget);
        expect(find.textContaining('Hãy xem lại API này nhé'), findsOneWidget);

        // Kiểm tra cả 2 nút hành động
        expect(find.text('Trả lời'), findsOneWidget);
        expect(find.text('Đánh dấu đã đọc'), findsOneWidget);

        // Bấm nút Trả lời
        await tester.tap(find.text('Trả lời'));
        await tester.pumpAndSettle();
        expect(replyCalled, isTrue);
      },
    );

    testWidgets('TC_BANNER_003: Chạm vào thân banner gọi callback onTap', (
      tester,
    ) async {
      bool tapCalled = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                InAppNotificationWidget(
                  title: 'KBoard',
                  message: 'Thẻ công việc đã hoàn thành',
                  type: 'STATUS_CHANGED',
                  actorName: 'Lê Văn C',
                  createdAt: DateTime.now(),
                  notificationId: 'notif-3',
                  onTap: () => tapCalled = true,
                  onReply: () {},
                  onMarkAsRead: () {},
                  onDismissed: () {},
                ),
              ],
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Bấm vào phần thân banner
      await tester.tap(find.byType(InkWell).first);
      await tester.pumpAndSettle();

      expect(tapCalled, isTrue);
    });
  });
}

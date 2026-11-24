import 'package:flutter_test/flutter_test.dart';
import 'package:taks_management_kanban/features/notification/data/models/notification_model.dart';

void main() {
  group('NotificationModel Tests', () {
    final now = DateTime(2026, 10, 18, 14, 0, 0);

    test(
      '1. fromMap ánh xạ chuẩn xác dữ liệu PostgREST kèm nested profiles',
      () {
        final map = {
          'id': 'notif-1',
          'user_id': 'user-100',
          'actor_id': 'actor-200',
          'board_id': 'board-1',
          'card_id': 'card-1',
          'title': 'Bạn được giao nhiệm vụ mới',
          'type': 'CARD_ASSIGNED',
          'message': 'Nguyễn Văn A đã thêm bạn vào thẻ Thiết kế giao diện',
          'is_read': false,
          'created_at': now.toIso8601String(),
          'profiles': {
            'id': 'actor-200',
            'full_name': 'Nguyễn Văn A',
            'avatar_url': 'https://example.com/avatar.png',
            'email': 'a@example.com',
          },
        };

        final model = NotificationModel.fromMap(map);

        expect(model.id, 'notif-1');
        expect(model.userId, 'user-100');
        expect(model.actorId, 'actor-200');
        expect(model.actorName, 'Nguyễn Văn A');
        expect(model.actorAvatarUrl, 'https://example.com/avatar.png');
        expect(model.boardId, 'board-1');
        expect(model.cardId, 'card-1');
        expect(model.title, 'Bạn được giao nhiệm vụ mới');
        expect(model.type, 'CARD_ASSIGNED');
        expect(
          model.message,
          'Nguyễn Văn A đã thêm bạn vào thẻ Thiết kế giao diện',
        );
        expect(model.isRead, false);
        expect(model.createdAt, now);
        expect(model.isAssignment, true);
        expect(model.isMention, false);
      },
    );

    test('2. fromMap hỗ trợ fallback phẳng và alias profiles', () {
      final map = {
        'id': 'notif-2',
        'userId': 'user-100',
        'actorId': 'actor-300',
        'actor_name': 'Trần Thị B',
        'actor_avatar_url': 'https://example.com/b.png',
        'boardId': 'board-2',
        'title': 'Nhắc tên trong bình luận',
        'type': 'MENTION',
        'message': 'Trần Thị B đã nhắc đến bạn: @User xem nhé',
        'isRead': true,
        'createdAt': now.toIso8601String(),
      };

      final model = NotificationModel.fromMap(map);

      expect(model.id, 'notif-2');
      expect(model.userId, 'user-100');
      expect(model.actorId, 'actor-300');
      expect(model.actorName, 'Trần Thị B');
      expect(model.actorAvatarUrl, 'https://example.com/b.png');
      expect(model.boardId, 'board-2');
      expect(model.cardId, null);
      expect(model.isRead, true);
      expect(model.isMention, true);
      expect(model.isAssignment, false);
    });

    test('3. toMap và toJson xuất dữ liệu đầy đủ', () {
      final model = NotificationModel(
        id: 'notif-3',
        userId: 'user-1',
        actorId: 'actor-1',
        actorName: 'Lê C',
        actorAvatarUrl: 'https://example.com/c.png',
        boardId: 'board-1',
        cardId: 'card-99',
        title: 'Nhắc nhở hạn chót',
        type: 'REMINDER',
        message: 'Thẻ sắp đến hạn hôm nay',
        isRead: false,
        createdAt: now,
      );

      final map = model.toMap();
      final json = model.toJson();

      expect(map['id'], 'notif-3');
      expect(map['user_id'], 'user-1');
      expect(map['actor_id'], 'actor-1');
      expect(map['actor_name'], 'Lê C');
      expect(map['actor_avatar_url'], 'https://example.com/c.png');
      expect(map['card_id'], 'card-99');
      expect(map['is_read'], false);
      expect(json, map);
    });

    test('4. copyWith cập nhật chính xác các trường', () {
      final original = NotificationModel(
        id: 'notif-4',
        userId: 'user-1',
        actorId: 'actor-1',
        boardId: 'board-1',
        title: 'Tiêu đề cũ',
        type: 'SYSTEM',
        message: 'Nội dung cũ',
        isRead: false,
        createdAt: now,
      );

      final updated = original.copyWith(title: 'Tiêu đề mới', isRead: true);

      expect(updated.id, original.id);
      expect(updated.title, 'Tiêu đề mới');
      expect(updated.isRead, true);
      expect(updated.message, 'Nội dung cũ');
    });

    test('5. Định dạng thời gian tương đối chuẩn 100% tiếng Việt có dấu', () {
      final base = DateTime(2026, 10, 18, 14, 0, 0);

      // Dưới 45 giây
      expect(
        NotificationModel.formatRelativeTime(
          base.subtract(const Duration(seconds: 20)),
          base,
        ),
        'Vừa xong',
      );
      // Thời gian tương lai hoặc sai lệch âm
      expect(
        NotificationModel.formatRelativeTime(
          base.add(const Duration(seconds: 5)),
          base,
        ),
        'Vừa xong',
      );
      // Phút
      expect(
        NotificationModel.formatRelativeTime(
          base.subtract(const Duration(minutes: 5)),
          base,
        ),
        '5 phút trước',
      );
      // Giờ
      expect(
        NotificationModel.formatRelativeTime(
          base.subtract(const Duration(hours: 3)),
          base,
        ),
        '3 giờ trước',
      );
      // Ngày
      expect(
        NotificationModel.formatRelativeTime(
          base.subtract(const Duration(days: 4)),
          base,
        ),
        '4 ngày trước',
      );
      // Tuần
      expect(
        NotificationModel.formatRelativeTime(
          base.subtract(const Duration(days: 14)),
          base,
        ),
        '2 tuần trước',
      );
      // Trên 30 ngày (ngày cụ thể DD/MM/YYYY)
      final oldDate = DateTime(2026, 8, 15, 10, 0, 0);
      expect(NotificationModel.formatRelativeTime(oldDate, base), '15/08/2026');
    });

    test('6. So sánh bằng nhau và hashCode', () {
      final itemA = NotificationModel(
        id: 'notif-1',
        userId: 'u1',
        actorId: 'a1',
        boardId: 'b1',
        title: 'T1',
        type: 'SYSTEM',
        message: 'M1',
        createdAt: now,
      );
      final itemB = NotificationModel(
        id: 'notif-1',
        userId: 'u1',
        actorId: 'a1',
        boardId: 'b1',
        title: 'T1',
        type: 'SYSTEM',
        message: 'M1',
        createdAt: now,
      );
      final itemC = itemA.copyWith(title: 'T2');

      expect(itemA, equals(itemB));
      expect(itemA.hashCode, equals(itemB.hashCode));
      expect(itemA == itemC, false);
    });
  });
}

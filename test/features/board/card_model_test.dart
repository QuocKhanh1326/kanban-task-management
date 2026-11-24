import 'package:flutter_test/flutter_test.dart';
import 'package:taks_management_kanban/features/board/data/models/card_model.dart';

void main() {
  group('TC_CARD_MODEL_001: Kiểm thử CardModel serialization và copyWith', () {
    final testJson = {
      'id': 'card-123',
      'column_id': 'col-456',
      'board_id': 'board-789',
      'title': 'Hoàn thiện chức năng kéo thả',
      'description': 'Mô tả chi tiết công việc',
      'position': 65536.0,
      'start_date': '2026-09-28T09:00:00.000Z',
      'due_date': '2026-10-01T10:00:00.000Z',
      'is_completed': false,
      'cover_url': 'https://example.com/cover.jpg',
      'created_by': 'user-001',
      'created_at': '2026-09-27T08:00:00.000Z',
      'subtasks': [
        {
          'id': 'sub-1',
          'card_id': 'card-123',
          'title': 'Việc 1',
          'is_completed': true,
          'position': 65536.0,
        },
        {
          'id': 'sub-2',
          'card_id': 'card-123',
          'title': 'Việc 2',
          'is_completed': false,
          'position': 131072.0,
        },
      ],
      'comments': [
        {'id': 'cmt-1'},
      ],
      'attachments': [
        {'id': 'att-1'},
      ],
    };

    test('1. fromMap chuyển đổi JSON Map sang CardModel chính xác', () {
      final card = CardModel.fromMap(testJson);

      expect(card.id, equals('card-123'));
      expect(card.columnId, equals('col-456'));
      expect(card.boardId, equals('board-789'));
      expect(card.title, equals('Hoàn thiện chức năng kéo thả'));
      expect(card.description, equals('Mô tả chi tiết công việc'));
      expect(card.position, equals(65536.0));
      expect(card.startDate, isNotNull);
      expect(card.dueDate, isNotNull);
      expect(card.isCompleted, isFalse);
      expect(card.coverUrl, equals('https://example.com/cover.jpg'));
      expect(card.createdBy, equals('user-001'));
      expect(card.subtasksCount, equals(2));
      expect(card.completedSubtasksCount, equals(1));
      expect(card.subtasks.length, equals(2));
      expect(card.subtasks.first.title, equals('Việc 1'));
      expect(card.commentsCount, equals(1));
      expect(card.attachmentsCount, equals(1));
    });

    test('2. toMap tạo Map chuẩn cho thao tác lưu trữ Supabase', () {
      final card = CardModel(
        id: 'card-123',
        columnId: 'col-456',
        boardId: 'board-789',
        title: 'Hoàn thiện chức năng kéo thả',
        position: 65536.0,
        description: 'Mô tả chi tiết',
        startDate: DateTime.parse('2026-09-28T09:00:00.000Z'),
      );

      final map = card.toMap();

      expect(map['id'], equals('card-123'));
      expect(map['column_id'], equals('col-456'));
      expect(map['board_id'], equals('board-789'));
      expect(map['title'], equals('Hoàn thiện chức năng kéo thả'));
      expect(map['position'], equals(65536.0));
      expect(map['description'], equals('Mô tả chi tiết'));
      expect(map['start_date'], equals('2026-09-28T09:00:00.000Z'));
      expect(map['is_completed'], isFalse);
    });

    test('3. copyWith hỗ trợ Optimistic UI cập nhật vị trí và cột mới', () {
      final card = CardModel(
        id: 'card-123',
        columnId: 'col-456',
        boardId: 'board-789',
        title: 'Thẻ kiểm thử',
        position: 65536.0,
      );

      final updatedCard = card.copyWith(
        columnId: 'col-new',
        position: 98304.0,
        startDate: DateTime.parse('2026-09-28T09:00:00.000Z'),
      );

      expect(updatedCard.id, equals('card-123'));
      expect(updatedCard.columnId, equals('col-new'));
      expect(updatedCard.position, equals(98304.0));
      expect(updatedCard.title, equals('Thẻ kiểm thử'));
      expect(updatedCard.startDate, isNotNull);
    });

    test('4. copyWith hỗ trợ xóa startDate và dueDate về null bằng cờ clearStartDate/clearDueDate', () {
      final card = CardModel(
        id: 'card-123',
        columnId: 'col-456',
        boardId: 'board-789',
        title: 'Thẻ kiểm thử',
        position: 65536.0,
        startDate: DateTime.parse('2026-09-28T09:00:00.000Z'),
        dueDate: DateTime.parse('2026-09-30T17:00:00.000Z'),
      );

      final clearedCard = card.copyWith(
        clearStartDate: true,
        clearDueDate: true,
      );

      expect(clearedCard.startDate, isNull);
      expect(clearedCard.dueDate, isNull);
      expect(clearedCard.title, equals('Thẻ kiểm thử'));
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:taks_management_kanban/features/board/data/models/subtask_model.dart';

void main() {
  group(
    'TC_SUBTASK_MODEL_001: Kiểm thử SubtaskModel serialization và copyWith',
    () {
      final testJson = {
        'id': 'sub-123',
        'card_id': 'card-456',
        'title': 'Viết unit test cho checklist',
        'is_completed': false,
        'position': 65536.0,
        'created_at': '2026-10-02T08:00:00.000Z',
        'updated_at': '2026-10-02T08:30:00.000Z',
      };

      test('1. fromMap chuyển đổi JSON Map sang SubtaskModel chính xác', () {
        final subtask = SubtaskModel.fromMap(testJson);

        expect(subtask.id, equals('sub-123'));
        expect(subtask.cardId, equals('card-456'));
        expect(subtask.title, equals('Viết unit test cho checklist'));
        expect(subtask.isCompleted, isFalse);
        expect(subtask.position, equals(65536.0));
        expect(subtask.createdAt, isNotNull);
        expect(subtask.updatedAt, isNotNull);
      });

      test('2. toMap tạo Map chuẩn để lưu trữ vào Supabase', () {
        final subtask = SubtaskModel(
          id: 'sub-123',
          cardId: 'card-456',
          title: 'Tích hợp Supabase',
          position: 131072.0,
          isCompleted: true,
        );

        final map = subtask.toMap();

        expect(map['id'], equals('sub-123'));
        expect(map['card_id'], equals('card-456'));
        expect(map['title'], equals('Tích hợp Supabase'));
        expect(map['is_completed'], isTrue);
        expect(map['position'], equals(131072.0));
      });

      test(
        '3. copyWith hỗ trợ cập nhật trạng thái isCompleted và title linh hoạt',
        () {
          final subtask = SubtaskModel(
            id: 'sub-123',
            cardId: 'card-456',
            title: 'Thiết kế giao diện',
            position: 65536.0,
            isCompleted: false,
          );

          final updated = subtask.copyWith(
            isCompleted: true,
            title: 'Thiết kế giao diện hoàn tất',
          );

          expect(updated.id, equals('sub-123'));
          expect(updated.cardId, equals('card-456'));
          expect(updated.title, equals('Thiết kế giao diện hoàn tất'));
          expect(updated.isCompleted, isTrue);
          expect(updated.position, equals(65536.0));
        },
      );
    },
  );
}

import 'package:flutter_test/flutter_test.dart';
import 'package:taks_management_kanban/features/board/data/models/card_model.dart';
import 'package:taks_management_kanban/features/board/data/models/label_model.dart';

void main() {
  group('TC_LABEL_MODEL_001: Kiểm thử LabelModel serialization và CardModel integration', () {
    final testJson = {
      'id': 'lbl-123',
      'board_id': 'board-456',
      'name': 'Giao diện',
      'color_hex': '#6366F1',
      'created_at': '2026-09-30T10:00:00.000Z',
    };

    test('1. fromMap chuyển đổi JSON Map sang LabelModel chính xác', () {
      final label = LabelModel.fromMap(testJson);

      expect(label.id, equals('lbl-123'));
      expect(label.boardId, equals('board-456'));
      expect(label.name, equals('Giao diện'));
      expect(label.colorHex, equals('#6366F1'));
      expect(label.createdAt, isNotNull);
    });

    test('2. toMap tạo Map chuẩn để lưu trữ vào Supabase', () {
      const label = LabelModel(
        id: 'lbl-123',
        boardId: 'board-456',
        name: 'Giao diện',
        colorHex: '#6366F1',
      );

      final map = label.toMap();

      expect(map['id'], equals('lbl-123'));
      expect(map['board_id'], equals('board-456'));
      expect(map['name'], equals('Giao diện'));
      expect(map['color_hex'], equals('#6366F1'));
    });

    test('3. copyWith hỗ trợ cập nhật linh hoạt', () {
      const label = LabelModel(
        id: 'lbl-123',
        boardId: 'board-456',
        name: 'Giao diện',
        colorHex: '#6366F1',
      );

      final updated = label.copyWith(name: 'Frontend', colorHex: '#10B981');

      expect(updated.name, equals('Frontend'));
      expect(updated.colorHex, equals('#10B981'));
      expect(updated.id, equals('lbl-123'));
    });

    test('4. CardModel phân tích quan hệ card_labels chính xác', () {
      final cardJson = {
        'id': 'card-001',
        'column_id': 'col-001',
        'board_id': 'board-456',
        'title': 'Thẻ kiểm thử',
        'position': 65536.0,
        'card_labels': [
          {
            'label': {
              'id': 'lbl-1',
              'board_id': 'board-456',
              'name': 'Bug',
              'color_hex': '#EF4444',
            },
          },
          {
            'label': {
              'id': 'lbl-2',
              'board_id': 'board-456',
              'name': 'Gấp',
              'color_hex': '#F59E0B',
            },
          },
        ],
      };

      final card = CardModel.fromMap(cardJson);

      expect(card.labels.length, equals(2));
      expect(card.labels.first.name, equals('Bug'));
      expect(card.labels.first.colorHex, equals('#EF4444'));
      expect(card.labels.last.name, equals('Gấp'));
      expect(card.labels.last.colorHex, equals('#F59E0B'));
    });
  });
}

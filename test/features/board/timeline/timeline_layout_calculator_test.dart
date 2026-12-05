import 'package:flutter_test/flutter_test.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board_column.dart';
import 'package:taks_management_kanban/features/board/domain/entities/card_dependency.dart';
import 'package:taks_management_kanban/features/board/domain/entities/kanban_card.dart';
import 'package:taks_management_kanban/features/board/domain/timeline/timeline_layout_calculator.dart';

BoardColumn _col(
  String id,
  String title,
  double pos, {
  bool archived = false,
}) {
  return BoardColumn(
    id: id,
    boardId: 'b1',
    title: title,
    position: pos,
    isArchived: archived,
  );
}

KanbanCard _card(
  String id,
  String colId,
  double pos, {
  DateTime? start,
  DateTime? due,
  bool completed = false,
}) {
  return KanbanCard(
    id: id,
    columnId: colId,
    boardId: 'b1',
    title: 'Thẻ $id',
    position: pos,
    startDate: start,
    dueDate: due,
    isCompleted: completed,
  );
}

void main() {
  final today = DateTime(2026, 12, 5, 14, 30);

  group('TimelineLayoutCalculator.build', () {
    test('Phân loại đúng thẻ đủ ngày, thiếu 1 đầu ngày, chưa đặt ngày và bỏ cột lưu trữ', () {
      final columns = [
        _col('c1', 'Phân tích', 1000),
        _col('c2', 'Thực hiện', 2000),
        _col('c3', 'Lưu trữ', 3000, archived: true),
      ];
      final cards = [
        _card(
          'full',
          'c1',
          1000,
          start: DateTime(2026, 12, 2),
          due: DateTime(2026, 12, 6),
        ),
        _card('dueOnly', 'c1', 2000, due: DateTime(2026, 12, 7)),
        _card('startOnly', 'c2', 1000, start: DateTime(2026, 12, 8)),
        _card('noDate', 'c2', 2000),
        _card(
          'archivedCard',
          'c3',
          1000,
          start: DateTime(2026, 12, 1),
          due: DateTime(2026, 12, 3),
        ),
      ];

      final result = TimelineLayoutCalculator.build(
        columns: columns,
        cards: cards,
        dependencies: const [],
        today: today,
      );

      expect(result.items.map((e) => e.card.id), ['full', 'dueOnly', 'startOnly']);
      expect(result.items[0].isSingleDateMilestone, isFalse);
      expect(result.items[0].durationDays, 5);
      expect(result.items[1].isSingleDateMilestone, isTrue);
      expect(result.items[1].durationDays, 1);
      expect(result.items[2].isSingleDateMilestone, isTrue);
      expect(result.unscheduledCards.map((e) => e.id), ['noDate']);
      expect(result.rangeStart, DateTime(2026, 11, 29));
      expect(result.rangeEnd, DateTime(2026, 12, 11));
    });

    test('Ưu tiên trạng thái: hoàn thành > xung đột > quá hạn > đang làm', () {
      final columns = [_col('c1', 'Giai đoạn 1', 1000)];
      final cards = [
        _card(
          'pred',
          'c1',
          1000,
          start: DateTime(2026, 12, 1),
          due: DateTime(2026, 12, 8),
        ),
        _card(
          'doneDespiteConflict',
          'c1',
          2000,
          start: DateTime(2026, 12, 2),
          due: DateTime(2026, 12, 4),
          completed: true,
        ),
        _card(
          'conflictAndOverdue',
          'c1',
          3000,
          start: DateTime(2026, 12, 2),
          due: DateTime(2026, 12, 4),
        ),
        _card(
          'overdueOnly',
          'c1',
          4000,
          start: DateTime(2026, 12, 1),
          due: DateTime(2026, 12, 3),
        ),
        _card(
          'inProgress',
          'c1',
          5000,
          start: DateTime(2026, 12, 5),
          due: DateTime(2026, 12, 9),
        ),
      ];
      final deps = [
        const CardDependency(
          id: 'd1',
          boardId: 'b1',
          predecessorCardId: 'pred',
          successorCardId: 'doneDespiteConflict',
        ),
        const CardDependency(
          id: 'd2',
          boardId: 'b1',
          predecessorCardId: 'pred',
          successorCardId: 'conflictAndOverdue',
        ),
      ];

      final result = TimelineLayoutCalculator.build(
        columns: columns,
        cards: cards,
        dependencies: deps,
        today: today,
      );

      final byId = {for (final item in result.items) item.card.id: item.status};
      expect(byId['doneDespiteConflict'], TimelineBarStatus.completed);
      expect(byId['conflictAndOverdue'], TimelineBarStatus.conflict);
      expect(byId['overdueOnly'], TimelineBarStatus.overdue);
      expect(byId['inProgress'], TimelineBarStatus.inProgress);
      expect(result.conflictCardIds, containsAll(['doneDespiteConflict', 'conflictAndOverdue']));
    });

    test('Kẹp an toàn khi dữ liệu cũ có startDate lớn hơn dueDate', () {
      final columns = [_col('c1', 'Cột 1', 1000)];
      final cards = [
        _card(
          'inverted',
          'c1',
          1000,
          start: DateTime(2026, 12, 10),
          due: DateTime(2026, 12, 6),
        ),
      ];

      final result = TimelineLayoutCalculator.build(
        columns: columns,
        cards: cards,
        dependencies: const [],
        today: today,
      );

      expect(result.items.first.startDate, DateTime(2026, 12, 6));
      expect(result.items.first.endDate, DateTime(2026, 12, 6));
      expect(result.items.first.durationDays, 1);
    });
  });
}

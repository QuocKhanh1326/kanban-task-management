import 'package:flutter_test/flutter_test.dart';
import 'package:taks_management_kanban/features/board/domain/entities/card_dependency.dart';
import 'package:taks_management_kanban/features/board/domain/entities/kanban_card.dart';
import 'package:taks_management_kanban/features/board/domain/timeline/dependency_cycle_detector.dart';

CardDependency _dep(String id, String pred, String succ) {
  return CardDependency(
    id: id,
    boardId: 'b1',
    predecessorCardId: pred,
    successorCardId: succ,
  );
}

KanbanCard _card(
  String id, {
  DateTime? start,
  DateTime? due,
  bool completed = false,
}) {
  return KanbanCard(
    id: id,
    columnId: 'col1',
    boardId: 'b1',
    title: 'Thẻ $id',
    position: 1024,
    startDate: start,
    dueDate: due,
    isCompleted: completed,
  );
}

void main() {
  group('DependencyCycleDetector.wouldCreateCycle', () {
    test('Chặn tự phụ thuộc vào chính mình', () {
      expect(
        DependencyCycleDetector.wouldCreateCycle(
          existing: const [],
          predecessorCardId: 'A',
          successorCardId: 'A',
        ),
        isTrue,
      );
    });

    test('Phát hiện vòng lặp trực tiếp 2 nút A -> B -> A', () {
      final existing = [_dep('d1', 'A', 'B')];
      expect(
        DependencyCycleDetector.wouldCreateCycle(
          existing: existing,
          predecessorCardId: 'B',
          successorCardId: 'A',
        ),
        isTrue,
      );
    });

    test('Phát hiện vòng lặp gián tiếp 3 nút A -> B -> C -> A', () {
      final existing = [_dep('d1', 'A', 'B'), _dep('d2', 'B', 'C')];
      expect(
        DependencyCycleDetector.wouldCreateCycle(
          existing: existing,
          predecessorCardId: 'C',
          successorCardId: 'A',
        ),
        isTrue,
      );
    });

    test('Cho phép đồ thị hình thoi hợp lệ không có chu trình', () {
      final existing = [
        _dep('d1', 'A', 'B'),
        _dep('d2', 'A', 'C'),
        _dep('d3', 'B', 'D'),
      ];
      expect(
        DependencyCycleDetector.wouldCreateCycle(
          existing: existing,
          predecessorCardId: 'C',
          successorCardId: 'D',
        ),
        isFalse,
      );
    });
  });

  group('DependencyCycleDetector.blockedPredecessorIds', () {
    test('Khóa chính thẻ, thẻ đã phụ thuộc và toàn bộ nhánh hậu duệ gây vòng', () {
      final existing = [
        _dep('d1', 'A', 'B'),
        _dep('d2', 'B', 'C'),
        _dep('d3', 'C', 'D'),
      ];
      final blocked = DependencyCycleDetector.blockedPredecessorIds(
        targetCardId: 'B',
        existing: existing,
      );
      expect(blocked, containsAll(<String>['B', 'A', 'C', 'D']));
    });
  });

  group('DependencyCycleDetector.findScheduleConflicts', () {
    test('Không có xung đột khi thẻ sau bắt đầu cùng ngày hoặc sau hạn thẻ trước', () {
      final cards = [
        _card('A', start: DateTime(2026, 12, 1), due: DateTime(2026, 12, 5)),
        _card('B', start: DateTime(2026, 12, 5), due: DateTime(2026, 12, 8)),
        _card('C', start: DateTime(2026, 12, 9), due: DateTime(2026, 12, 11)),
      ];
      final deps = [_dep('d1', 'A', 'B'), _dep('d2', 'B', 'C')];

      final conflicts = DependencyCycleDetector.findScheduleConflicts(
        cards: cards,
        dependencies: deps,
      );
      expect(conflicts, isEmpty);
    });

    test('Phát hiện xung đột chính xác số ngày chồng lấn khi thẻ sau bắt đầu sớm hơn hạn thẻ trước', () {
      final cards = [
        _card('A', start: DateTime(2026, 12, 1), due: DateTime(2026, 12, 6, 18, 0)),
        _card('B', start: DateTime(2026, 12, 4, 9, 0), due: DateTime(2026, 12, 9)),
      ];
      final deps = [_dep('d1', 'A', 'B')];

      final conflicts = DependencyCycleDetector.findScheduleConflicts(
        cards: cards,
        dependencies: deps,
      );
      expect(conflicts, hasLength(1));
      expect(conflicts.first.predecessor.id, 'A');
      expect(conflicts.first.successor.id, 'B');
      expect(conflicts.first.overlapDays, 2);
    });

    test('Bỏ qua cạnh nếu một trong hai thẻ thiếu mốc ngày tương ứng', () {
      final cards = [
        _card('A', start: DateTime(2026, 12, 1), due: null),
        _card('B', start: DateTime(2026, 12, 2), due: DateTime(2026, 12, 5)),
      ];
      final deps = [_dep('d1', 'A', 'B')];

      expect(
        DependencyCycleDetector.findScheduleConflicts(
          cards: cards,
          dependencies: deps,
        ),
        isEmpty,
      );
    });
  });
}

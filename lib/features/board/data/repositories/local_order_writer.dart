import '../../../../core/database/app_database.dart';
import '../sync/mutation_queue_local_data_source.dart';
import '../sync/mutation_types.dart';
import '../../../../core/errors/failures.dart';
import '../../domain/ordering/fractional_indexing.dart';
import '../datasources/card_local_data_source.dart';
import '../models/card_model.dart';
import '../models/column_model.dart';

/// Đọc thứ tự mới nhất và cam kết cả vị trí lẫn hàng đợi trong một giao dịch.
class LocalOrderWriter {
  final CardLocalDataSource local;
  final MutationQueueLocalDataSource queue;
  const LocalOrderWriter({required this.local, required this.queue});

  Future<CardModel> appendCard(CardModel card) => AppDatabase.inAccount(
    () => queue.transaction(() async {
      final column = await local.getColumnById(card.columnId);
      if (column.boardId != card.boardId || column.isArchived) {
        throw const ServerFailure('Cột đích không còn khả dụng trong bảng.');
      }
      final cards = await local.getCardsForOrdering(
        card.boardId,
        card.columnId,
      );
      final plan = FractionalIndexing.planInsertion(
        cards.map((c) => PositionAssignment(c.id, c.position)).toList(),
        movedId: card.id,
        index: cards.length,
      );
      await _writeCardPositions(plan, {
        for (final row in cards) row.id: row,
      }, card.columnId);
      final created = card.copyWith(position: plan.last.position);
      await queue.mutate(
        entityId: created.id,
        type: MutationType.createCard,
        payload: created.toLocalMap(),
        write: () => local.saveCard(created),
      );
      return created;
    }),
  );

  Future<ColumnModel> appendColumn(ColumnModel column) => AppDatabase.inAccount(
    () => queue.transaction(() async {
      final columns = await local.getColumns(column.boardId);
      final plan = FractionalIndexing.planInsertion(
        columns.map((c) => PositionAssignment(c.id, c.position)).toList(),
        movedId: column.id,
        index: columns.length,
      );
      await _writeColumnPositions(plan, {
        for (final row in columns) row.id: row.position,
      });
      final created = column.copyWith(position: plan.last.position);
      await queue.mutate(
        entityId: created.id,
        type: MutationType.createColumn,
        payload: created.toLocalMap(),
        write: () => local.saveColumn(created),
      );
      return created;
    }),
  );

  Future<List<PositionAssignment>> moveCard({
    required String boardId,
    required String cardId,
    required String targetColumnId,
    required int index,
  }) => AppDatabase.inAccount(
    () => queue.transaction(() async {
      final card = await local.getCardById(cardId);
      final column = await local.getColumnById(targetColumnId);
      if (card == null ||
          card.boardId != boardId ||
          column.boardId != boardId ||
          column.isArchived) {
        throw const ServerFailure(
          'Thẻ hoặc cột đích không còn khả dụng trong bảng.',
        );
      }
      final cards = await local.getCardsForOrdering(boardId, targetColumnId);
      final plan = FractionalIndexing.planInsertion(
        cards.map((c) => PositionAssignment(c.id, c.position)).toList(),
        movedId: cardId,
        index: index,
      );
      final existing = {for (final row in cards) row.id: row, card.id: card};
      await _writeCardPositions(plan, existing, targetColumnId);
      return plan;
    }),
  );

  Future<void> _writeCardPositions(
    List<PositionAssignment> plan,
    Map<String, CardModel> existing,
    String targetColumnId,
  ) async {
    for (final assignment in plan) {
      final before = existing[assignment.id];
      if (before == null) continue;
      if (before.position == assignment.position &&
          before.columnId == targetColumnId) {
        continue;
      }
      await queue.mutate(
        entityId: assignment.id,
        type: MutationType.moveCard,
        payload: {'column_id': targetColumnId, 'position': assignment.position},
        write: () => local.updateCardPosition(
          assignment.id,
          targetColumnId,
          assignment.position,
        ),
      );
    }
  }

  Future<List<PositionAssignment>> moveColumn({
    required String boardId,
    required String columnId,
    required int index,
  }) => AppDatabase.inAccount(
    () => queue.transaction(() async {
      final columns = await local.getColumns(boardId);
      if (!columns.any((c) => c.id == columnId)) {
        throw const ServerFailure('Cột không còn khả dụng trong bảng.');
      }
      final plan = FractionalIndexing.planInsertion(
        columns.map((c) => PositionAssignment(c.id, c.position)).toList(),
        movedId: columnId,
        index: index,
      );
      final existing = {
        for (final column in columns) column.id: column.position,
      };
      await _writeColumnPositions(plan, existing);
      return plan;
    }),
  );

  Future<void> _writeColumnPositions(
    List<PositionAssignment> plan,
    Map<String, double> existing,
  ) async {
    for (final assignment in plan) {
      if (!existing.containsKey(assignment.id)) continue;
      if (existing[assignment.id] == assignment.position) continue;
      await queue.mutate(
        entityId: assignment.id,
        type: MutationType.moveColumn,
        payload: {'position': assignment.position},
        write: () =>
            local.updateColumnPosition(assignment.id, assignment.position),
      );
    }
  }
}

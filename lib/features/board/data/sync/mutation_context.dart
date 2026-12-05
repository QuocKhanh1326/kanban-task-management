import 'package:sqflite/sqflite.dart';

import '../../../../core/database/app_database.dart';
import 'mutation_types.dart';
import 'pending_mutation_model.dart';

Future<({Map<String, dynamic> payload, List<String> obsolete})>
captureMutationContext(
  DatabaseExecutor db,
  String entityId,
  MutationType type,
  Map<String, dynamic> payload,
) async {
  final effectivePayload = Map<String, dynamic>.from(payload);
  if (type == MutationType.deleteComment) {
    final comment = await db.query(
      AppDatabase.tableComments,
      columns: ['card_id'],
      where: 'id = ?',
      whereArgs: [entityId],
      limit: 1,
    );
    if (comment.isNotEmpty) {
      effectivePayload['card_id'] = comment.single['card_id'];
    }
  }
  if (type == MutationType.moveCard || type == MutationType.updateCard) {
    final current = await db.query(
      AppDatabase.tableCards,
      columns: ['column_id', 'board_id'],
      where: 'id = ?',
      whereArgs: [entityId],
      limit: 1,
    );
    if (current.isNotEmpty) {
      effectivePayload['source_column_id'] = current.single['column_id'];
      effectivePayload.putIfAbsent(
        'board_id',
        () => current.single['board_id'],
      );
    }
  }
  final removedCards = <String>{};
  if (type == MutationType.deleteColumn) {
    final parent = await db.query(
      AppDatabase.tableColumns,
      columns: ['board_id'],
      where: 'id = ?',
      whereArgs: [entityId],
      limit: 1,
    );
    if (parent.isNotEmpty) {
      effectivePayload['board_id'] = parent.single['board_id'];
    }
    final cards = await db.query(
      AppDatabase.tableCards,
      columns: ['id'],
      where: 'column_id = ?',
      whereArgs: [entityId],
    );
    removedCards.addAll(cards.map((row) => row['id'] as String));
  } else if (type == MutationType.deleteCard) {
    final parent = await db.query(
      AppDatabase.tableCards,
      columns: ['board_id'],
      where: 'id = ?',
      whereArgs: [entityId],
      limit: 1,
    );
    if (parent.isNotEmpty) {
      effectivePayload['board_id'] = parent.single['board_id'];
    }
    removedCards.add(entityId);
  }
  final removedEntities = {...removedCards};
  for (final cardId in removedCards) {
    for (final table in [
      AppDatabase.tableSubtasks,
      AppDatabase.tableComments,
      AppDatabase.tableAttachments,
      AppDatabase.tableCardAssignees,
      AppDatabase.tableCardLabels,
    ]) {
      final children = await db.query(
        table,
        columns: ['id'],
        where: 'card_id = ?',
        whereArgs: [cardId],
      );
      removedEntities.addAll(children.map((row) => row['id'] as String));
    }
  }
  final obsolete = <String>[];
  if (removedCards.isNotEmpty) {
    final rows = await db.query(AppDatabase.tablePendingMutations);
    for (final row in rows) {
      if (row['entity_id'] == entityId) continue;
      final decoded = PendingMutationModel.decodePayload(
        row['payload'] as String,
      );
      final relatedCard = decoded['card_id'];
      final predCard = decoded['predecessor_card_id'];
      final succCard = decoded['successor_card_id'];
      if (removedEntities.contains(row['entity_id']) ||
          removedCards.contains(relatedCard) ||
          removedCards.contains(predCard) ||
          removedCards.contains(succCard)) {
        obsolete.add(row['id'] as String);
      }
    }
  }
  return (payload: effectivePayload, obsolete: obsolete);
}

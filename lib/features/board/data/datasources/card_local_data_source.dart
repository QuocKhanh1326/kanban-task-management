import '../../../../core/database/local_profile_writer.dart';

import 'package:sqflite/sqflite.dart';

import 'dart:math' as math;

import 'package:taks_management_kanban/core/database/app_database.dart';
import 'package:taks_management_kanban/features/board/data/models/card_model.dart';
import 'package:taks_management_kanban/features/board/data/models/column_model.dart';
import 'package:taks_management_kanban/features/board/data/models/label_model.dart';
import 'package:taks_management_kanban/features/board/data/models/subtask_model.dart';

abstract class CardLocalDataSource {
  Future<List<CardModel>> getCardsForOrdering(String boardId, String columnId);

  factory CardLocalDataSource({Database? database, AppDatabase? appDatabase}) =
      CardLocalDataSourceImpl;

  Future<List<ColumnModel>> getColumns(
    String boardId, {
    bool includeArchived = false,
  });

  Future<ColumnModel> getColumnById(String id);

  Future<void> saveColumns(String boardId, List<ColumnModel> columns);

  Future<void> saveColumn(ColumnModel column);

  Future<void> updateColumnTitle(String id, String title);
  Future<void> setColumnArchived(String id, bool isArchived);
  Future<void> updateColumnPosition(String id, double position);

  Future<void> deleteColumn(String id);

  Future<List<CardModel>> getCards(String boardId);

  Future<List<CardModel>> getAssignedCards(String userId);

  Future<CardModel?> getCardById(String cardId);

  Future<void> saveCards(String boardId, List<CardModel> cards);

  Future<void> saveCard(CardModel card);

  Future<void> updateCardPosition(
    String cardId,
    String targetColumnId,
    double newPosition,
  );

  Future<void> deleteCard(String cardId);
}

class CardLocalDataSourceImpl implements CardLocalDataSource {
  @override
  Future<List<CardModel>> getCardsForOrdering(
    String boardId,
    String columnId,
  ) async {
    final rows = await (await _db).query(
      AppDatabase.tableCards,
      columns: ['id', 'board_id', 'column_id', 'title', 'position'],
      where:
          "board_id = ? AND column_id = ? AND NOT EXISTS "
          "(SELECT 1 FROM local_sync_metadata WHERE entity_key = 'revoked_board:' || ?)",
      whereArgs: [boardId, columnId, boardId],
      orderBy: 'position ASC, id ASC',
    );
    return rows.map(CardModel.fromLocalMap).toList();
  }

  final Database? database;
  final AppDatabase _appDatabase;

  CardLocalDataSourceImpl({this.database, AppDatabase? appDatabase})
    : _appDatabase = appDatabase ?? AppDatabase.instance;

  Future<DatabaseExecutor> get _db =>
      AppDatabase.executor(database, _appDatabase);

  @override
  Future<ColumnModel> getColumnById(String id) async {
    final rows = await (await _db).query(
      AppDatabase.tableColumns,
      where:
          "id = ? AND NOT EXISTS (SELECT 1 FROM local_sync_metadata m "
          "WHERE m.entity_key = 'revoked_board:' || local_columns.board_id)",
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) {
      throw StateError('Không tìm thấy cột trong dữ liệu cục bộ.');
    }
    return ColumnModel.fromLocalMap(rows.first);
  }

  @override
  Future<List<ColumnModel>> getColumns(
    String boardId, {
    bool includeArchived = false,
  }) async {
    final db = await _db;
    final results = await db.rawQuery(
      '''
      SELECT 
        c.*,
        (SELECT COUNT(*) FROM ${AppDatabase.tableCards} WHERE column_id = c.id) AS cards_count
      FROM ${AppDatabase.tableColumns} c
      WHERE c.board_id = ? ${includeArchived ? '' : 'AND c.is_archived = 0'}
        AND NOT EXISTS (SELECT 1 FROM local_sync_metadata m
          WHERE m.entity_key = 'revoked_board:' || c.board_id)
      ORDER BY c.position ASC, c.id ASC;
    ''',
      [boardId],
    );

    return results.map(ColumnModel.fromLocalMap).toList();
  }

  @override
  Future<void> saveColumns(String boardId, List<ColumnModel> columns) async {
    final db = await _db;
    await AppDatabase.transaction(db, (txn) async {
      for (final column in columns) {
        final map = column.toLocalMap();
        if ((map['board_id'] as String?)?.isEmpty ?? true) {
          map['board_id'] = boardId;
        }
        await _upsertRow(txn, AppDatabase.tableColumns, map, 'id = ?', [
          column.id,
        ]);
      }
    });
  }

  @override
  Future<void> saveColumn(ColumnModel column) async {
    final db = await _db;
    final map = column.toLocalMap();
    await _upsertRow(db, AppDatabase.tableColumns, map, 'id = ?', [column.id]);
  }

  @override
  Future<void> deleteColumn(String id) async {
    final db = await _db;
    await db.delete(AppDatabase.tableColumns, where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<void> updateColumnTitle(String id, String title) async {
    await (await _db).update(
      AppDatabase.tableColumns,
      {'title': title, 'updated_at': DateTime.now().toUtc().toIso8601String()},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  @override
  Future<void> setColumnArchived(String id, bool isArchived) async {
    await (await _db).update(
      AppDatabase.tableColumns,
      {
        'is_archived': isArchived ? 1 : 0,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  @override
  Future<void> updateColumnPosition(String id, double position) async {
    await (await _db).update(
      AppDatabase.tableColumns,
      {
        'position': position,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  @override
  Future<List<CardModel>> getCards(String boardId) async {
    final db = await _db;
    final cardRows = await db.query(
      AppDatabase.tableCards,
      where:
          "board_id = ? AND NOT EXISTS (SELECT 1 FROM local_sync_metadata m "
          "WHERE m.entity_key = 'revoked_board:' || local_cards.board_id)",
      whereArgs: [boardId],
      orderBy: 'position ASC, id ASC',
    );

    return _hydrateCards(db, cardRows);
  }

  @override
  Future<List<CardModel>> getAssignedCards(String userId) async {
    final db = await _db;
    final rows = await db.rawQuery(
      '''
      SELECT c.* FROM local_cards c
      JOIN local_boards b ON b.id = c.board_id
      JOIN local_columns col ON col.id = c.column_id
      WHERE b.is_archived = 0 AND col.is_archived = 0
        AND EXISTS (SELECT 1 FROM local_card_assignees a
          WHERE a.card_id = c.id AND a.user_id = ?)
        AND NOT EXISTS (SELECT 1 FROM local_sync_metadata m
          WHERE m.entity_key = 'revoked_board:' || c.board_id)
      ORDER BY c.board_id, c.position, c.id
    ''',
      [userId],
    );
    return _hydrateCards(db, rows);
  }

  @override
  Future<CardModel?> getCardById(String cardId) async {
    final db = await _db;
    final cardRows = await db.query(
      AppDatabase.tableCards,
      where:
          "id = ? AND NOT EXISTS (SELECT 1 FROM local_sync_metadata m "
          "WHERE m.entity_key = 'revoked_board:' || local_cards.board_id)",
      whereArgs: [cardId],
      limit: 1,
    );

    if (cardRows.isEmpty) return null;
    final hydrated = await _hydrateCards(db, cardRows);
    return hydrated.isNotEmpty ? hydrated.first : null;
  }

  @override
  Future<void> saveCards(String boardId, List<CardModel> cards) async {
    final db = await _db;
    await AppDatabase.transaction(db, (txn) async {
      final batch = txn.batch();
      for (final card in cards) {
        _addCardToBatch(batch, card, defaultBoardId: boardId);
      }
      await batch.commit(noResult: true);
    });
  }

  @override
  Future<void> saveCard(CardModel card) => saveCards(card.boardId, [card]);

  @override
  Future<void> updateCardPosition(
    String cardId,
    String targetColumnId,
    double newPosition,
  ) async {
    final db = await _db;
    final now = DateTime.now().toUtc().toIso8601String();
    await db.update(
      AppDatabase.tableCards,
      {'column_id': targetColumnId, 'position': newPosition, 'updated_at': now},
      where: 'id = ?',
      whereArgs: [cardId],
    );
  }

  @override
  Future<void> deleteCard(String cardId) async {
    final db = await _db;
    await db.delete(
      AppDatabase.tableCards,
      where: 'id = ?',
      whereArgs: [cardId],
    );
  }

  Future<List<CardModel>> _hydrateCards(
    DatabaseExecutor db,
    List<Map<String, dynamic>> cardRows,
  ) async {
    if (cardRows.isEmpty) return [];

    final cardIds = cardRows.map((r) => r['id'] as String).toList();
    final placeholders = List.filled(cardIds.length, '?').join(',');

    final subtaskRows = await db.rawQuery('''
      SELECT * FROM ${AppDatabase.tableSubtasks}
      WHERE card_id IN ($placeholders)
      ORDER BY position ASC, id ASC;
    ''', cardIds);

    final Map<String, List<SubtaskModel>> subtasksByCard = {};
    for (final row in subtaskRows) {
      final subtask = SubtaskModel.fromLocalMap(row);
      subtasksByCard.putIfAbsent(subtask.cardId, () => []).add(subtask);
    }

    final labelRows = await db.rawQuery('''
      SELECT cl.card_id, l.*
      FROM ${AppDatabase.tableLabels} l
      INNER JOIN ${AppDatabase.tableCardLabels} cl ON l.id = cl.label_id
      WHERE cl.card_id IN ($placeholders)
      ORDER BY l.created_at ASC, l.name ASC;
    ''', cardIds);

    final Map<String, List<LabelModel>> labelsByCard = {};
    for (final row in labelRows) {
      final cardId = row['card_id'] as String;
      final label = LabelModel.fromLocalMap(row);
      labelsByCard.putIfAbsent(cardId, () => []).add(label);
    }

    final assigneeRows = await db.rawQuery('''
      SELECT 
        ca.card_id,
        ca.user_id,
        p.full_name,
        p.email,
        p.avatar_url
      FROM ${AppDatabase.tableCardAssignees} ca
      LEFT JOIN ${AppDatabase.tableProfiles} p ON ca.user_id = p.id
      WHERE ca.card_id IN ($placeholders);
    ''', cardIds);

    final Map<String, List<Map<String, dynamic>>> assigneesByCard = {};
    for (final row in assigneeRows) {
      final cardId = row['card_id'] as String;
      final userId = row['user_id'] as String;
      final name =
          (row['full_name'] as String?) ??
          (row['email'] as String?) ??
          'Thành viên';
      final avatar = (row['avatar_url'] as String?) ?? '';
      assigneesByCard.putIfAbsent(cardId, () => []).add({
        'id': userId,
        'name': name,
        'avatar': avatar,
      });
    }

    final commentCountRows = await db.rawQuery('''
      SELECT card_id, COUNT(*) AS count
      FROM ${AppDatabase.tableComments}
      WHERE card_id IN ($placeholders)
      GROUP BY card_id;
    ''', cardIds);

    final Map<String, int> commentsCountByCard = {};
    for (final row in commentCountRows) {
      final cardId = row['card_id'] as String;
      final count = row['count'] as int;
      commentsCountByCard[cardId] = count;
    }

    final attachmentCountRows = await db.rawQuery('''
      SELECT card_id, COUNT(*) AS count
      FROM ${AppDatabase.tableAttachments}
      WHERE card_id IN ($placeholders)
      GROUP BY card_id;
    ''', cardIds);

    final Map<String, int> attachmentsCountByCard = {};
    for (final row in attachmentCountRows) {
      final cardId = row['card_id'] as String;
      final count = row['count'] as int;
      attachmentsCountByCard[cardId] = count;
    }

    final List<CardModel> cards = [];
    for (final cardRow in cardRows) {
      final baseCard = CardModel.fromLocalMap(cardRow);
      final cardSubtasks = subtasksByCard[baseCard.id] ?? const [];
      final cardLabels = labelsByCard[baseCard.id] ?? const [];
      final cardAssignees = assigneesByCard[baseCard.id] ?? const [];
      final commentsCount = math.max(
        baseCard.commentsCount,
        commentsCountByCard[baseCard.id] ?? 0,
      );
      final attachmentsCount = math.max(
        baseCard.attachmentsCount,
        attachmentsCountByCard[baseCard.id] ?? 0,
      );
      final completedSubtasksCount = cardSubtasks
          .where((s) => s.isCompleted)
          .length;

      cards.add(
        baseCard.copyWith(
          subtasks: cardSubtasks,
          subtasksCount: cardSubtasks.length,
          completedSubtasksCount: completedSubtasksCount,
          labels: cardLabels,
          assignees: cardAssignees,
          commentsCount: commentsCount,
          attachmentsCount: attachmentsCount,
        ),
      );
    }

    return cards;
  }

  void _addCardToBatch(Batch batch, CardModel card, {String? defaultBoardId}) {
    final cardMap = card.toLocalMap();
    if ((cardMap['board_id'] as String?)?.isEmpty ?? true) {
      if (defaultBoardId != null) {
        cardMap['board_id'] = defaultBoardId;
      }
    }

    _addUpsertToBatch(batch, AppDatabase.tableCards, cardMap);

    batch.delete(
      AppDatabase.tableSubtasks,
      where: 'card_id = ?',
      whereArgs: [card.id],
    );

    for (final subtask in card.subtasks) {
      final subtaskMap = subtask.toLocalMap();
      if ((subtaskMap['card_id'] as String?)?.isEmpty ?? true) {
        subtaskMap['card_id'] = card.id;
      }
      batch.insert(AppDatabase.tableSubtasks, subtaskMap);
    }

    batch.delete(
      AppDatabase.tableCardLabels,
      where: 'card_id = ?',
      whereArgs: [card.id],
    );

    for (final label in card.labels) {
      final labelMap = label.toLocalMap();
      if ((labelMap['board_id'] as String?)?.isEmpty ?? true) {
        labelMap['board_id'] = card.boardId.isNotEmpty
            ? card.boardId
            : (defaultBoardId ?? '');
      }

      _addUpsertToBatch(batch, AppDatabase.tableLabels, labelMap);

      batch.insert(AppDatabase.tableCardLabels, {
        'id': '${card.id}_${label.id}',
        'card_id': card.id,
        'label_id': label.id,
      });
    }

    batch.delete(
      AppDatabase.tableCardAssignees,
      where: 'card_id = ?',
      whereArgs: [card.id],
    );

    for (final assignee in card.assignees) {
      final userId = (assignee['id'] ?? assignee['user_id']) as String?;
      if (userId != null && userId.isNotEmpty) {
        final name = (assignee['name'] ?? assignee['full_name']) as String?;
        final avatar =
            (assignee['avatar'] ?? assignee['avatar_url']) as String?;
        final email = assignee['email'] as String?;

        addLocalProfileToBatch(batch, {
          'id': userId,
          'full_name': name,
          'avatar_url': avatar,
          'email': email ?? '',
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        });

        batch.insert(AppDatabase.tableCardAssignees, {
          'id': '${card.id}_$userId',
          'card_id': card.id,
          'user_id': userId,
          'assigned_at': DateTime.now().toUtc().toIso8601String(),
        });
      }
    }
  }

  void _addUpsertToBatch(
    Batch batch,
    String table,
    Map<String, dynamic> values,
  ) {
    batch.insert(table, values, conflictAlgorithm: ConflictAlgorithm.ignore);
    batch.update(table, values, where: 'id = ?', whereArgs: [values['id']]);
  }

  Future<void> _upsertRow(
    DatabaseExecutor executor,
    String table,
    Map<String, dynamic> values,
    String where,
    List<dynamic> whereArgs,
  ) async {
    final count = await executor.update(
      table,
      values,
      where: where,
      whereArgs: whereArgs,
    );
    if (count == 0) {
      await executor.insert(table, values);
    }
  }
}

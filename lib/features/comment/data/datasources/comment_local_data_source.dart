import '../../../../core/database/local_profile_writer.dart';

import 'package:sqflite/sqflite.dart';
import 'package:taks_management_kanban/core/database/app_database.dart';
import 'package:taks_management_kanban/features/comment/data/models/comment_model.dart';

abstract class CommentLocalDataSource {
  factory CommentLocalDataSource({
    Database? database,
    AppDatabase? appDatabase,
  }) = CommentLocalDataSourceImpl;

  Future<List<CommentModel>> getComments(String cardId);

  Future<void> saveComments(String cardId, List<CommentModel> comments);

  Future<void> saveComment(CommentModel comment, {bool locallyCreated = false});

  Future<void> deleteComment(String id);
}

class CommentLocalDataSourceImpl implements CommentLocalDataSource {
  final Database? database;
  final AppDatabase _appDatabase;

  CommentLocalDataSourceImpl({this.database, AppDatabase? appDatabase})
    : _appDatabase = appDatabase ?? AppDatabase.instance;

  Future<DatabaseExecutor> get _db =>
      AppDatabase.executor(database, _appDatabase);

  @override
  Future<List<CommentModel>> getComments(String cardId) async {
    final db = await _db;
    final results = await db.rawQuery(
      '''
      SELECT 
        c.id,
        c.card_id,
        c.user_id,
        c.content,
        c.created_at,
        c.updated_at,
        p.full_name AS user_name,
        p.avatar_url AS user_avatar,
        p.email AS user_email
      FROM ${AppDatabase.tableComments} c
      LEFT JOIN ${AppDatabase.tableProfiles} p ON c.user_id = p.id
      WHERE c.card_id = ?
        AND NOT EXISTS (SELECT 1 FROM local_cards k
          JOIN local_sync_metadata m ON m.entity_key = 'revoked_board:' || k.board_id
          WHERE k.id = c.card_id)
      ORDER BY c.created_at ASC;
    ''',
      [cardId],
    );

    return results.map(CommentModel.fromLocalMap).toList();
  }

  @override
  Future<void> saveComment(
    CommentModel comment, {
    bool locallyCreated = false,
  }) async {
    final db = await _db;
    await AppDatabase.transaction(db, (txn) async {
      if (locallyCreated) {
        final exists = await txn.query(
          AppDatabase.tableComments,
          columns: ['id'],
          where: 'id = ?',
          whereArgs: [comment.id],
          limit: 1,
        );
        if (exists.isEmpty) {
          await txn.rawUpdate(
            'UPDATE ${AppDatabase.tableCards} '
            'SET comments_count = MAX(comments_count, '
            '(SELECT COUNT(*) FROM ${AppDatabase.tableComments} WHERE card_id = ?)) + 1 '
            'WHERE id = ?',
            [comment.cardId, comment.cardId],
          );
        }
      }
      await _saveCommentInTxn(txn, comment);
    });
  }

  @override
  Future<void> saveComments(String cardId, List<CommentModel> comments) async {
    final db = await _db;
    await AppDatabase.transaction(db, (txn) async {
      for (final comment in comments) {
        await _saveCommentInTxn(txn, comment, defaultCardId: cardId);
      }
    });
  }

  @override
  Future<void> deleteComment(String id) async {
    final db = await _db;
    await AppDatabase.transaction(db, (txn) async {
      await txn.rawUpdate(
        'UPDATE ${AppDatabase.tableCards} '
        'SET comments_count = MAX(comments_count - 1, 0) '
        'WHERE id = (SELECT card_id FROM ${AppDatabase.tableComments} WHERE id = ?)',
        [id],
      );
      await txn.delete(
        AppDatabase.tableComments,
        where: 'id = ?',
        whereArgs: [id],
      );
    });
  }

  Future<void> _saveCommentInTxn(
    DatabaseExecutor txn,
    CommentModel comment, {
    String? defaultCardId,
  }) async {
    if (comment.userId.isNotEmpty &&
        (comment.userName != null ||
            comment.userAvatar != null ||
            comment.userEmail != null)) {
      await saveLocalProfile(txn, {
        'id': comment.userId,
        'full_name': comment.userName,
        'avatar_url': comment.userAvatar,
        'email': comment.userEmail ?? '',
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
    }

    final commentMap = comment.toLocalMap();
    if ((commentMap['card_id'] as String?)?.isEmpty ?? true) {
      if (defaultCardId != null) {
        commentMap['card_id'] = defaultCardId;
      }
    }

    await _upsertRow(txn, AppDatabase.tableComments, commentMap, 'id = ?', [
      comment.id,
    ]);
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

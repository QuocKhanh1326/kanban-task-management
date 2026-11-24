import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/database/delta_sync.dart';
import '../models/attachment_model.dart';

/// Lưu danh mục tệp theo cùng vùng dữ liệu tài khoản với thẻ.
class AttachmentLocalDataSource {
  final Database? database;
  final Directory? cacheDirectory;
  AttachmentLocalDataSource({this.database, this.cacheDirectory});
  Future<DatabaseExecutor> get _db =>
      AppDatabase.executor(database, AppDatabase.instance);

  Future<File> fileFor(AttachmentModel item) async {
    AppDatabase.checkSession();
    final root =
        cacheDirectory?.path ??
        p.join(await databaseFactory.getDatabasesPath(), 'kanban_attachments');
    AppDatabase.checkSession();
    String key(String value) => base64Url.encode(utf8.encode(value));
    return File(
      p.join(
        root,
        key(AppDatabase.instance.accountId ?? '_signed_out'),
        key(item.cardId),
        '${key(item.id)}_${item.fileSize}',
      ),
    );
  }

  Future<bool> isFileCached(AttachmentModel item, File file) async {
    try {
      final origin = File('${file.path}.source');
      return await file.exists() &&
          await file.length() == item.fileSize &&
          await origin.exists() &&
          await origin.readAsString() == item.fileUrl;
    } on FileSystemException {
      return false;
    }
  }

  Future<void> markFileCached(AttachmentModel item, File file) async {
    AppDatabase.checkSession();
    await File('${file.path}.source').writeAsString(item.fileUrl, flush: true);
    AppDatabase.checkSession();
  }

  Future<List<AttachmentModel>> getAttachments(String cardId) async {
    final rows = await (await _db).rawQuery(
      '''
      SELECT a.* FROM local_attachments a JOIN local_cards c ON c.id = a.card_id
      WHERE a.card_id = ? AND NOT EXISTS (SELECT 1 FROM local_sync_metadata m
        WHERE m.entity_key = 'revoked_board:' || c.board_id)
      ORDER BY a.created_at DESC, a.id ASC
    ''',
      [cardId],
    );
    return rows.map(AttachmentModel.fromLocalMap).toList();
  }

  Future<bool> hasSnapshot(String cardId) async => (await (await _db).query(
    AppDatabase.tableSyncMetadata,
    columns: ['entity_key'],
    where: 'entity_key = ?',
    whereArgs: ['attachments:$cardId'],
    limit: 1,
  )).isNotEmpty;

  Future<void> saveSnapshot(
    String cardId,
    List<AttachmentModel> items, {
    required bool Function() isCurrent,
  }) async {
    await AppDatabase.transaction(await _db, (txn) async {
      if (!isCurrent()) return;
      final parent = await txn.rawQuery(
        '''SELECT id FROM local_cards c WHERE id = ?
        AND NOT EXISTS (SELECT 1 FROM local_sync_metadata m
        WHERE m.entity_key = 'revoked_board:' || c.board_id)''',
        [cardId],
      );
      if (parent.isEmpty) return;
      if (items.any((item) => item.cardId != cardId)) {
        throw const FormatException('Tệp không thuộc thẻ đang tải.');
      }
      await txn.delete(
        AppDatabase.tableAttachments,
        where: 'card_id = ?',
        whereArgs: [cardId],
      );
      for (final item in items) {
        await txn.insert(AppDatabase.tableAttachments, item.toLocalMap());
      }
      await txn.insert(AppDatabase.tableSyncMetadata, {
        'entity_key': 'attachments:$cardId',
        'last_synced_at': DateTime.now().toUtc().toIso8601String(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await _updateCount(txn, cardId);
    });
  }

  Future<void> saveAttachment(AttachmentModel item) async {
    await AppDatabase.transaction(await _db, (txn) async {
      invalidateRemoteReads();
      await txn.insert(
        AppDatabase.tableAttachments,
        item.toLocalMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await _updateCount(txn, item.cardId);
    });
  }

  Future<void> deleteAttachment(
    String id, {
    required String cardId,
    String? clearedCover,
  }) async {
    AttachmentModel? removed;
    await AppDatabase.transaction(await _db, (txn) async {
      final rows = await txn.query(
        AppDatabase.tableAttachments,
        where: 'id = ?',
        whereArgs: [id],
      );
      if (rows.isNotEmpty) removed = AttachmentModel.fromLocalMap(rows.single);
      invalidateRemoteReads();
      await txn.delete(
        AppDatabase.tableAttachments,
        where: 'id = ?',
        whereArgs: [id],
      );
      if (rows.isNotEmpty) {
        await _updateCount(txn, rows.single['card_id'] as String);
      }
      if (clearedCover != null) {
        await txn.update(
          AppDatabase.tableCards,
          {'cover_url': null},
          where: 'id = ? AND cover_url = ?',
          whereArgs: [cardId, clearedCover],
        );
      }
    });
    if (removed != null) {
      final file = await fileFor(removed!);
      for (final cached in [file, File('${file.path}.source')]) {
        if (await cached.exists()) await cached.delete();
      }
    }
  }

  Future<void> _updateCount(DatabaseExecutor db, String cardId) => db.rawUpdate(
    '''
    UPDATE local_cards SET attachments_count =
      (SELECT COUNT(*) FROM local_attachments WHERE card_id = ?)
    WHERE id = ? AND EXISTS (SELECT 1 FROM local_sync_metadata WHERE entity_key = ?)
  ''',
    [cardId, cardId, 'attachments:$cardId'],
  );
}

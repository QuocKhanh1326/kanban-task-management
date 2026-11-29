import '../../../../core/database/local_profile_writer.dart';
import '../../domain/entities/board.dart';

import 'dart:convert';

import 'package:sqflite/sqflite.dart';
import 'package:taks_management_kanban/core/database/app_database.dart';
import 'package:taks_management_kanban/features/board/data/models/board_member_model.dart';
import 'package:taks_management_kanban/features/board/data/models/board_model.dart';
import 'package:taks_management_kanban/features/board/data/models/label_model.dart';

/// Giao diện nguồn dữ liệu cục bộ quản lý Bảng Kanban, Thành viên và Nhãn phân loại trên SQLite
abstract class BoardLocalDataSource {
  /// Khởi tạo factory trỏ tới lớp cài đặt mặc định
  factory BoardLocalDataSource({Database? database, AppDatabase? appDatabase}) =
      BoardLocalDataSourceImpl;

  /// Lấy danh sách bảng từ SQLite cục bộ, sắp xếp theo thời gian tạo giảm dần
  Future<List<BoardModel>> getBoards({bool? isArchived});

  /// Lấy thông tin chi tiết một bảng theo mã định danh
  Future<BoardModel?> getBoardById(String id);

  /// Lưu danh sách bảng vào SQLite (bọc transaction, upsert an toàn)
  Future<void> saveBoards(List<BoardModel> boards);

  Future<void> reconcileBoards(List<BoardModel> boards);

  /// Lưu hoặc cập nhật một bảng vào SQLite
  Future<void> saveBoard(BoardModel board);

  Future<void> setStarred(String boardId, bool starred);

  Future<void> setArchived(String boardId, bool archived);

  Future<void> updateBoardInfo(Board board);

  /// Xóa bảng theo id (kích hoạt ON DELETE CASCADE tự động dọn sạch các thực thể con)
  Future<void> deleteBoard(String id);

  /// Lấy danh sách thành viên của một bảng kèm thông tin hồ sơ người dùng
  Future<List<BoardMemberModel>> getMembers(String boardId);

  /// Lưu danh sách thành viên của một bảng (bảo đảm an toàn ràng buộc khóa ngoại với local_profiles)
  Future<void> saveMembers(String boardId, List<BoardMemberModel> members);

  /// Lấy danh sách nhãn phân loại của một bảng
  Future<List<LabelModel>> getLabels(String boardId);

  /// Lưu danh sách nhãn phân loại của một bảng (bọc transaction, upsert an toàn)
  Future<void> saveLabels(String boardId, List<LabelModel> labels);

  /// Đối soát danh mục đầy đủ; xóa nhãn đã vắng mặt trên máy chủ.
  Future<void> reconcileLabels(String boardId, List<LabelModel> labels);

  /// Xóa một nhãn phân loại theo mã định danh
  Future<void> deleteLabel(String id);
}

/// Triển khai BoardLocalDataSource trực tiếp trên cơ sở dữ liệu SQLite cục bộ
class BoardLocalDataSourceImpl implements BoardLocalDataSource {
  final Database? database;
  final AppDatabase _appDatabase;

  BoardLocalDataSourceImpl({this.database, AppDatabase? appDatabase})
    : _appDatabase = appDatabase ?? AppDatabase.instance;

  Future<DatabaseExecutor> get _db =>
      AppDatabase.executor(database, _appDatabase);

  // Ưu tiên đếm từ thẻ local khi đã có snapshot (bao gồm ý định ngoại tuyến);
  // khi mới cài lại ứng dụng, dùng ngay bộ đếm tóm tắt từ máy chủ để hiển thị tức thì.
  static const _boardSelection = """
    SELECT b.*,
      CASE
        WHEN EXISTS (
          SELECT 1 FROM local_sync_metadata m
          WHERE m.entity_key IN ('board_cards_' || b.id, 'board_card_snapshot:' || b.id)
        ) OR COALESCE(c.total_tasks, 0) > 0 THEN COALESCE(c.total_tasks, 0)
        ELSE COALESCE(b.server_total_tasks, 0)
      END AS total_tasks,
      CASE
        WHEN EXISTS (
          SELECT 1 FROM local_sync_metadata m
          WHERE m.entity_key IN ('board_cards_' || b.id, 'board_card_snapshot:' || b.id)
        ) OR COALESCE(c.total_tasks, 0) > 0 THEN COALESCE(c.done_tasks, 0)
        ELSE COALESCE(b.server_done_tasks, 0)
      END AS done_tasks,
      (
        EXISTS (
          SELECT 1 FROM local_sync_metadata m
          WHERE m.entity_key IN ('board_cards_' || b.id, 'board_card_snapshot:' || b.id)
        ) OR b.server_total_tasks IS NOT NULL
      ) AS task_counts_known
    FROM local_boards b LEFT JOIN (
      SELECT cards.board_id, COUNT(*) AS total_tasks, SUM(cards.is_completed) AS done_tasks
      FROM local_cards cards JOIN local_columns columns ON columns.id = cards.column_id
      WHERE columns.is_archived = 0 GROUP BY cards.board_id
    ) c ON c.board_id = b.id
  """;

  @override
  Future<List<BoardModel>> getBoards({bool? isArchived}) async {
    final visible =
        "WHERE NOT EXISTS (SELECT 1 FROM local_sync_metadata m "
        "WHERE m.entity_key = 'revoked_board:' || b.id)"
        "${isArchived != null ? ' AND b.is_archived = ?' : ''}";
    final arguments = isArchived != null ? [isArchived ? 1 : 0] : null;
    return AppDatabase.transaction(await _db, (txn) async {
      final results = await txn.rawQuery(
        '$_boardSelection $visible ORDER BY b.created_at DESC',
        arguments,
      );
      final memberRows = await txn.rawQuery('''
        SELECT bm.id, bm.board_id, bm.user_id, p.email, p.full_name, p.avatar_url
        FROM local_board_members bm
        JOIN local_boards b ON b.id = bm.board_id
        LEFT JOIN local_profiles p ON p.id = bm.user_id
        $visible
        ORDER BY bm.board_id, bm.joined_at, bm.id
        ''', arguments);
      final membersByBoard = <String, Map<String, BoardMemberPreview>>{};
      for (final row in memberRows) {
        final member = BoardMemberModel.fromLocalMap(row);
        (membersByBoard[member.boardId] ??= {}).putIfAbsent(
          member.userId,
          () => (name: member.name, avatarUrl: member.avatarUrl),
        );
      }
      return results.map((row) {
        final board = BoardModel.fromLocalMap(row);
        final members = membersByBoard[board.id] ?? const {};
        final serverMembersCount = row['server_members_count'] as int?;
        return board.copyWith(
          membersCount: members.isNotEmpty
              ? members.length
              : (serverMembersCount ?? 0),
          memberPreviews: members.isNotEmpty
              ? List<BoardMemberPreview>.unmodifiable(members.values.take(3))
              : board.memberPreviews,
        );
      }).toList();
    });
  }

  @override
  Future<BoardModel?> getBoardById(String id) async {
    final db = await _db;
    final results = await db.rawQuery(
      "$_boardSelection WHERE b.id = ? AND NOT EXISTS (SELECT 1 FROM local_sync_metadata m "
      "WHERE m.entity_key = 'revoked_board:' || b.id) LIMIT 1",
      [id],
    );
    if (results.isEmpty) return null;
    return BoardModel.fromLocalMap(results.first);
  }

  @override
  Future<void> saveBoards(List<BoardModel> boards) async {
    final db = await _db;
    await AppDatabase.transaction(db, (txn) async {
      for (final board in boards) {
        final map = board.toLocalMap();
        await _upsertRow(txn, AppDatabase.tableBoards, map, 'id = ?', [
          board.id,
        ]);
      }
    });
  }

  @override
  Future<void> reconcileBoards(List<BoardModel> boards) async {
    final db = await _db;
    await AppDatabase.transaction(db, (txn) async {
      final allowed = boards.map((b) => b.id).toSet();
      final pendingBoards = await txn.query(
        AppDatabase.tablePendingMutations,
        columns: ['entity_id'],
        where: 'mutation_type = ?',
        whereArgs: ['createBoard'],
      );
      allowed.addAll(pendingBoards.map((row) => row['entity_id'] as String));
      final cached = await txn.query(AppDatabase.tableBoards, columns: ['id']);
      final cachedIds = cached.map((row) => row['id'] as String).toSet();
      final batch = txn.batch();
      final syncedAt = DateTime.now().toUtc().toIso8601String();
      for (final id in cachedIds.difference(allowed)) {
        batch.insert(AppDatabase.tableSyncMetadata, {
          'entity_key': 'revoked_board:$id',
          'last_synced_at': syncedAt,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final board in boards) {
        batch.delete(
          AppDatabase.tableSyncMetadata,
          where: 'entity_key = ?',
          whereArgs: ['revoked_board:${board.id}'],
        );
        final values = board.toLocalMap();
        // Cập nhật tại chỗ để giữ dấu sao cục bộ và dữ liệu con của bảng.
        if (cachedIds.add(board.id)) {
          batch.insert(AppDatabase.tableBoards, values);
        } else {
          batch.update(
            AppDatabase.tableBoards,
            values,
            where: 'id = ?',
            whereArgs: [board.id],
          );
        }
      }
      await batch.commit(noResult: true);
    });
  }

  @override
  Future<void> saveBoard(BoardModel board) async {
    final db = await _db;
    final map = board.toLocalMap();
    await _upsertRow(db, AppDatabase.tableBoards, map, 'id = ?', [board.id]);
  }

  @override
  Future<void> setStarred(String boardId, bool starred) async {
    final count = await (await _db).update(
      AppDatabase.tableBoards,
      {'is_starred': starred ? 1 : 0},
      where: 'id = ?',
      whereArgs: [boardId],
    );
    if (count != 1) throw StateError('Không tìm thấy bảng để lưu dấu sao.');
  }

  @override
  Future<void> setArchived(String boardId, bool archived) async {
    await (await _db).update(
      AppDatabase.tableBoards,
      {'is_archived': archived ? 1 : 0},
      where: 'id = ?',
      whereArgs: [boardId],
    );
  }

  @override
  Future<void> updateBoardInfo(Board board) async {
    await (await _db).update(
      AppDatabase.tableBoards,
      {
        'title': board.title,
        'description': board.description,
        'background_color': board.backgroundColor,
        'is_private': board.isPrivate ? 1 : 0,
      },
      where: 'id = ?',
      whereArgs: [board.id],
    );
  }

  @override
  Future<void> deleteBoard(String id) async {
    final db = await _db;
    await AppDatabase.transaction(db, (txn) async {
      final entities = <String>{id};
      for (final table in [AppDatabase.tableColumns, AppDatabase.tableCards]) {
        final rows = await txn.query(
          table,
          columns: ['id'],
          where: 'board_id = ?',
          whereArgs: [id],
        );
        entities.addAll(rows.map((row) => row['id'] as String));
      }
      final pending = await txn.query(AppDatabase.tablePendingMutations);
      for (final row in pending) {
        Map<String, dynamic> payload = {};
        try {
          final decoded = jsonDecode(row['payload'] as String);
          if (decoded is Map<String, dynamic>) payload = decoded;
        } on FormatException {
          // Vẫn dọn được lệnh có định danh thuộc bảng dù nội dung bị hỏng.
        }
        if (entities.contains(row['entity_id']) ||
            payload['board_id'] == id ||
            entities.contains(payload['card_id']) ||
            entities.contains(payload['column_id'])) {
          await txn.delete(
            AppDatabase.tablePendingMutations,
            where: 'id = ?',
            whereArgs: [row['id']],
          );
        }
      }
      await txn.delete(
        AppDatabase.tableBoards,
        where: 'id = ?',
        whereArgs: [id],
      );
    });
  }

  @override
  Future<List<BoardMemberModel>> getMembers(String boardId) async {
    final db = await _db;
    // Thực hiện LEFT JOIN với local_profiles để lấy đầy đủ email, full_name, avatar_url
    final results = await db.rawQuery(
      '''
      SELECT 
        bm.id,
        bm.board_id,
        bm.user_id,
        bm.role,
        bm.joined_at,
        p.email,
        p.full_name,
        p.avatar_url
      FROM ${AppDatabase.tableBoardMembers} bm
      LEFT JOIN ${AppDatabase.tableProfiles} p ON bm.user_id = p.id
      WHERE bm.board_id = ?
        AND NOT EXISTS (SELECT 1 FROM local_sync_metadata m
          WHERE m.entity_key = 'revoked_board:' || bm.board_id)
      ORDER BY bm.joined_at ASC, bm.id ASC;
    ''',
      [boardId],
    );

    return results.map(BoardMemberModel.fromLocalMap).toList();
  }

  @override
  Future<void> saveMembers(
    String boardId,
    List<BoardMemberModel> members,
  ) async {
    final db = await _db;
    await AppDatabase.transaction(db, (txn) async {
      for (final member in members) {
        // Đảm bảo hồ sơ người dùng tồn tại trong local_profiles để thỏa mãn khóa ngoại
        if (member.userId.isNotEmpty) {
          await saveLocalProfile(txn, {
            'id': member.userId,
            'email': member.email ?? '',
            'full_name': member.fullName,
            'avatar_url': member.avatarUrl,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          });
        }

        final map = member.toLocalMap();
        if ((map['board_id'] as String?)?.isEmpty ?? true) {
          map['board_id'] = boardId;
        }

        await _upsertRow(txn, AppDatabase.tableBoardMembers, map, 'id = ?', [
          member.id,
        ]);
      }
    });
  }

  @override
  Future<List<LabelModel>> getLabels(String boardId) async {
    final db = await _db;
    final results = await db.query(
      AppDatabase.tableLabels,
      where:
          "board_id = ? AND NOT EXISTS (SELECT 1 FROM local_sync_metadata m "
          "WHERE m.entity_key = 'revoked_board:' || local_labels.board_id)",
      whereArgs: [boardId],
      orderBy: 'created_at ASC, name ASC',
    );
    return results.map(LabelModel.fromLocalMap).toList();
  }

  @override
  Future<void> saveLabels(String boardId, List<LabelModel> labels) async {
    final db = await _db;
    await AppDatabase.transaction(db, (txn) async {
      for (final label in labels) {
        final map = label.toLocalMap();
        if ((map['board_id'] as String?)?.isEmpty ?? true) {
          map['board_id'] = boardId;
        }
        await _upsertRow(txn, AppDatabase.tableLabels, map, 'id = ?', [
          label.id,
        ]);
      }
    });
  }

  @override
  Future<void> reconcileLabels(String boardId, List<LabelModel> labels) async {
    final db = await _db;
    await AppDatabase.transaction(db, (txn) async {
      final pending = await txn.query(
        AppDatabase.tablePendingMutations,
        columns: ['entity_id'],
        where: 'mutation_type = ?',
        whereArgs: ['createLabel'],
      );
      final protected = pending.map((row) => row['entity_id']).toSet();
      await saveLabels(
        boardId,
        labels.where((label) => !protected.contains(label.id)).toList(),
      );
      final visible = {...labels.map((label) => label.id), ...protected};
      final cached = await txn.query(
        AppDatabase.tableLabels,
        columns: ['id'],
        where: 'board_id = ?',
        whereArgs: [boardId],
      );
      for (final row in cached) {
        if (!visible.contains(row['id'])) {
          await txn.delete(
            AppDatabase.tableLabels,
            where: 'id = ?',
            whereArgs: [row['id']],
          );
        }
      }
    });
  }

  @override
  Future<void> deleteLabel(String id) async {
    final db = await _db;
    await db.delete(AppDatabase.tableLabels, where: 'id = ?', whereArgs: [id]);
  }

  /// Trợ giúp Upsert an toàn (Update -> nếu không có dòng nào thì Insert)
  /// Tránh dùng ConflictAlgorithm.replace làm kích hoạt lệnh DELETE ngầm và ON DELETE CASCADE phá hủy dữ liệu con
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

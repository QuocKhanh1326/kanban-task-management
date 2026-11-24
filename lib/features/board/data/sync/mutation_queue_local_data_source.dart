import 'dart:async';

import 'package:sqflite/sqflite.dart';

import 'mutation_compactor.dart';
import 'mutation_context.dart';
import '../../../../core/database/app_database.dart';
import 'pending_mutation_model.dart';
import 'mutation_types.dart';
import '../../../../core/database/delta_sync.dart';

/// Giao diện nguồn dữ liệu quản trị hàng đợi ngoại tuyến cục bộ
abstract class MutationQueueLocalDataSource {
  static final changes = StreamController<String?>.broadcast();
  static final _workers = <Object, String? Function()>{};
  static String? get workerAccount =>
      _workers.isEmpty ? null : _workers.values.last();

  /// Mỗi chủ chỉ thu hồi phạm vi do chính mình đã đăng ký.
  static void registerWorker(Object owner, String? Function() account) {
    _workers[owner] = account;
  }

  static void unregisterWorker(Object owner) => _workers.remove(owner);
  Future<T?> dispatch<T>(
    PendingMutationModel mutation,
    Future<T> Function() send, {
    Future<void> Function(T value)? save,
    bool fromWorker = false,
  });
  Future<T> transaction<T>(Future<T> Function() action);

  Future<PendingMutationModel?> findPending(String entityId, MutationType type);

  Future<bool> hasMutation(String entityId, MutationType type);

  Future<Set<String>> protectedEntityIds({
    bool protectFailedDeletes = true,
    bool includeFailed = true,
  });

  /// Chỉ xác nhận nội dung đã gửi; giữ lại thay đổi mới phát sinh.
  Future<bool> completeIfUnchanged(PendingMutationModel mutation);

  Future<PendingMutationModel?> mutate({
    required String entityId,
    required MutationType type,
    required Map<String, dynamic> payload,
    required Future<void> Function() write,
  });

  /// Khởi tạo factory trỏ tới cài đặt mặc định
  factory MutationQueueLocalDataSource({
    Database? database,
    AppDatabase? appDatabase,
  }) = MutationQueueLocalDataSourceImpl;

  /// Thêm đột biến vào hàng đợi với thuật toán gộp lệnh thông minh (Queue Compaction)
  Future<void> enqueueMutation({
    required String entityId,
    required MutationType type,
    required Map<String, dynamic> payload,
    DateTime? createdAt,
  });

  /// Lấy danh sách đột biến đang chờ xử lý theo thứ tự thời gian tăng dần (FIFO)
  Future<List<PendingMutationModel>> getPendingMutations({
    int limit = 50,
    PendingMutationModel? after,
  });

  Future<bool> failIfUnchanged(PendingMutationModel mutation, String reason);
  Future<void> retryFailed();
  Future<Map<String, String>> getFailures();

  /// Đánh dấu danh sách đột biến chuyển sang trạng thái đang đồng bộ (syncing)
  Future<void> markAsSyncing(List<String> ids);

  /// Đánh dấu đột biến đã hoàn thành thành công và xóa khỏi hàng đợi
  Future<void> markAsCompleted(String id);

  /// Đánh dấu đột biến thất bại, tăng số lần thử lại và cập nhật trạng thái nếu vượt ngưỡng
  Future<void> markAsFailed(
    String id, {
    String? errorMessage,
    int maxRetries = 3,
  });

  /// Khôi phục toàn bộ các đột biến đang ở trạng thái syncing trở về pending
  Future<void> resetSyncingToPending();

  /// Đếm tổng số lượng đột biến đang chờ xử lý (status = pending)
  Future<int> getPendingCount();

  /// Xóa sạch toàn bộ dữ liệu trong hàng đợi
  Future<void> clearQueue();
}

/// Triển khai MutationQueueLocalDataSource trực tiếp trên cơ sở dữ liệu SQLite
class MutationQueueLocalDataSourceImpl implements MutationQueueLocalDataSource {
  static final _activeClaims = <String>{};
  final Database? database;
  final AppDatabase _appDatabase;

  MutationQueueLocalDataSourceImpl({this.database, AppDatabase? appDatabase})
    : _appDatabase = appDatabase ?? AppDatabase.instance;

  Future<DatabaseExecutor> get _db =>
      AppDatabase.executor(database, _appDatabase);

  @override
  Future<T?> dispatch<T>(
    PendingMutationModel mutation,
    Future<T> Function() send, {
    Future<void> Function(T value)? save,
    bool fromWorker = false,
  }) async {
    if (!fromWorker &&
        MutationQueueLocalDataSource.workerAccount != null &&
        MutationQueueLocalDataSource.workerAccount ==
            AppDatabase.instance.accountId) {
      return null;
    }
    final db = await _db;
    final account = AppDatabase.instance.accountId;
    final claimed = await AppDatabase.transaction(db, (txn) async {
      final payload = mutation.payloadMap;
      final parents = <String>{
        if (payload['board_id'] is String) payload['board_id'] as String,
        if (payload['column_id'] is String) payload['column_id'] as String,
        if (payload['card_id'] is String) payload['card_id'] as String,
        if (payload['label_id'] is String) payload['label_id'] as String,
        if (payload['checklist_id'] is String)
          payload['checklist_id'] as String,
      }..remove(mutation.entityId);
      for (final parent in parents) {
        final rows = await txn.query(
          AppDatabase.tablePendingMutations,
          where: "entity_id = ? AND mutation_type IN ('createBoard', 'createCard', 'createColumn', 'createChecklist', 'createSubtask', 'createLabel')",
          whereArgs: [parent],
          limit: 1,
        );
        if (rows.isNotEmpty) return false;
      }
      if (mutation.type == MutationType.deleteColumn) {
        final moves = await txn.query(
          AppDatabase.tablePendingMutations,
          where: 'mutation_type IN (?, ?)',
          whereArgs: ['moveCard', 'updateCard'],
        );
        for (final row in moves) {
          final payload = PendingMutationModel.decodePayload(
            row['payload'] as String,
          );
          if (payload['column_id'] == mutation.entityId) continue;
          if (payload['source_column_id'] == mutation.entityId) return false;
          if (payload['source_column_id'] == null) {
            final card = await txn.query(
              AppDatabase.tableCards,
              columns: ['board_id'],
              where: 'id = ?',
              whereArgs: [row['entity_id']],
              limit: 1,
            );
            if (card.isEmpty ||
                card.single['board_id'] == mutation.payloadMap['board_id']) {
              return false;
            }
          }
        }
      }
      final active = await txn.query(
        AppDatabase.tablePendingMutations,
        where:
            "entity_id = ? AND id != ? AND (status = 'syncing' OR "
            "(mutation_type IN "
            "('createBoard', 'createCard', 'createColumn', 'createComment', 'createChecklist', 'createSubtask', 'createLabel')))",
        whereArgs: [mutation.entityId, mutation.id],
        limit: 1,
      );
      if (active.isNotEmpty) return false;
      return await txn.update(
            AppDatabase.tablePendingMutations,
            {'status': 'syncing', 'retry_count': mutation.retryCount + 1},
            where: 'id = ? AND payload = ? AND created_at = ? AND status = ?',
            whereArgs: [
              mutation.id,
              mutation.payload,
              mutation.createdAt.toIso8601String(),
              'pending',
            ],
          ) ==
          1;
    });
    if (!claimed) return null;
    _activeClaims.add(mutation.id);
    try {
      final result = await send();
      AppDatabase.ensureAccount(account);
      await AppDatabase.transaction(db, (_) async {
        if (await completeIfUnchanged(mutation.copyWith(status: 'syncing')) &&
            save != null &&
            !(await protectedEntityIds()).contains(mutation.entityId)) {
          await save(result);
        }
      });
      return result;
    } finally {
      // Dùng đúng kết nối đã nhận lệnh, kể cả khi phiên vừa thay đổi.
      try {
        await db.update(
          AppDatabase.tablePendingMutations,
          {'status': 'pending'},
          where: 'id = ? AND status = ?',
          whereArgs: [mutation.id, 'syncing'],
        );
      } finally {
        _activeClaims.remove(mutation.id);
      }
    }
  }

  @override
  Future<T> transaction<T>(Future<T> Function() action) async =>
      AppDatabase.transaction(await _db, (_) => action());

  @override
  Future<Set<String>> protectedEntityIds({
    bool protectFailedDeletes = true,
    bool includeFailed = true,
  }) async {
    final rows = await (await _db).query(
      AppDatabase.tablePendingMutations,
      columns: ['entity_id', 'payload', 'mutation_type', 'status'],
      where: includeFailed ? null : "status != 'failed'",
    );
    final ids = <String>{};
    for (final row in rows) {
      final type = MutationType.tryFromString(row['mutation_type'] as String?);
      if (!protectFailedDeletes &&
          row['status'] == 'failed' &&
          (type?.isDelete == true ||
              type == MutationType.removeLabel ||
              type == MutationType.unassignUser)) {
        // Xóa bị từ chối không che bản máy chủ; vẫn giữ lệnh lỗi để thử lại có chủ ý.
        continue;
      }
      ids.add(row['entity_id'] as String);
      final payload = PendingMutationModel.decodePayload(
        row['payload'] as String,
      );
      for (final key in ['card_id', 'column_id', 'source_column_id']) {
        final parent = payload[key];
        if (parent is String && parent.isNotEmpty) ids.add(parent);
      }
    }
    return ids;
  }

  @override
  Future<PendingMutationModel?> mutate({
    required String entityId,
    required MutationType type,
    required Map<String, dynamic> payload,
    required Future<void> Function() write,
  }) async {
    final result = await transaction(() async {
      final db = await _db;
      final context = await captureMutationContext(db, entityId, type, payload);
      final effectivePayload = context.payload;
      final obsolete = context.obsolete;
      await write();
      effectivePayload.addAll(payload);
      await enqueueMutation(
        entityId: entityId,
        type: type,
        payload: effectivePayload,
      );
      // Lệnh xóa cha hoặc triệt tiêu tạo cha đã bao phủ các thao tác con này.
      for (final id in obsolete) {
        await db.delete(
          AppDatabase.tablePendingMutations,
          where: 'id = ?',
          whereArgs: [id],
        );
      }
      return findPending(entityId, type);
    });
    MutationQueueLocalDataSource.changes.add(AppDatabase.instance.accountId);
    return result;
  }

  @override
  Future<bool> hasMutation(String entityId, MutationType type) async {
    final rows = await (await _db).query(
      AppDatabase.tablePendingMutations,
      columns: ['id'],
      where: 'entity_id = ? AND mutation_type = ?',
      whereArgs: [entityId, type.toDbString()],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  @override
  Future<PendingMutationModel?> findPending(
    String entityId,
    MutationType type,
  ) async {
    final rows = await (await _db).query(
      AppDatabase.tablePendingMutations,
      where: 'entity_id = ? AND mutation_type = ? AND status = ?',
      whereArgs: [entityId, type.toDbString(), 'pending'],
      limit: 1,
    );
    return rows.isEmpty ? null : PendingMutationModel.fromLocalMap(rows.first);
  }

  @override
  Future<bool> completeIfUnchanged(PendingMutationModel mutation) async {
    final count = await (await _db).delete(
      AppDatabase.tablePendingMutations,
      where: 'id = ? AND payload = ? AND created_at = ? AND status = ?',
      whereArgs: [
        mutation.id,
        mutation.payload,
        mutation.createdAt.toIso8601String(),
        mutation.status,
      ],
    );
    if (count == 1) invalidateRemoteReads();
    return count == 1;
  }

  @override
  Future<void> enqueueMutation({
    required String entityId,
    required MutationType type,
    required Map<String, dynamic> payload,
    DateTime? createdAt,
  }) async => MutationCompactor.enqueue(
    await _db,
    entityId: entityId,
    type: type,
    payload: payload,
    createdAt: createdAt,
  );

  @override
  Future<List<PendingMutationModel>> getPendingMutations({
    int limit = 50,
    PendingMutationModel? after,
  }) async {
    final db = await _db;
    final rows = await db.query(
      AppDatabase.tablePendingMutations,
      where:
          'status = ?${after == null ? '' : ' AND (created_at > ? OR (created_at = ? AND id > ?))'}',
      whereArgs: [
        MutationStatus.pending.toDbString(),
        if (after != null) ...[
          after.createdAt.toIso8601String(),
          after.createdAt.toIso8601String(),
          after.id,
        ],
      ],
      orderBy: 'created_at ASC, id ASC',
      limit: limit,
    );
    return rows.map((r) => PendingMutationModel.fromLocalMap(r)).toList();
  }

  @override
  Future<bool> failIfUnchanged(PendingMutationModel mutation, String reason) =>
      transaction(() async {
        final db = await _db;
        final changed = await db.update(
          AppDatabase.tablePendingMutations,
          {'status': 'failed'},
          where: 'id = ? AND payload = ? AND created_at = ? AND status = ?',
          whereArgs: [
            mutation.id,
            mutation.payload,
            mutation.createdAt.toIso8601String(),
            'pending',
          ],
        );
        if (changed == 0) return false;
        await db.update(
          AppDatabase.tablePendingMutations,
          {'last_error': reason},
          where: 'id = ?',
          whereArgs: [mutation.id],
        );
        return true;
      });

  @override
  Future<Map<String, String>> getFailures() async {
    final rows = await (await _db).query(
      AppDatabase.tablePendingMutations,
      where: "status = 'failed'",
    );
    return {
      for (final row in rows)
        row['entity_id'] as String:
            row['last_error'] as String? ?? 'Thay đổi chưa đồng bộ được.',
    };
  }

  @override
  Future<void> retryFailed() => transaction(() async {
    final db = await _db;
    await db.update(AppDatabase.tablePendingMutations, {
      'status': 'pending',
      'last_error': null,
    }, where: "status = 'failed'");
  });

  @override
  Future<void> markAsSyncing(List<String> ids) async {
    if (ids.isEmpty) return;
    final db = await _db;
    final placeholders = List.filled(ids.length, '?').join(',');
    await db.update(
      AppDatabase.tablePendingMutations,
      {'status': MutationStatus.syncing.toDbString()},
      where: 'id IN ($placeholders) AND status = ?',
      whereArgs: [...ids, MutationStatus.pending.toDbString()],
    );
  }

  @override
  Future<void> markAsCompleted(String id) async {
    final db = await _db;
    await db.delete(
      AppDatabase.tablePendingMutations,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  @override
  Future<void> markAsFailed(
    String id, {
    String? errorMessage,
    int maxRetries = 3,
  }) => transaction(() async {
    final db = await _db;
    final rows = await db.query(
      AppDatabase.tablePendingMutations,
      columns: ['retry_count'],
      where: 'id = ?',
      whereArgs: [id],
    );
    if (rows.isEmpty) return;

    final currentRetry = (rows.first['retry_count'] as num?)?.toInt() ?? 0;
    final newRetry = currentRetry + 1;
    final newStatus = newRetry >= maxRetries
        ? MutationStatus.failed.toDbString()
        : MutationStatus.pending.toDbString();

    await db.update(
      AppDatabase.tablePendingMutations,
      {
        'retry_count': newRetry,
        'status': newStatus,
        'last_error': errorMessage,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  });

  @override
  Future<void> resetSyncingToPending() async {
    final db = await _db;
    final rows = await db.query(
      AppDatabase.tablePendingMutations,
      columns: ['id'],
      where: "status = 'syncing'",
    );
    for (final row in rows) {
      if (_activeClaims.contains(row['id'])) continue;
      await db.update(
        AppDatabase.tablePendingMutations,
        {'status': MutationStatus.pending.toDbString()},
        where: 'id = ? AND status = ?',
        whereArgs: [row['id'], MutationStatus.syncing.toDbString()],
      );
    }
  }

  @override
  Future<int> getPendingCount() async {
    final db = await _db;
    final result = await db.rawQuery(
      'SELECT COUNT(*) as count FROM ${AppDatabase.tablePendingMutations} WHERE status = ?;',
      [MutationStatus.pending.toDbString()],
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  @override
  Future<void> clearQueue() async {
    final db = await _db;
    await db.delete(AppDatabase.tablePendingMutations);
  }
}

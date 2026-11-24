import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/database/delta_sync.dart';
import '../../../../core/services/uuid_service.dart';
import 'mutation_types.dart';
import 'pending_mutation_model.dart';

/// Gộp ý định Kanban chưa gửi trong cùng giao dịch với dữ liệu cục bộ.
abstract final class MutationCompactor {
  static Future<void> enqueue(
    DatabaseExecutor db, {
    required String entityId,
    required MutationType type,
    required Map<String, dynamic> payload,
    DateTime? createdAt,
  }) async {
    invalidateRemoteReads();
    final effectiveTime = (createdAt ?? DateTime.now().toUtc());
    final effectiveTimeStr = effectiveTime.toIso8601String();

    await AppDatabase.transaction(db, (txn) async {
      if (type == MutationType.deleteChecklist) {
        final children = await txn.query(
          AppDatabase.tablePendingMutations,
          where: "status IN ('pending', 'failed')",
        );
        for (final row in children) {
          final child = PendingMutationModel.fromLocalMap(row);
          if (child.payloadMap['checklist_id'] == entityId) {
            await txn.delete(
              AppDatabase.tablePendingMutations,
              where: 'id = ?',
              whereArgs: [child.id],
            );
          }
        }
      }
      if ([
        MutationType.addLabel,
        MutationType.removeLabel,
        MutationType.assignUser,
        MutationType.unassignUser,
      ].contains(type)) {
        // Ý định cuối cùng trên cùng một quan hệ thay thế lệnh chưa gửi hoặc đã lỗi.
        await txn.delete(
          AppDatabase.tablePendingMutations,
          where: "entity_id = ? AND status IN ('pending', 'failed')",
          whereArgs: [entityId],
        );
      }
      // Truy vấn các bản ghi đang ở trạng thái 'pending' của cùng entity_id
      final existingRows = await txn.query(
        AppDatabase.tablePendingMutations,
        where: "entity_id = ? AND status IN ('pending', 'failed')",
        whereArgs: [entityId],
        orderBy: 'created_at ASC',
      );

      final existingPending = existingRows
          .map((r) => PendingMutationModel.fromLocalMap(r))
          .toList();

      final pendingCreate = existingPending
          .cast<PendingMutationModel?>()
          .firstWhere(
            (m) =>
                MutationType.tryFromString(m!.mutationType)?.isCreate == true,
            orElse: () => null,
          );

      // Kịch bản 4: Tạo mới rồi xóa ngay khi vẫn offline (create pending -> delete)
      // Xóa sạch toàn bộ bản ghi pending của entityId, không chèn lệnh delete
      if (type.isDelete &&
          pendingCreate != null &&
          pendingCreate.retryCount == 0) {
        await txn.delete(
          AppDatabase.tablePendingMutations,
          where: "entity_id = ? AND status IN ('pending', 'failed')",
          whereArgs: [entityId],
        );
        return;
      }

      // Kịch bản 5: Xóa thực thể đã có trên server (delete khi không có create pending)
      // Xóa toàn bộ các mutation pending cũ (update, move) và chèn duy nhất 1 dòng delete
      if (type.isDelete && pendingCreate == null) {
        await txn.delete(
          AppDatabase.tablePendingMutations,
          where: "entity_id = ? AND status IN ('pending', 'failed')",
          whereArgs: [entityId],
        );
        final deleteMutation = PendingMutationModel(
          id: UuidService.generate(),
          entityId: entityId,
          mutationType: type.toDbString(),
          payload: jsonEncode(payload),
          status: MutationStatus.pending.toDbString(),
          createdAt: effectiveTime,
          retryCount: 0,
        );
        await txn.insert(
          AppDatabase.tablePendingMutations,
          deleteMutation.toLocalMap(),
        );
        return;
      }

      // Kịch bản 3: Tạo mới rồi cập nhật hoặc di chuyển khi vẫn offline (create pending -> update/move)
      // Cập nhật trực tiếp các trường mới vào payload của chính dòng create pending
      if ((type.isUpdate || type.isMove) &&
          pendingCreate != null &&
          pendingCreate.retryCount == 0) {
        final currentPayload = PendingMutationModel.decodePayload(
          pendingCreate.payload,
        );
        final originalColumn = currentPayload['source_column_id'];
        currentPayload.addAll(payload);
        if (originalColumn != null) {
          currentPayload['source_column_id'] = originalColumn;
        }
        await txn.update(
          AppDatabase.tablePendingMutations,
          {
            'status': 'pending',
            'last_error': null,
            'payload': jsonEncode(currentPayload),
            'created_at': effectiveTimeStr,
          },
          where: 'id = ?',
          whereArgs: [pendingCreate.id],
        );
        return;
      }

      // Kịch bản 1: Kéo thả vị trí liên tiếp (move -> move)
      // Nếu đã có mutation pending cùng loại move, ghi đè payload mới nhất và cập nhật thời gian
      if (type.isMove) {
        final pendingMove = existingPending
            .cast<PendingMutationModel?>()
            .firstWhere(
              (m) =>
                  MutationType.tryFromString(m!.mutationType)?.isMove == true,
              orElse: () => null,
            );
        if (pendingMove != null) {
          final currentPayload = PendingMutationModel.decodePayload(
            pendingMove.payload,
          );
          final originalColumn = currentPayload['source_column_id'];
          currentPayload.addAll(payload);
          if (originalColumn != null) {
            currentPayload['source_column_id'] = originalColumn;
          }
          await txn.update(
            AppDatabase.tablePendingMutations,
            {
              'status': 'pending',
              'last_error': null,
              'payload': jsonEncode(currentPayload),
              'created_at': effectiveTimeStr,
            },
            where: 'id = ?',
            whereArgs: [pendingMove.id],
          );
          return;
        }
      }

      // Kịch bản 2: Cập nhật thuộc tính liên tiếp (update -> update)
      // Nếu đã có mutation pending cùng loại update, hợp nhất payload JSON và cập nhật thời gian
      if (type.isUpdate) {
        final pendingUpdate = existingPending
            .cast<PendingMutationModel?>()
            .firstWhere(
              (m) =>
                  MutationType.tryFromString(m!.mutationType)?.isUpdate == true,
              orElse: () => null,
            );
        if (pendingUpdate != null) {
          final currentPayload = PendingMutationModel.decodePayload(
            pendingUpdate.payload,
          );
          final originalColumn = currentPayload['source_column_id'];
          currentPayload.addAll(payload);
          if (originalColumn != null) {
            currentPayload['source_column_id'] = originalColumn;
          }
          await txn.update(
            AppDatabase.tablePendingMutations,
            {
              'status': 'pending',
              'last_error': null,
              'payload': jsonEncode(currentPayload),
              'created_at': effectiveTimeStr,
            },
            where: 'id = ?',
            whereArgs: [pendingUpdate.id],
          );
          return;
        }
      }

      // Trường hợp mặc định: Thêm bản ghi đột biến mới vào hàng đợi
      final newMutation = PendingMutationModel(
        id: UuidService.generate(),
        entityId: entityId,
        mutationType: type.toDbString(),
        payload: jsonEncode(payload),
        status: MutationStatus.pending.toDbString(),
        createdAt: effectiveTime,
        retryCount: 0,
      );
      await txn.insert(
        AppDatabase.tablePendingMutations,
        newMutation.toLocalMap(),
      );
    });
  }
}

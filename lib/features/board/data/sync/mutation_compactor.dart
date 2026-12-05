import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/database/delta_sync.dart';
import '../../../../core/services/uuid_service.dart';
import 'mutation_types.dart';
import 'pending_mutation_model.dart';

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
      if (type == MutationType.addCardDependency ||
          type == MutationType.removeCardDependency) {
        final existingDepRows = await txn.query(
          AppDatabase.tablePendingMutations,
          where: "entity_id = ? AND status IN ('pending', 'failed')",
          whereArgs: [entityId],
        );
        final pendingAdd = existingDepRows
            .map((r) => PendingMutationModel.fromLocalMap(r))
            .cast<PendingMutationModel?>()
            .firstWhere(
              (m) =>
                  MutationType.tryFromString(m!.mutationType) ==
                  MutationType.addCardDependency,
              orElse: () => null,
            );
        await txn.delete(
          AppDatabase.tablePendingMutations,
          where: "entity_id = ? AND status IN ('pending', 'failed')",
          whereArgs: [entityId],
        );
        if (type == MutationType.removeCardDependency &&
            pendingAdd != null &&
            pendingAdd.retryCount == 0) {
          return;
        }
        final nextDepMutation = PendingMutationModel(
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
          nextDepMutation.toLocalMap(),
        );
        return;
      }
      if ([
        MutationType.addLabel,
        MutationType.removeLabel,
        MutationType.assignUser,
        MutationType.unassignUser,
      ].contains(type)) {
        await txn.delete(
          AppDatabase.tablePendingMutations,
          where: "entity_id = ? AND status IN ('pending', 'failed')",
          whereArgs: [entityId],
        );
      }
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

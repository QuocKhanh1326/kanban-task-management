import '../models/default_board_labels.dart';
import '../../../../core/services/uuid_service.dart';
import '../../domain/entities/board_label.dart';
import '../../domain/repositories/label_repository.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/errors/failures.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/database/delta_sync.dart';
import '../sync/mutation_queue_local_data_source.dart';
import '../sync/mutation_types.dart';
import '../../../../core/services/network_info_service.dart';
import '../datasources/board_local_data_source.dart';
import '../datasources/card_local_data_source.dart';
import '../datasources/label_remote_data_source.dart';
import '../models/label_model.dart';

// Giao diện kho lưu trữ quản lý Nhãn phân loại (LabelRepository)
// Triển khai LabelRepository bọc ngoại lệ Failure an toàn
class LabelRepositoryImpl implements LabelRepository {
  static final _pendingLoads = <(String?, String), Future<List<BoardLabel>>>{};
  final LabelRemoteDataSource remoteDataSource;
  final BoardLocalDataSource localDataSource;
  final CardLocalDataSource cardLocalDataSource;
  final MutationQueueLocalDataSource mutationQueue;
  final NetworkInfoService networkInfo;

  LabelRepositoryImpl({
    required this.remoteDataSource,
    BoardLocalDataSource? localDataSource,
    CardLocalDataSource? cardLocalDataSource,
    MutationQueueLocalDataSource? mutationQueue,
    NetworkInfoService? networkInfo,
  }) : localDataSource = localDataSource ?? BoardLocalDataSource(),
       cardLocalDataSource = cardLocalDataSource ?? CardLocalDataSource(),
       mutationQueue = mutationQueue ?? MutationQueueLocalDataSource(),
       networkInfo = networkInfo ?? NetworkInfoService();

  // 6 màu cơ bản mặc định chuẩn cho mỗi bảng công việc
  static const List<String> defaultBoardColors = defaultBoardLabelColors;

  @override
  Future<List<BoardLabel>> readCachedBoardLabels(String boardId) =>
      AppDatabase.inAccount(() async {
        final rows = await localDataSource.getLabels(boardId);
        return rows.map((row) => row.toEntity()).toList();
      });

  @override
  Future<List<BoardLabel>> fetchBoardLabels(String boardId) =>
      AppDatabase.inAccount(() async {
        final key = (AppDatabase.instance.accountId, boardId);
        final pending = _pendingLoads[key];
        if (pending != null) return pending;
        // Nhiều màn hình tải cùng bảng chỉ được khởi tạo một bộ nhãn mặc định.
        final loading = _loadBoardLabels(boardId);
        _pendingLoads[key] = loading;
        try {
          return await loading;
        } finally {
          if (identical(_pendingLoads[key], loading)) _pendingLoads.remove(key);
        }
      });

  Future<List<BoardLabel>> _loadBoardLabels(String boardId) =>
      AppDatabase.inAccount<List<LabelModel>>(() async {
        final managed = MutationQueueLocalDataSource.workerAccount != null;
        final isCurrentRead = beginRemoteRead('board_labels_$boardId');
        Future<List<LabelModel>> storeSnapshot(List<LabelModel> rows) async {
          if (!managed) return rows;
          return mutationQueue.transaction(() async {
            if (!isCurrentRead()) return localDataSource.getLabels(boardId);
            await localDataSource.reconcileLabels(boardId, rows);
            return localDataSource.getLabels(boardId);
          });
        }

        final cached = managed
            ? await localDataSource.getLabels(boardId)
            : <LabelModel>[];
        if (managed &&
            await mutationQueue.hasMutation(
              boardId,
              MutationType.createBoard,
            )) {
          // Bổ sung bảng tạo từ phiên bản cũ, chưa gửi; không ghi khi đọc bảng của người khác.
          await mutationQueue.transaction(() async {
            final current = await localDataSource.getLabels(boardId);
            final colors = current.map((l) => l.colorHex.toUpperCase()).toSet();
            final ids = current.map((l) => l.id).toSet();
            for (final label in defaultBoardLabels(boardId)) {
              if (colors.contains(label.colorHex) ||
                  ids.contains(label.id) ||
                  await mutationQueue.hasMutation(
                    label.id,
                    MutationType.createLabel,
                  )) {
                continue;
              }
              await _queueLabel(label);
            }
          });
          return localDataSource.getLabels(boardId);
        }
        if (managed && !await networkInfo.isConnected) return cached;
        try {
          final existing = await remoteDataSource.getBoardLabels(boardId);
          if (managed) return await storeSnapshot(existing);

          final existingColors = existing
              .map((l) => l.colorHex.toUpperCase())
              .toSet();

          final missingDefaultColors = defaultBoardColors
              .where((hex) => !existingColors.contains(hex.toUpperCase()))
              .toList();

          if (missingDefaultColors.isEmpty) {
            return await storeSnapshot(existing);
          }

          // Tự động khởi tạo các nhãn màu mặc định còn thiếu
          final createdList = <LabelModel>[];
          for (final hex in missingDefaultColors) {
            try {
              final created = await remoteDataSource.createLabel(
                boardId: boardId,
                name: '',
                colorHex: hex,
              );
              createdList.add(created);
            } catch (_) {}
          }

          final result = [...createdList, ...existing];
          return await storeSnapshot(result);
        } on StateError {
          AppDatabase.checkSession();
          if (managed && cached.isNotEmpty) return cached;
          throw const ServerFailure('Không thể tải danh sách nhãn phân loại.');
        } on Failure {
          rethrow;
        } on PostgrestException catch (e) {
          if (managed && cached.isNotEmpty) return cached;
          throw ServerFailure(e.message);
        } catch (_) {
          if (managed && cached.isNotEmpty) return cached;
          throw const ServerFailure('Không thể tải danh sách nhãn phân loại.');
        }
      }).then((value) => value.map((row) => row.toEntity()).toList());

  Future<LabelModel> _queueLabel(LabelModel label) async {
    await mutationQueue.mutate(
      entityId: label.id,
      type: MutationType.createLabel,
      payload: label.toLocalMap(),
      write: () => localDataSource.saveLabels(label.boardId, [label]),
    );
    return label;
  }

  @override
  Future<BoardLabel> createLabel({
    required String boardId,
    required String name,
    required String colorHex,
  }) => AppDatabase.inAccount<LabelModel>(() async {
    try {
      return await _queueLabel(
        LabelModel(
          id: UuidService.generate(),
          boardId: boardId,
          name: name.trim(),
          colorHex: colorHex,
          createdAt: DateTime.now().toUtc(),
        ),
      );
    } on StateError {
      rethrow;
    } on Failure {
      rethrow;
    } catch (_) {
      throw const ServerFailure('Không thể tạo nhãn phân loại mới.');
    }
  }).then((label) => label.toEntity());

  Future<void> _requireSyncedLabel(String id) async {
    if (await mutationQueue.hasMutation(id, MutationType.createLabel)) {
      throw const ValidationFailure(
        'Nhãn mới đang chờ đồng bộ. Hãy kết nối mạng và thử lại sau.',
      );
    }
  }

  @override
  Future<BoardLabel> updateLabel({
    required String labelId,
    required String name,
    required String colorHex,
  }) => AppDatabase.inAccount<LabelModel>(() async {
    try {
      await _requireSyncedLabel(labelId);
      final label = await remoteDataSource.updateLabel(
        labelId: labelId,
        name: name,
        colorHex: colorHex,
      );
      if (MutationQueueLocalDataSource.workerAccount != null) {
        await mutationQueue.transaction(() async {
          invalidateRemoteReads();
          await localDataSource.saveLabels(label.boardId, [label]);
        });
      }
      return label;
    } on StateError {
      rethrow;
    } on Failure {
      rethrow;
    } on PostgrestException catch (e) {
      throw ServerFailure(e.message);
    } catch (_) {
      throw const ServerFailure('Không thể cập nhật thông tin nhãn.');
    }
  }).then((value) => value.toEntity());

  @override
  Future<void> deleteLabel(String labelId) => AppDatabase.inAccount(() async {
    try {
      await _requireSyncedLabel(labelId);
      await remoteDataSource.deleteLabel(labelId);
      if (MutationQueueLocalDataSource.workerAccount != null) {
        await mutationQueue.transaction(() async {
          invalidateRemoteReads();
          await localDataSource.deleteLabel(labelId);
        });
      }
    } on StateError {
      rethrow;
    } on Failure {
      rethrow;
    } on PostgrestException catch (e) {
      throw ServerFailure(e.message);
    } catch (_) {
      throw const ServerFailure('Không thể xóa nhãn phân loại.');
    }
  });

  @override
  Future<void> assignLabelToCard({
    required String cardId,
    required String labelId,
  }) => AppDatabase.inAccount(() async {
    if (MutationQueueLocalDataSource.workerAccount != null) {
      return _changeLabel(cardId, labelId, true);
    }
    try {
      await remoteDataSource.assignLabelToCard(
        cardId: cardId,
        labelId: labelId,
      );
    } on StateError {
      rethrow;
    } on Failure {
      rethrow;
    } on PostgrestException catch (e) {
      throw ServerFailure(e.message);
    } catch (_) {
      throw const ServerFailure('Không thể gán nhãn vào thẻ công việc.');
    }
  });

  @override
  Future<void> removeLabelFromCard({
    required String cardId,
    required String labelId,
  }) => AppDatabase.inAccount(() async {
    if (MutationQueueLocalDataSource.workerAccount != null) {
      return _changeLabel(cardId, labelId, false);
    }
    try {
      await remoteDataSource.removeLabelFromCard(
        cardId: cardId,
        labelId: labelId,
      );
    } on StateError {
      rethrow;
    } on Failure {
      rethrow;
    } on PostgrestException catch (e) {
      throw ServerFailure(e.message);
    } catch (_) {
      throw const ServerFailure('Không thể gỡ nhãn khỏi thẻ công việc.');
    }
  });

  Future<void> _changeLabel(String cardId, String labelId, bool assigned) =>
      AppDatabase.inAccount(
        () => mutationQueue.transaction(() async {
          final card = await cardLocalDataSource.getCardById(cardId);
          if (card == null) {
            throw const ValidationFailure('Chưa có dữ liệu thẻ trên thiết bị.');
          }
          final labels = [...card.labels]
            ..removeWhere((label) => label.id == labelId);
          if (assigned) {
            final label = (await localDataSource.getLabels(card.boardId))
                .where((label) => label.id == labelId)
                .firstOrNull;
            if (label == null) {
              throw const ValidationFailure(
                'Chưa có dữ liệu nhãn trên thiết bị.',
              );
            }
            labels.add(label);
          }
          await mutationQueue.mutate(
            entityId: 'label:$cardId:$labelId',
            type: assigned ? MutationType.addLabel : MutationType.removeLabel,
            payload: {'card_id': cardId, 'label_id': labelId},
            write: () =>
                cardLocalDataSource.saveCard(card.copyWith(labels: labels)),
          );
        }),
      );
}

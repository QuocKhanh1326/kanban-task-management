import '../../domain/ordering/fractional_indexing.dart';
import '../../domain/entities/board_column.dart';

import 'dart:async';

import '../../../../core/database/app_database.dart';
import '../../../../core/services/offline_sync_events.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/errors/failures.dart';
import '../../domain/repositories/column_repository.dart';
import 'column_event.dart';
import 'column_state.dart';

// BLoC quản lý danh sách và thao tác CRUD trên các cột trạng thái của Board
class ColumnBloc extends Bloc<ColumnEvent, ColumnState> {
  final ColumnRepository repository;
  StreamSubscription<String?>? _syncSubscription;
  String? _boardId;
  int _loadVersion = 0;

  ColumnBloc({required this.repository, List<BoardColumn>? initialColumns})
    : super(
        initialColumns != null && initialColumns.isNotEmpty
            ? ColumnLoaded(initialColumns)
            : const ColumnInitial(),
      ) {
    on<ColumnFetchRequested>(_onColumnFetchRequested);
    on<ColumnCreateSubmitted>(_onColumnCreateSubmitted);
    on<ColumnUpdateTitleSubmitted>(_onColumnUpdateTitleSubmitted);
    on<ColumnDeleteSubmitted>(_onColumnDeleteSubmitted);
    on<ColumnArchiveSubmitted>(
      _onColumnArchiveSubmitted,
      transformer: (events, mapper) => events.asyncExpand(mapper),
    );
    on<ColumnMoved>(_onColumnMoved);
    final account = AppDatabase.instance.accountId;
    _syncSubscription = OfflineSyncEvents.completions.stream.listen((id) {
      if (!isClosed &&
          id == account &&
          id == AppDatabase.instance.accountId &&
          _boardId != null) {
        add(ColumnFetchRequested(_boardId!, silent: true));
      }
    });
  }

  Future<void> _onColumnFetchRequested(
    ColumnFetchRequested event,
    Emitter<ColumnState> emit,
  ) async {
    _boardId = event.boardId;
    final version = ++_loadVersion;
    if (!event.silent && state is! ColumnLoaded) {
      emit(const ColumnLoading());
    }
    try {
      await for (final columns in repository.watchColumns(event.boardId)) {
        if (emit.isDone || version != _loadVersion) return;
        emit(ColumnLoaded(columns));
      }
    } on Failure catch (failure) {
      if (!emit.isDone &&
          (!event.silent || failure is PermissionFailure) &&
          version == _loadVersion) {
        emit(
          ColumnFailureState(
            failure.message,
            accessDenied: failure is PermissionFailure,
          ),
        );
      }
    } catch (_) {
      if (!emit.isDone && !event.silent && version == _loadVersion) {
        emit(const ColumnFailureState('Lỗi kết nối khi tải danh sách cột.'));
      }
    }
  }

  @override
  Future<void> close() async {
    await _syncSubscription?.cancel();
    return super.close();
  }

  Future<void> _onColumnCreateSubmitted(
    ColumnCreateSubmitted event,
    Emitter<ColumnState> emit,
  ) async {
    try {
      await repository.createColumn(
        boardId: event.boardId,
        title: event.title,
        position: event.position,
      );
      add(ColumnFetchRequested(event.boardId));
    } on Failure catch (failure) {
      emit(ColumnFailureState(failure.message));
    } catch (_) {
      emit(const ColumnFailureState('Lỗi khi tạo cột mới.'));
    }
  }

  Future<void> _onColumnUpdateTitleSubmitted(
    ColumnUpdateTitleSubmitted event,
    Emitter<ColumnState> emit,
  ) async {
    try {
      await repository.updateColumnTitle(event.columnId, event.newTitle);
      add(ColumnFetchRequested(event.boardId));
    } on Failure catch (failure) {
      emit(ColumnFailureState(failure.message));
    } catch (_) {
      emit(const ColumnFailureState('Lỗi khi đổi tên cột.'));
    }
  }

  Future<void> _onColumnDeleteSubmitted(
    ColumnDeleteSubmitted event,
    Emitter<ColumnState> emit,
  ) async {
    try {
      await repository.deleteColumn(event.columnId);
      add(ColumnFetchRequested(event.boardId));
    } on Failure catch (failure) {
      emit(ColumnFailureState(failure.message));
    } catch (_) {
      emit(const ColumnFailureState('Lỗi khi xóa cột.'));
    }
  }

  Future<void> _onColumnArchiveSubmitted(
    ColumnArchiveSubmitted event,
    Emitter<ColumnState> emit,
  ) async {
    final current = state;
    if (current is! ColumnLoaded) return;
    final column = current.columns
        .where((column) => column.id == event.columnId)
        .firstOrNull;
    if (column == null || column.isArchived == event.isArchived) return;
    try {
      await repository.setColumnArchived(column.id, event.isArchived);
      final latest = state;
      if (emit.isDone || latest is! ColumnLoaded) return;
      _loadVersion++;
      emit(
        ColumnLoaded([
          for (final value in latest.columns)
            value.id == column.id
                ? value.copyWith(isArchived: event.isArchived)
                : value,
        ]),
      );
      add(ColumnFetchRequested(column.boardId, silent: true));
    } on Failure catch (failure) {
      if (!emit.isDone) {
        emit(
          ColumnFailureState(
            failure.message,
            accessDenied: failure is PermissionFailure,
          ),
        );
      }
    } catch (_) {
      if (!emit.isDone) {
        emit(
          const ColumnFailureState(
            'Không thể thay đổi trạng thái lưu trữ cột.',
          ),
        );
      }
    }
  }

  ColumnLoaded _applyMove(
    ColumnLoaded current,
    ColumnMoved event,
    List<PositionAssignment> plan,
  ) {
    final positions = {
      for (final assignment in plan) assignment.id: assignment.position,
    };
    final updated =
        current.columns
            .map(
              (row) => positions.containsKey(row.id)
                  ? row.copyWith(position: positions[row.id])
                  : row,
            )
            .toList()
          ..sort(
            (a, b) => a.position != b.position
                ? a.position.compareTo(b.position)
                : a.id.compareTo(b.id),
          );
    return ColumnLoaded(updated);
  }

  Future<void> _onColumnMoved(
    ColumnMoved event,
    Emitter<ColumnState> emit,
  ) async {
    final version = ++_loadVersion;
    final current = state;
    if (current is! ColumnLoaded) return;
    final plan = event.targetIndex == null
        ? [PositionAssignment(event.columnId, event.newPosition!)]
        : FractionalIndexing.planInsertion(
            current.activeColumns
                .map((row) => PositionAssignment(row.id, row.position))
                .toList(),
            movedId: event.columnId,
            index: event.targetIndex!,
          );
    emit(_applyMove(current, event, plan));
    try {
      if (event.targetIndex == null) {
        await repository.updateColumnPosition(
          columnId: event.columnId,
          newPosition: event.newPosition!,
        );
      } else {
        final committed = await repository.moveColumnAtIndex(
          boardId: event.boardId,
          columnId: event.columnId,
          index: event.targetIndex!,
        );
        if (emit.isDone || version != _loadVersion) return;
        final latest = state;
        if (latest is ColumnLoaded) emit(_applyMove(latest, event, committed));
      }
    } catch (_) {
      if (emit.isDone || version != _loadVersion) return;
      emit(
        const ColumnFailureState(
          'Lỗi khi cập nhật vị trí cột. Đang hoàn tác...',
        ),
      );
      if (!isClosed) add(ColumnFetchRequested(event.boardId));
    }
  }
}

import 'dart:async';

import '../../../../core/database/app_database.dart';
import '../../../../core/services/offline_sync_events.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/errors/failures.dart';
import '../../domain/entities/board_label.dart';
import '../../domain/repositories/label_repository.dart';
import 'label_event.dart';
import 'label_state.dart';

// BLoC quản lý trạng thái Nhãn phân loại cấp Bảng và Thao tác trên Thẻ
class LabelBloc extends Bloc<LabelEvent, LabelState> {
  final LabelRepository repository;
  StreamSubscription<String?>? _syncSubscription;
  String? _boardId;
  final _account = AppDatabase.instance.accountId;
  int _loadVersion = 0;

  LabelBloc({required this.repository}) : super(LabelInitial()) {
    on<LabelsRequested>(_onLabelsRequested);
    on<LabelCreateSubmitted>(_onLabelCreateSubmitted);
    on<LabelUpdateSubmitted>(_onLabelUpdateSubmitted);
    on<LabelDeleteSubmitted>(_onLabelDeleteSubmitted);
    on<LabelAssignSubmitted>(_onLabelAssignSubmitted);
    on<LabelRemoveSubmitted>(_onLabelRemoveSubmitted);
    _syncSubscription = OfflineSyncEvents.completions.stream.listen((id) {
      if (!isClosed &&
          id == _account &&
          id == AppDatabase.instance.accountId &&
          _boardId != null) {
        add(LabelsRequested(boardId: _boardId!, silent: true));
      }
    });
  }

  @override
  Future<void> close() async {
    await _syncSubscription?.cancel();
    return super.close();
  }

  Future<void> _onLabelsRequested(
    LabelsRequested event,
    Emitter<LabelState> emit,
  ) async {
    if (_account != AppDatabase.instance.accountId) {
      emit(const LabelInitial());
      return;
    }
    final sameBoard = _boardId == event.boardId;
    final current = state;
    var visible = sameBoard
        ? switch (current) {
            LabelLoaded(:final labels) => labels,
            LabelFailureState(:final previousLabels) => previousLabels,
            _ => const <BoardLabel>[],
          }
        : const <BoardLabel>[];
    _boardId = event.boardId;
    final version = ++_loadVersion;
    bool isCurrent() =>
        !emit.isDone &&
        version == _loadVersion &&
        _account == AppDatabase.instance.accountId;
    if (!sameBoard || (!event.silent && visible.isEmpty)) {
      emit(const LabelLoading());
    }
    try {
      List<BoardLabel>? cached;
      try {
        cached = await repository.readCachedBoardLabels(event.boardId);
      } catch (_) {
        // Nếu không đọc được SQLite, vẫn thử luồng tải hiện hành.
      }
      if (!isCurrent()) return;
      if (cached != null && (cached.isNotEmpty || visible.isNotEmpty)) {
        visible = cached;
        emit(LabelLoaded(labels: visible));
      }
      final labels = await repository.fetchBoardLabels(event.boardId);
      if (!isCurrent()) return;
      emit(LabelLoaded(labels: labels));
    } on Failure catch (failure) {
      if (!isCurrent() || (event.silent && failure is! PermissionFailure)) {
        return;
      }
      emit(
        LabelFailureState(
          message: failure.message,
          previousLabels: failure is PermissionFailure ? const [] : visible,
        ),
      );
    } catch (_) {
      if (!isCurrent() || event.silent) return;
      emit(
        LabelFailureState(
          message: 'Lỗi kết nối khi tải danh sách nhãn phân loại.',
          previousLabels: visible,
        ),
      );
    }
  }

  Future<void> _onLabelCreateSubmitted(
    LabelCreateSubmitted event,
    Emitter<LabelState> emit,
  ) async {
    try {
      await repository.createLabel(
        boardId: event.boardId,
        name: event.name,
        colorHex: event.colorHex,
      );
      add(LabelsRequested(boardId: event.boardId));
    } on Failure catch (failure) {
      emit(
        LabelFailureState(
          message: failure.message,
          previousLabels: state is LabelLoaded
              ? (state as LabelLoaded).labels
              : const [],
        ),
      );
    } catch (_) {
      emit(
        LabelFailureState(
          message: 'Lỗi khi tạo nhãn phân loại mới.',
          previousLabels: state is LabelLoaded
              ? (state as LabelLoaded).labels
              : const [],
        ),
      );
    }
  }

  Future<void> _onLabelUpdateSubmitted(
    LabelUpdateSubmitted event,
    Emitter<LabelState> emit,
  ) async {
    try {
      await repository.updateLabel(
        labelId: event.labelId,
        name: event.name,
        colorHex: event.colorHex,
      );
      add(LabelsRequested(boardId: event.boardId));
    } on Failure catch (failure) {
      emit(
        LabelFailureState(
          message: failure.message,
          previousLabels: state is LabelLoaded
              ? (state as LabelLoaded).labels
              : const [],
        ),
      );
    } catch (_) {
      emit(
        LabelFailureState(
          message: 'Lỗi khi cập nhật thông tin nhãn.',
          previousLabels: state is LabelLoaded
              ? (state as LabelLoaded).labels
              : const [],
        ),
      );
    }
  }

  Future<void> _onLabelDeleteSubmitted(
    LabelDeleteSubmitted event,
    Emitter<LabelState> emit,
  ) async {
    try {
      await repository.deleteLabel(event.labelId);
      add(LabelsRequested(boardId: event.boardId));
    } on Failure catch (failure) {
      emit(
        LabelFailureState(
          message: failure.message,
          previousLabels: state is LabelLoaded
              ? (state as LabelLoaded).labels
              : const [],
        ),
      );
    } catch (_) {
      emit(
        LabelFailureState(
          message: 'Lỗi khi xóa nhãn phân loại.',
          previousLabels: state is LabelLoaded
              ? (state as LabelLoaded).labels
              : const [],
        ),
      );
    }
  }

  Future<void> _onLabelAssignSubmitted(
    LabelAssignSubmitted event,
    Emitter<LabelState> emit,
  ) async {
    try {
      await repository.assignLabelToCard(
        cardId: event.cardId,
        labelId: event.labelId,
      );
    } on Failure catch (failure) {
      final prev = state is LabelLoaded
          ? (state as LabelLoaded).labels
          : (state is LabelFailureState
                ? (state as LabelFailureState).previousLabels
                : const <BoardLabel>[]);
      emit(LabelFailureState(message: failure.message, previousLabels: prev));
    } catch (_) {
      final prev = state is LabelLoaded
          ? (state as LabelLoaded).labels
          : (state is LabelFailureState
                ? (state as LabelFailureState).previousLabels
                : const <BoardLabel>[]);
      emit(
        LabelFailureState(
          message: 'Lỗi khi gán nhãn vào thẻ công việc.',
          previousLabels: prev,
        ),
      );
    }
  }

  Future<void> _onLabelRemoveSubmitted(
    LabelRemoveSubmitted event,
    Emitter<LabelState> emit,
  ) async {
    try {
      await repository.removeLabelFromCard(
        cardId: event.cardId,
        labelId: event.labelId,
      );
    } on Failure catch (failure) {
      final prev = state is LabelLoaded
          ? (state as LabelLoaded).labels
          : (state is LabelFailureState
                ? (state as LabelFailureState).previousLabels
                : const <BoardLabel>[]);
      emit(LabelFailureState(message: failure.message, previousLabels: prev));
    } catch (_) {
      final prev = state is LabelLoaded
          ? (state as LabelLoaded).labels
          : (state is LabelFailureState
                ? (state as LabelFailureState).previousLabels
                : const <BoardLabel>[]);
      emit(
        LabelFailureState(
          message: 'Lỗi khi gỡ nhãn khỏi thẻ công việc.',
          previousLabels: prev,
        ),
      );
    }
  }
}

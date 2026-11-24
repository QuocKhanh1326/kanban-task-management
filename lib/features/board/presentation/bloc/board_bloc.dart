import 'dart:async';

import '../../../../core/database/app_database.dart';
import '../../../../core/services/offline_sync_events.dart';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/foundation.dart';

import '../../../../core/errors/failures.dart';
import '../../domain/entities/board.dart';
import '../../domain/repositories/board_repository.dart';
import 'board_event.dart';
import 'board_state.dart';

// Quản lý danh sách và các thao tác trên bảng Kanban.
class BoardBloc extends Bloc<BoardEvent, BoardState> {
  final BoardRepository repository;
  StreamSubscription<String?>? _syncSubscription;
  String? _account;
  int _loadVersion = 0;

  BoardBloc({required this.repository}) : super(const BoardInitial()) {
    on<BoardFetchListRequested>(_onBoardFetchListRequested);
    on<BoardCreateSubmitted>(_onBoardCreateSubmitted);
    on<BoardUpdateSubmitted>(
      _onBoardUpdateSubmitted,
      transformer: (events, mapper) => events.asyncExpand(mapper),
    );
    on<BoardArchiveSubmitted>(
      _onBoardArchiveSubmitted,
      transformer: (events, mapper) => events.asyncExpand(mapper),
    );
    on<BoardDeleteRequested>(_onBoardDeleteRequested);
    on<BoardStarToggled>(
      _onStarToggled,
      transformer: (events, mapper) => events.asyncExpand(mapper),
    );
    _syncSubscription = OfflineSyncEvents.completions.stream.listen((id) {
      if (!isClosed && id == _account && id == AppDatabase.instance.accountId) {
        add(const BoardFetchListRequested(silent: true));
      }
    });
  }

  Future<void> _onStarToggled(
    BoardStarToggled event,
    Emitter<BoardState> emit,
  ) async {
    final current = state;
    if (current is! BoardLoaded) return;
    final board = current.boards
        .where((board) => board.id == event.boardId)
        .firstOrNull;
    if (board == null) return;
    final account = AppDatabase.instance.accountId;
    _loadVersion++;
    emit(
      BoardLoaded(
        current.boards
            .map(
              (value) => value.id == board.id
                  ? value.copyWith(isStarred: !board.isStarred)
                  : value,
            )
            .toList(),
      ),
    );
    try {
      await repository.setStarred(board.id, !board.isStarred);
    } catch (_) {
      if (emit.isDone ||
          account != AppDatabase.instance.accountId ||
          state is! BoardLoaded) {
        return;
      }
      final latest = state as BoardLoaded;
      emit(
        BoardLoaded(
          latest.boards
              .map(
                (value) => value.id == board.id
                    ? value.copyWith(isStarred: board.isStarred)
                    : value,
              )
              .toList(),
          errorMessage: 'Không thể lưu dấu sao. Vui lòng thử lại.',
        ),
      );
    }
  }

  Future<void> _onBoardFetchListRequested(
    BoardFetchListRequested event,
    Emitter<BoardState> emit,
  ) async {
    _account = AppDatabase.instance.accountId;
    final account = _account;
    final version = ++_loadVersion;
    Stopwatch? timing;
    assert(() {
      timing = Stopwatch()..start();
      return true;
    }());
    if (!event.silent) emit(const BoardLoading());
    try {
      final source = event.localOnly
          ? Stream.fromFuture(repository.readCachedBoards())
          : repository.watchBoards();
      await for (final boards in source) {
        if (emit.isDone ||
            version != _loadVersion ||
            account != AppDatabase.instance.accountId) {
          return;
        }
        emit(BoardLoaded(boards));
        assert(() {
          debugPrint(
            '[Đo tải] Danh sách bảng, cục bộ=${event.localOnly}: ${timing!.elapsedMilliseconds} ms',
          );
          return true;
        }());
      }
    } on Failure catch (failure) {
      if (emit.isDone ||
          version != _loadVersion ||
          account != AppDatabase.instance.accountId) {
        return;
      }
      emit(BoardFailureState(failure.message));
    } catch (_) {
      if (emit.isDone ||
          version != _loadVersion ||
          account != AppDatabase.instance.accountId) {
        return;
      }
      emit(const BoardFailureState('Lỗi kết nối khi tải danh sách bảng.'));
    }
  }

  @override
  Future<void> close() {
    _syncSubscription?.cancel();
    return super.close();
  }

  Future<void> _onBoardCreateSubmitted(
    BoardCreateSubmitted event,
    Emitter<BoardState> emit,
  ) async {
    final account = AppDatabase.instance.accountId;
    final currentBoards = state is BoardLoaded
        ? (state as BoardLoaded).boards
        : <Board>[];

    final hadList = state is BoardLoaded;
    _loadVersion++;
    if (!hadList) emit(const BoardLoading());
    try {
      final newBoard = await repository.createBoard(
        title: event.title,
        description: event.description,
        backgroundColor: event.backgroundColor,
        isPrivate: event.isPrivate,
      );
      if (emit.isDone || account != AppDatabase.instance.accountId) return;

      final latest = state is BoardLoaded
          ? (state as BoardLoaded).boards
          : currentBoards;
      final updatedBoards = [
        newBoard,
        ...latest.where((b) => b.id != newBoard.id),
      ];
      emit(BoardLoaded(updatedBoards, newlyCreatedBoard: newBoard));
    } on Failure catch (failure) {
      if (emit.isDone || account != AppDatabase.instance.accountId) return;
      emit(
        hadList
            ? BoardLoaded(currentBoards, errorMessage: failure.message)
            : BoardFailureState(failure.message),
      );
    } catch (_) {
      if (emit.isDone || account != AppDatabase.instance.accountId) return;
      const message = 'Lỗi khi tạo bảng mới. Vui lòng thử lại.';
      emit(
        hadList
            ? BoardLoaded(currentBoards, errorMessage: message)
            : const BoardFailureState(message),
      );
    }
  }

  Future<void> _onBoardUpdateSubmitted(
    BoardUpdateSubmitted event,
    Emitter<BoardState> emit,
  ) async {
    final current = state;
    if (current is! BoardLoaded) return;
    final account = AppDatabase.instance.accountId;
    final board = current.boards
        .where((value) => value.id == event.board.id)
        .firstOrNull;
    if (board == null || (account != null && board.ownerId != account)) return;
    final edited = event.board;
    if (board.title == edited.title &&
        board.description == edited.description &&
        board.backgroundColor == edited.backgroundColor &&
        board.isPrivate == edited.isPrivate) {
      return;
    }
    String? errorMessage;
    try {
      await repository.updateBoard(edited);
    } on Failure catch (failure) {
      errorMessage = failure.message;
    } catch (_) {
      errorMessage = 'Không thể cập nhật thông tin bảng.';
    }
    if (emit.isDone || account != AppDatabase.instance.accountId) return;
    final latest = state is BoardLoaded ? state as BoardLoaded : current;
    if (errorMessage != null) {
      emit(BoardLoaded(latest.boards, errorMessage: errorMessage));
      return;
    }
    _loadVersion++;
    emit(
      BoardLoaded([
        for (final value in latest.boards)
          if (value.id == edited.id)
            value.copyWith(
              title: edited.title,
              description: edited.description,
              clearDescription: edited.description == null,
              backgroundColor: edited.backgroundColor,
              isPrivate: edited.isPrivate,
              category: value.isPrivate == edited.isPrivate
                  ? value.category
                  : (edited.isPrivate ? 'Personal' : 'Active'),
            )
          else
            value,
      ]),
    );
  }

  Future<void> _onBoardArchiveSubmitted(
    BoardArchiveSubmitted event,
    Emitter<BoardState> emit,
  ) async {
    final current = state;
    if (current is! BoardLoaded) return;
    final account = AppDatabase.instance.accountId;
    final board = current.boards
        .where((board) => board.id == event.boardId)
        .firstOrNull;
    if (board == null || board.isArchived == event.isArchived) return;
    if (account != null && board.ownerId != account) return;
    String? errorMessage;
    try {
      await repository.archiveBoard(event.boardId, event.isArchived);
    } on Failure catch (failure) {
      errorMessage = failure.message;
    } catch (_) {
      errorMessage = 'Không thể thay đổi trạng thái lưu trữ bảng.';
    }
    if (emit.isDone || account != AppDatabase.instance.accountId) return;
    final latest = state is BoardLoaded ? state as BoardLoaded : current;
    if (errorMessage != null) {
      emit(BoardLoaded(latest.boards, errorMessage: errorMessage));
      return;
    }
    _loadVersion++;
    emit(
      BoardLoaded([
        for (final value in latest.boards)
          if (value.id == event.boardId)
            value.copyWith(isArchived: event.isArchived)
          else
            value,
      ]),
    );
  }

  Future<void> _onBoardDeleteRequested(
    BoardDeleteRequested event,
    Emitter<BoardState> emit,
  ) async {
    final account = AppDatabase.instance.accountId;
    _loadVersion++;
    final currentBoards = state is BoardLoaded
        ? (state as BoardLoaded).boards
        : <Board>[];

    try {
      await repository.deleteBoard(event.boardId);
      if (emit.isDone || account != AppDatabase.instance.accountId) return;
      _loadVersion++;
      final latest = state is BoardLoaded
          ? (state as BoardLoaded).boards
          : currentBoards;
      final deleted =
          latest.where((b) => b.id == event.boardId).firstOrNull ??
          currentBoards.where((b) => b.id == event.boardId).firstOrNull;
      final updatedBoards = latest.where((b) => b.id != event.boardId).toList();
      emit(BoardLoaded(updatedBoards, deletedBoard: deleted));
    } on Failure catch (failure) {
      if (emit.isDone || account != AppDatabase.instance.accountId) return;
      final latest = state is BoardLoaded
          ? (state as BoardLoaded).boards
          : currentBoards;
      emit(BoardLoaded(latest, errorMessage: failure.message));
    } catch (_) {
      if (emit.isDone || account != AppDatabase.instance.accountId) return;
      final latest = state is BoardLoaded
          ? (state as BoardLoaded).boards
          : currentBoards;
      emit(
        BoardLoaded(
          latest,
          errorMessage: 'Lỗi khi xóa bảng. Vui lòng thử lại.',
        ),
      );
    }
  }
}

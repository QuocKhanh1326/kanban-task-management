import '../../domain/ordering/fractional_indexing.dart';
import '../../domain/entities/kanban_card.dart';

import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/errors/failures.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/services/offline_sync_events.dart';
import '../../domain/repositories/card_repository.dart';
import 'card_event.dart';
import 'card_state.dart';

// BLoC quản lý danh sách thẻ, tạo thẻ nhanh, cơ chế kéo thả Optimistic UI và Realtime WebSocket
class CardBloc extends Bloc<CardEvent, CardState> {
  final CardRepository repository;

  bool _isDragging = false;
  bool _hasPendingSync = false;
  String? _pendingBoardId;
  String? _boardId;
  int _loadVersion = 0;
  StreamSubscription<String?>? _syncSubscription;

  bool get isDragging => _isDragging;
  bool get hasPendingSync => _hasPendingSync;

  CardBloc({
    required this.repository,
    List<KanbanCard>? initialCards,
  }) : super(
         initialCards != null && initialCards.isNotEmpty
             ? CardLoaded(initialCards)
             : const CardInitial(),
       ) {
    on<CardsFetchRequested>(_onCardsFetchRequested);
    on<CardQuickCreated>(_onCardQuickCreated);
    on<CardMoved>(_onCardMoved);
    on<CardUpdated>(_onCardUpdated);
    on<CardDeleted>(_onCardDeleted);
    on<CardDragStateChanged>(_onCardDragStateChanged);
    final account = AppDatabase.instance.accountId;
    _syncSubscription = OfflineSyncEvents.completions.stream.listen((id) {
      if (!isClosed &&
          id == account &&
          id == AppDatabase.instance.accountId &&
          _boardId != null) {
        add(CardsFetchRequested(_boardId!, silent: true));
      }
    });
  }

  Future<void> _onCardsFetchRequested(
    CardsFetchRequested event,
    Emitter<CardState> emit,
  ) async {
    _boardId = event.boardId;
    // Nếu người dùng đang giữ tay kéo thẻ và nhận yêu cầu silent refresh từ Realtime, hoãn lại
    if (event.silent && _isDragging) {
      _hasPendingSync = true;
      _pendingBoardId = event.boardId;
      return;
    }

    final version = ++_loadVersion;
    if (!event.silent && state is! CardLoaded) {
      emit(const CardLoading());
    }
    try {
      await for (final cards in repository.watchCards(event.boardId)) {
        if (emit.isDone || version != _loadVersion) return;
        if (_isDragging) {
          _hasPendingSync = true;
          _pendingBoardId = event.boardId;
          continue;
        }
        emit(CardLoaded(cards));
      }
    } on Failure catch (failure) {
      if (!emit.isDone &&
          (!event.silent || failure is PermissionFailure) &&
          version == _loadVersion) {
        emit(
          CardFailureState(
            failure.message,
            accessDenied: failure is PermissionFailure,
          ),
        );
      }
    } catch (_) {
      if (!event.silent && version == _loadVersion) {
        emit(
          const CardFailureState(
            'Lỗi kết nối khi tải danh sách thẻ công việc.',
          ),
        );
      }
    }
  }

  void _onCardDragStateChanged(
    CardDragStateChanged event,
    Emitter<CardState> emit,
  ) {
    _isDragging = event.isDragging;
    // Khi người dùng thả tay và có yêu cầu đồng bộ bị hoãn, thực hiện tải bù ngay lập tức
    if (!_isDragging && _hasPendingSync && _pendingBoardId != null) {
      final boardId = _pendingBoardId!;
      _hasPendingSync = false;
      _pendingBoardId = null;
      add(CardsFetchRequested(boardId, silent: true));
    }
  }

  @override
  Future<void> close() async {
    await _syncSubscription?.cancel();
    return super.close();
  }

  Future<void> _onCardQuickCreated(
    CardQuickCreated event,
    Emitter<CardState> emit,
  ) async {
    try {
      await repository.createCard(
        boardId: event.boardId,
        columnId: event.columnId,
        title: event.title,
        position: event.position,
      );
      add(CardsFetchRequested(event.boardId));
    } on Failure catch (failure) {
      emit(CardFailureState(failure.message));
    } catch (_) {
      emit(const CardFailureState('Lỗi khi tạo thẻ mới.'));
    }
  }

  CardLoaded _applyMove(
    CardLoaded current,
    CardMoved event,
    List<PositionAssignment> plan,
  ) {
    final positions = {
      for (final assignment in plan) assignment.id: assignment.position,
    };
    final updated =
        current.cards
            .map(
              (row) => positions.containsKey(row.id)
                  ? row.copyWith(
                      position: positions[row.id],
                      columnId: row.id == event.cardId
                          ? event.targetColumnId
                          : row.columnId,
                    )
                  : row,
            )
            .toList()
          ..sort(
            (a, b) => a.position != b.position
                ? a.position.compareTo(b.position)
                : a.id.compareTo(b.id),
          );
    return CardLoaded(updated);
  }

  Future<void> _onCardMoved(CardMoved event, Emitter<CardState> emit) async {
    final version = ++_loadVersion;
    final current = state;
    if (current is! CardLoaded) return;
    final plan = event.targetIndex == null
        ? [PositionAssignment(event.cardId, event.newPosition!)]
        : FractionalIndexing.planInsertion(
            current.cards
                .where((card) => card.columnId == event.targetColumnId)
                .map((row) => PositionAssignment(row.id, row.position))
                .toList(),
            movedId: event.cardId,
            index: event.targetIndex!,
          );
    emit(_applyMove(current, event, plan));
    try {
      if (event.targetIndex == null) {
        await repository.updateCardPosition(
          cardId: event.cardId,
          targetColumnId: event.targetColumnId,
          newPosition: event.newPosition!,
        );
      } else {
        final committed = await repository.moveCardAtIndex(
          boardId: event.boardId,
          cardId: event.cardId,
          targetColumnId: event.targetColumnId,
          index: event.targetIndex!,
        );
        if (emit.isDone || version != _loadVersion) return;
        if (_isDragging) {
          _hasPendingSync = true;
          _pendingBoardId = event.boardId;
          return;
        }
        final latest = state;
        if (latest is CardLoaded) emit(_applyMove(latest, event, committed));
      }
    } catch (_) {
      if (emit.isDone || version != _loadVersion) return;
      emit(const CardFailureState('Lỗi cập nhật vị trí thẻ. Đang hoàn tác...'));
      if (!isClosed) add(CardsFetchRequested(event.boardId));
    }
  }

  Future<void> _onCardUpdated(
    CardUpdated event,
    Emitter<CardState> emit,
  ) async {
    if (event.base != null && event.card == event.base) return;
    final currentState = state;
    _loadVersion++;
    if (currentState is CardLoaded) {
      // 1. Optimistic UI Update: Cập nhật thông tin thẻ trong danh sách nội bộ tức thì
      final updatedCards = currentState.cards.map((c) {
        if (c.id == event.card.id) {
          return event.base == null
              ? event.card
              : c.applyEdits(event.card, base: event.base!);
        }
        return c;
      }).toList();
      emit(CardLoaded(updatedCards));

      // 2. Gửi request cập nhật lên cơ sở dữ liệu Supabase
      try {
        if (event.base == null) {
          await repository.updateCard(event.card);
        } else {
          await repository.updateCard(event.card, base: event.base);
        }
      } catch (_) {
        if (emit.isDone) return;
        emit(
          const CardFailureState(
            'Lỗi khi cập nhật thông tin thẻ. Đang hoàn tác...',
          ),
        );
        if (!isClosed) add(CardsFetchRequested(event.boardId));
      }
    } else {
      try {
        if (event.base == null) {
          await repository.updateCard(event.card);
        } else {
          await repository.updateCard(event.card, base: event.base);
        }
        if (!isClosed) add(CardsFetchRequested(event.boardId));
      } catch (_) {
        if (!emit.isDone) {
          emit(const CardFailureState('Lỗi khi cập nhật thông tin thẻ.'));
        }
      }
    }
  }

  Future<void> _onCardDeleted(
    CardDeleted event,
    Emitter<CardState> emit,
  ) async {
    try {
      await repository.deleteCard(event.cardId);
      if (!isClosed) add(CardsFetchRequested(event.boardId));
    } on Failure catch (failure) {
      if (!emit.isDone) emit(CardFailureState(failure.message));
    } catch (_) {
      if (!emit.isDone) {
        emit(const CardFailureState('Lỗi khi xóa thẻ công việc.'));
      }
    }
  }
}

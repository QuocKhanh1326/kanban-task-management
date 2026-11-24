import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/errors/failures.dart';
import '../../domain/entities/assigned_task.dart';
import '../../domain/repositories/card_repository.dart';
import '../../domain/repositories/my_tasks_repository.dart';

class MyTasksState {
  const MyTasksState({
    this.snapshot = const MyTasksSnapshot(),
    this.loading = false,
    this.refreshing = false,
    this.error,
    this.syncPending = false,
    this.saving = const {},
  });

  final MyTasksSnapshot snapshot;
  final bool loading;
  final bool refreshing;
  final String? error;
  final bool syncPending;
  final Set<String> saving;
}

class MyTasksCubit extends Cubit<MyTasksState> {
  MyTasksCubit({
    required this.repository,
    required this.cards,
    Stream<void>? changes,
  }) : super(const MyTasksState(loading: true)) {
    _subscription = changes?.listen(
      (_) => unawaited(load(localOnly: true, fromSync: true)),
    );
  }

  final MyTasksRepository repository;
  final CardRepository cards;
  StreamSubscription<void>? _subscription;
  int _revision = 0;
  Future<MyTasksSnapshot>? _pendingRefresh;

  Future<MyTasksSnapshot> _refresh() => Future.sync(repository.refresh)
      .then(
        (snapshot) async {
          if (!isClosed && snapshot.isOffline) {
            emit(MyTasksState(snapshot: snapshot, saving: state.saving));
          } else if (!isClosed) {
            await load(localOnly: true, fromSync: true);
          }
          return snapshot;
        },
        onError: (Object error, StackTrace stack) {
          if (!isClosed) _emitFailure(error);
          Error.throwWithStackTrace(error, stack);
        },
      )
      .whenComplete(() => _pendingRefresh = null);

  Future<void> load({bool localOnly = false, bool fromSync = false}) async {
    final revision = ++_revision;
    try {
      final cached = await repository.read();
      if (isClosed || revision != _revision) return;
      final snapshot = MyTasksSnapshot(
        tasks: cached.tasks,
        boards: cached.boards,
        hasSnapshot: cached.hasSnapshot,
        isOffline: localOnly && !fromSync && state.snapshot.isOffline,
      );
      emit(
        MyTasksState(
          snapshot: snapshot,
          syncPending: localOnly && !fromSync && state.syncPending,
          refreshing: !localOnly,
          saving: state.saving,
        ),
      );
      if (localOnly) return;
      // Giới hạn chờ giao diện; worker vẫn đồng bộ và báo kết quả qua luồng chung.
      final latest = await (_pendingRefresh ??= _refresh()).timeout(
        const Duration(seconds: 5),
      );
      if (isClosed || revision != _revision) return;
      emit(MyTasksState(snapshot: latest, saving: state.saving));
    } catch (error) {
      if (isClosed || revision != _revision) return;
      _emitFailure(error);
    }
  }

  void _emitFailure(Object error) {
    emit(
      MyTasksState(
        snapshot: error is AuthFailure
            ? const MyTasksSnapshot()
            : state.snapshot,
        syncPending: error is TimeoutException,
        error: error is TimeoutException
            ? null
            : error is Failure
            ? error.message
            : 'Không thể tải việc được giao. Vui lòng thử lại.',
        saving: state.saving,
      ),
    );
  }

  Future<void> toggle(AssignedTask task) async {
    final id = task.card.id;
    if (state.saving.contains(id)) return;
    emit(
      MyTasksState(
        snapshot: state.snapshot,
        syncPending: state.syncPending,
        saving: {...state.saving, id},
      ),
    );
    String? error;
    try {
      await cards.updateCard(
        task.card.copyWith(isCompleted: !task.card.isCompleted),
        base: task.card,
      );
      await load(localOnly: true);
    } catch (failure) {
      error = failure is Failure
          ? failure.message
          : 'Không thể cập nhật trạng thái công việc.';
    }
    if (isClosed) return;
    emit(
      MyTasksState(
        snapshot: state.snapshot,
        syncPending: state.syncPending,
        error: error,
        saving: {...state.saving}..remove(id),
      ),
    );
  }

  @override
  Future<void> close() async {
    _revision++;
    await _subscription?.cancel();
    return super.close();
  }
}

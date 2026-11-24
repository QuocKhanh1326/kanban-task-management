import 'dart:async';

import '../../../../core/database/app_database.dart';
import '../../../../core/services/offline_sync_events.dart';
import '../../domain/entities/activity_log.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/errors/failures.dart';
import '../../domain/repositories/comment_repository.dart';
import 'comment_event.dart';
import 'comment_state.dart';

// BLoC quản lý hội thoại bình luận, nhật ký hoạt động và đồng bộ Realtime
class CommentBloc extends Bloc<CommentEvent, CommentState> {
  final CommentRepository repository;
  final bool realtimeManagedByApp;
  CommentSubscription? _realtimeChannel;
  int _realtimeVersion = 0;
  Future<void> _retiring = Future<void>.value();
  String? _currentCardId;
  int _loadVersion = 0;
  StreamSubscription<String?>? _syncSubscription;

  CommentBloc({required this.repository, this.realtimeManagedByApp = false})
    : super(const CommentInitial()) {
    on<CommentsLoadRequested>(_onCommentsLoadRequested);
    on<CommentAddSubmitted>(_onCommentAddSubmitted);
    on<CommentUpdateSubmitted>(_onCommentUpdateSubmitted);
    on<CommentDeleteSubmitted>(_onCommentDeleteSubmitted);
    on<ToggleActivityLogsVisibility>(_onToggleActivityLogsVisibility);
    on<CommentRealtimeReceived>(_onCommentRealtimeReceived);
    on<CommentRealtimeDeleted>(_onCommentRealtimeDeleted);
    on<ActivityLogRealtimeReceived>(_onActivityLogRealtimeReceived);
    on<CommentSubscribeRequested>(_onCommentSubscribeRequested);
    on<CommentUnsubscribeRequested>(_onCommentUnsubscribeRequested);
    final account = AppDatabase.instance.accountId;
    _syncSubscription = OfflineSyncEvents.completions.stream.listen((id) {
      if (!isClosed &&
          id == account &&
          id == AppDatabase.instance.accountId &&
          _currentCardId != null) {
        add(CommentsLoadRequested(_currentCardId!, silent: true));
      }
    });
  }

  Future<void> _onCommentsLoadRequested(
    CommentsLoadRequested event,
    Emitter<CommentState> emit,
  ) async {
    final version = ++_loadVersion;
    if (!event.silent) emit(const CommentLoading());
    try {
      final commentsStream = repository.watchComments(event.cardId);
      var logs = <ActivityLog>[];
      final logsReady = repository.getActivityLogs(event.cardId).then((value) {
        logs = value;
      }, onError: (Object _) {});
      unawaited(_subscribeRealtime(event.cardId).catchError((Object _) {}));
      await for (final comments in commentsStream) {
        if (emit.isDone || version != _loadVersion) return;
        emit(
          CommentLoaded(
            comments: comments,
            activityLogs: logs,
            showActivityLogs: true,
          ),
        );
      }
      await logsReady;
      if (emit.isDone || version != _loadVersion) return;
      final current = state;
      if (current is CommentLoaded && !listEquals(current.activityLogs, logs)) {
        emit(current.copyWith(activityLogs: logs));
      }
    } on Failure catch (failure) {
      if (emit.isDone || version != _loadVersion) return;
      emit(CommentFailureState(failure.message));
    } catch (_) {
      if (emit.isDone || version != _loadVersion) return;
      emit(
        const CommentFailureState('Lỗi kết nối khi tải danh sách bình luận.'),
      );
    }
  }

  Future<void> _onCommentAddSubmitted(
    CommentAddSubmitted event,
    Emitter<CommentState> emit,
  ) async {
    _loadVersion++;
    final currentState = state;
    if (currentState is CommentLoaded) {
      emit(currentState.copyWith(isSubmitting: true));
      try {
        final newComment = await repository.addComment(
          event.cardId,
          event.content,
        );

        if (emit.isDone || state is! CommentLoaded) return;
        final latest = state as CommentLoaded;
        // Chống trùng lặp bình luận theo mã định danh
        final exists = latest.comments.any((c) => c.id == newComment.id);
        final updatedComments = exists
            ? latest.comments
            : [...latest.comments, newComment];

        emit(latest.copyWith(comments: updatedComments, isSubmitting: false));
      } catch (error) {
        _emitMutationFailure(
          emit,
          error,
          'Không thể gửi bình luận. Vui lòng thử lại.',
        );
      }
    }
  }

  Future<void> _onCommentUpdateSubmitted(
    CommentUpdateSubmitted event,
    Emitter<CommentState> emit,
  ) async {
    _loadVersion++;
    final currentState = state;
    if (currentState is CommentLoaded) {
      try {
        final updatedComment = await repository.updateComment(
          event.commentId,
          event.content,
        );
        if (emit.isDone || state is! CommentLoaded) return;
        final latest = state as CommentLoaded;
        final updatedComments = latest.comments.map((c) {
          return c.id == updatedComment.id ? updatedComment : c;
        }).toList();
        emit(latest.copyWith(comments: updatedComments));
      } catch (error) {
        _emitMutationFailure(
          emit,
          error,
          'Không thể cập nhật bình luận. Vui lòng thử lại.',
        );
      }
    }
  }

  Future<void> _onCommentDeleteSubmitted(
    CommentDeleteSubmitted event,
    Emitter<CommentState> emit,
  ) async {
    _loadVersion++;
    final currentState = state;
    if (currentState is CommentLoaded) {
      try {
        await repository.deleteComment(event.commentId);
        if (emit.isDone || state is! CommentLoaded) return;
        final latest = state as CommentLoaded;
        final updatedComments = latest.comments
            .where((c) => c.id != event.commentId)
            .toList();
        emit(latest.copyWith(comments: updatedComments));
      } catch (error) {
        _emitMutationFailure(
          emit,
          error,
          'Không thể xóa bình luận. Vui lòng thử lại.',
        );
      }
    }
  }

  void _emitMutationFailure(
    Emitter<CommentState> emit,
    Object error,
    String message,
  ) {
    if (emit.isDone || state is! CommentLoaded) return;
    emit(
      (state as CommentLoaded).copyWith(
        isSubmitting: false,
        errorMessage: error is Failure ? error.message : message,
      ),
    );
  }

  void _onToggleActivityLogsVisibility(
    ToggleActivityLogsVisibility event,
    Emitter<CommentState> emit,
  ) {
    final currentState = state;
    if (currentState is CommentLoaded) {
      emit(
        currentState.copyWith(showActivityLogs: !currentState.showActivityLogs),
      );
    }
  }

  void _onCommentRealtimeReceived(
    CommentRealtimeReceived event,
    Emitter<CommentState> emit,
  ) {
    _loadVersion++;
    final currentState = state;
    if (currentState is CommentLoaded) {
      final index = currentState.comments.indexWhere(
        (c) => c.id == event.comment.id,
      );
      if (index == -1) {
        final updated = [...currentState.comments, event.comment]
          ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
        emit(currentState.copyWith(comments: updated));
      } else if (currentState.comments[index].content !=
          event.comment.content) {
        final updated = [...currentState.comments];
        updated[index] = event.comment;
        emit(currentState.copyWith(comments: updated));
      }
    }
  }

  void _onCommentRealtimeDeleted(
    CommentRealtimeDeleted event,
    Emitter<CommentState> emit,
  ) {
    _loadVersion++;
    final currentState = state;
    if (currentState is CommentLoaded) {
      final updated = currentState.comments
          .where((c) => c.id != event.commentId)
          .toList();
      emit(currentState.copyWith(comments: updated));
    }
  }

  void _onActivityLogRealtimeReceived(
    ActivityLogRealtimeReceived event,
    Emitter<CommentState> emit,
  ) {
    final currentState = state;
    if (currentState is CommentLoaded) {
      // Chống trùng lặp nhật ký hoạt động theo id
      final exists = currentState.activityLogs.any((a) => a.id == event.log.id);
      if (!exists) {
        final updated = [...currentState.activityLogs, event.log]
          ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
        emit(currentState.copyWith(activityLogs: updated));
      }
    }
  }

  Future<void> _onCommentSubscribeRequested(
    CommentSubscribeRequested event,
    Emitter<CommentState> emit,
  ) => _subscribeRealtime(event.cardId);
  Future<void> _onCommentUnsubscribeRequested(
    CommentUnsubscribeRequested event,
    Emitter<CommentState> emit,
  ) => _unsubscribeRealtime();
  Future<void> _subscribeRealtime(String cardId) async {
    if (_currentCardId == cardId && _realtimeChannel != null) return;
    final version = ++_realtimeVersion;
    final previous = _realtimeChannel;
    _realtimeChannel = null;
    _currentCardId = cardId;
    if (previous != null) {
      _retiring = _retiring.then(
        (_) => repository.unsubscribeCardChannel(previous),
      );
    }
    await _retiring;
    if (isClosed || version != _realtimeVersion || realtimeManagedByApp) return;
    bool active() =>
        !isClosed && version == _realtimeVersion && _currentCardId == cardId;
    _realtimeChannel = repository.subscribeCardRealtime(
      cardId: cardId,
      onCommentInserted: (comment) {
        if (active()) add(CommentRealtimeReceived(comment));
      },
      onCommentDeleted: (id) {
        if (active()) add(CommentRealtimeDeleted(id));
      },
      onActivityLogInserted: (log) {
        if (active()) add(ActivityLogRealtimeReceived(log));
      },
    );
  }

  Future<void> _unsubscribeRealtime() async {
    _realtimeVersion++;
    final previous = _realtimeChannel;
    _realtimeChannel = null;
    _currentCardId = null;
    if (previous != null) {
      _retiring = _retiring.then(
        (_) => repository.unsubscribeCardChannel(previous),
      );
    }
    await _retiring;
  }

  @override
  Future<void> close() async {
    await _unsubscribeRealtime();
    await _syncSubscription?.cancel();
    return super.close();
  }
}

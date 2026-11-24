import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:taks_management_kanban/core/errors/failures.dart';
import 'package:taks_management_kanban/features/comment/presentation/bloc/comment_bloc.dart';
import 'package:taks_management_kanban/features/comment/presentation/bloc/comment_event.dart';
import 'package:taks_management_kanban/features/comment/presentation/bloc/comment_state.dart';
import 'package:taks_management_kanban/features/comment/domain/entities/comment.dart';
import 'package:taks_management_kanban/features/comment/domain/repositories/comment_repository.dart';

class _Repository extends Mock implements CommentRepository {}

void main() {
  setUpAll(() => registerFallbackValue(CommentSubscription(() async {})));
  test('Nhật ký chậm không chặn bình luận cache', () async {
    final repo = _Repository();
    final logs = Completer<List<Never>>();
    when(() => repo.watchComments('A')).thenAnswer(
      (_) => Stream.value([
        Comment(
          id: 'c',
          cardId: 'A',
          userId: 'u',
          content: 'Cache',
          createdAt: DateTime.utc(2026),
        ),
      ]),
    );
    when(() => repo.getActivityLogs('A')).thenAnswer((_) => logs.future);
    final bloc = CommentBloc(repository: repo);
    bloc.add(const CommentsLoadRequested('A'));
    await pumpEventQueue();
    expect((bloc.state as CommentLoaded).comments.single.content, 'Cache');
    logs.complete([]);
    await pumpEventQueue();
    await bloc.close();
  });
  test('Các lần đổi thẻ liên tiếp chờ lượt hủy nguồn đang chạy', () async {
    final repo = _Repository();
    final gate = Completer<void>();
    final opened = <String>[];
    when(
      () => repo.subscribeCardRealtime(
        cardId: any(named: 'cardId'),
        onCommentInserted: any(named: 'onCommentInserted'),
        onCommentDeleted: any(named: 'onCommentDeleted'),
        onActivityLogInserted: any(named: 'onActivityLogInserted'),
      ),
    ).thenAnswer((i) {
      opened.add(i.namedArguments[#cardId] as String);
      return CommentSubscription(() async {});
    });
    when(() => repo.unsubscribeCardChannel(any()))
        .thenAnswer((_) => gate.future);
    when(() => repo.getActivityLogs('C')).thenAnswer((_) async => []);
    when(() => repo.watchComments('C')).thenAnswer((_) => Stream.value([]));
    final bloc = CommentBloc(repository: repo);
    bloc.add(const CommentSubscribeRequested('A'));
    await pumpEventQueue();
    bloc.add(const CommentSubscribeRequested('B'));
    await pumpEventQueue();
    bloc.add(const CommentsLoadRequested('C'));
    await pumpEventQueue();
    expect(opened, ['A']);
    expect(bloc.state, isA<CommentLoaded>());
    gate.complete();
    await pumpEventQueue();
    expect(opened, ['A', 'C']);
    await bloc.close();
  });
  test('Đổi A–B–A bỏ callback cũ, hủy nguồn trước khi đăng ký và close chờ hoàn tất', () async {
    final repo = _Repository();
    final callbacks = <void Function(Comment)>[];
    final lifecycle = <String>[];
    Completer<void>? closing;
    when(() => repo.getActivityLogs(any())).thenAnswer((_) async => []);
    when(() => repo.watchComments(any())).thenAnswer(
      (i) => Stream.value([
        Comment(
          id: 'base_${i.positionalArguments.first}',
          cardId: i.positionalArguments.first,
          userId: 'u',
          content: 'Cũ',
          createdAt: DateTime.utc(2026),
        ),
      ]),
    );
    when(
      () => repo.subscribeCardRealtime(
        cardId: any(named: 'cardId'),
        onCommentInserted: any(named: 'onCommentInserted'),
        onCommentDeleted: any(named: 'onCommentDeleted'),
        onActivityLogInserted: any(named: 'onActivityLogInserted'),
      ),
    ).thenAnswer((i) {
      final id = i.namedArguments[#cardId];
      lifecycle.add('mở $id');
      callbacks.add(
        i.namedArguments[#onCommentInserted] as void Function(Comment),
      );
      return CommentSubscription(() async {
        lifecycle.add('đóng $id');
        await closing?.future;
      });
    });
    when(() => repo.unsubscribeCardChannel(any())).thenAnswer(
      (i) => (i.positionalArguments.first as CommentSubscription).cancel(),
    );
    final bloc = CommentBloc(repository: repo);
    for (final id in ['A', 'B', 'A']) {
      bloc.add(CommentsLoadRequested(id));
      await pumpEventQueue();
    }
    expect(lifecycle, ['mở A', 'đóng A', 'mở B', 'đóng B', 'mở A']);
    callbacks.first(
      Comment(
        id: 'old',
        cardId: 'A',
        userId: 'u',
        content: 'Muộn',
        createdAt: DateTime.utc(2026),
      ),
    );
    await pumpEventQueue();
    expect(
      (bloc.state as CommentLoaded).comments.any((c) => c.id == 'old'),
      isFalse,
    );
    callbacks.last(
      Comment(
        id: 'new',
        cardId: 'A',
        userId: 'u',
        content: 'Mới',
        createdAt: DateTime.utc(2026),
      ),
    );
    await pumpEventQueue();
    expect(
      (bloc.state as CommentLoaded).comments.any((c) => c.id == 'new'),
      isTrue,
    );
    closing = Completer<void>();
    var finished = false;
    final done = bloc.close().then((_) {
      finished = true;
    });
    await pumpEventQueue();
    expect(finished, isFalse);
    closing.complete();
    await done;
    expect(finished, isTrue);
  });
  test('Lỗi gửi giữ hội thoại và thông điệp Failure để UI hiển thị', () async {
    final repo = _Repository();
    when(() => repo.addComment('A', 'Mới'))
        .thenThrow(const PermissionFailure('Bạn không có quyền bình luận.'));
    final bloc = CommentBloc(repository: repo);
    bloc.emit(
      CommentLoaded(
        comments: [
          Comment(
            id: 'c',
            cardId: 'A',
            userId: 'u',
            content: 'Cũ',
            createdAt: DateTime.utc(2026),
          ),
        ],
        activityLogs: const [],
      ),
    );
    bloc.add(const CommentAddSubmitted(cardId: 'A', content: 'Mới'));
    await pumpEventQueue();
    final state = bloc.state as CommentLoaded;
    expect(state.comments.single.content, 'Cũ');
    expect(state.errorMessage, 'Bạn không có quyền bình luận.');
    expect(state.isSubmitting, isFalse);
    await bloc.close();
  });
}

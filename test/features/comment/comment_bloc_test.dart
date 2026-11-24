import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:taks_management_kanban/core/errors/failures.dart';
import 'package:taks_management_kanban/features/comment/presentation/bloc/comment_bloc.dart';
import 'package:taks_management_kanban/features/comment/presentation/bloc/comment_event.dart';
import 'package:taks_management_kanban/features/comment/presentation/bloc/comment_state.dart';
import 'package:taks_management_kanban/features/comment/domain/entities/activity_log.dart';
import 'package:taks_management_kanban/features/comment/domain/entities/comment.dart';
import 'package:taks_management_kanban/features/comment/domain/repositories/comment_repository.dart';

class MockCommentRepository extends Mock implements CommentRepository {
  @override
  Stream<List<Comment>> watchComments(String cardId) =>
      Stream.fromFuture(getComments(cardId));
}

class MockCommentSubscription extends Mock implements CommentSubscription {}

class FakeCommentSubscription extends Fake implements CommentSubscription {}

void main() {
  setUpAll(() {
    registerFallbackValue(FakeCommentSubscription());
  });
  late MockCommentRepository mockRepository;
  late MockCommentSubscription mockCommentSubscription;
  late CommentBloc commentBloc;

  final testCreatedAt = DateTime(2026, 10, 11, 10, 0, 0);

  final testComments = [
    Comment(
      id: 'comment-1',
      cardId: 'card-1',
      userId: 'user-1',
      content: 'Chào @Nguyễn Văn A, hãy xem xét thẻ này',
      createdAt: testCreatedAt,
      userName: 'Trần B',
      userAvatar: 'https://avatar.com/b.png',
    ),
    Comment(
      id: 'comment-2',
      cardId: 'card-1',
      userId: 'user-2',
      content: 'Tôi đang tiến hành xử lý',
      createdAt: testCreatedAt.add(const Duration(minutes: 5)),
      userName: 'Nguyễn Văn A',
      userAvatar: 'https://avatar.com/a.png',
    ),
  ];

  final testActivityLogs = [
    ActivityLog(
      id: 'log-1',
      boardId: 'board-1',
      cardId: 'card-1',
      userId: 'user-1',
      actionType: 'CARD_CREATED',
      details: {'title': 'Thẻ kiểm thử'},
      createdAt: testCreatedAt.subtract(const Duration(hours: 1)),
      userName: 'Trần B',
    ),
    ActivityLog(
      id: 'log-2',
      boardId: 'board-1',
      cardId: 'card-1',
      userId: 'user-2',
      actionType: 'CARD_MOVED',
      details: {'from_column': 'Cần làm', 'to_column': 'Đang làm'},
      createdAt: testCreatedAt.subtract(const Duration(minutes: 30)),
      userName: 'Nguyễn Văn A',
    ),
  ];

  setUp(() {
    mockRepository = MockCommentRepository();
    mockCommentSubscription = MockCommentSubscription();
    when(() => mockRepository.unsubscribeCardChannel(any()))
        .thenAnswer((_) async {});
    commentBloc = CommentBloc(repository: mockRepository);
  });

  tearDown(() {
    commentBloc.close();
  });

  test(
    'OFF-04: Hoàn tất gửi không làm mất bình luận Realtime đến trong lúc chờ',
    () async {
      final response = Completer<Comment>();
      when(() => mockRepository.addComment('card-1', 'Mới'))
          .thenAnswer((_) => response.future);
      commentBloc.emit(
        CommentLoaded(comments: [testComments.first], activityLogs: const []),
      );
      commentBloc.add(
        const CommentAddSubmitted(cardId: 'card-1', content: 'Mới'),
      );
      await pumpEventQueue();
      commentBloc.add(CommentRealtimeReceived(testComments.last));
      await pumpEventQueue();
      response.complete(
        Comment(
          id: 'comment-new',
          cardId: 'card-1',
          userId: 'user-1',
          content: 'Mới',
          createdAt: testCreatedAt,
        ),
      );
      await pumpEventQueue();
      final current = commentBloc.state as CommentLoaded;
      expect(
        current.comments.map((c) => c.id),
        containsAll(['comment-1', 'comment-2', 'comment-new']),
      );
    },
  );

  group('TC_COMM_001: Phân hệ Bình luận, Hoạt động & Realtime (CommentBloc)', () {
    final initialLogs = Completer<List<ActivityLog>>();
    blocTest<CommentBloc, CommentState>(
      '1. Tải bình luận và nhật ký hoạt động thành công phát ra [CommentLoading, CommentLoaded]',
      build: () {
        when(() => mockRepository.getComments('card-1'))
            .thenAnswer((_) async => testComments);
        when(() => mockRepository.getActivityLogs('card-1'))
            .thenAnswer((_) => initialLogs.future);
        when(
          () => mockRepository.subscribeCardRealtime(
            cardId: 'card-1',
            onCommentInserted: any(named: 'onCommentInserted'),
            onCommentDeleted: any(named: 'onCommentDeleted'),
            onActivityLogInserted: any(named: 'onActivityLogInserted'),
          ),
        ).thenReturn(mockCommentSubscription);
        return commentBloc;
      },
      act: (bloc) async {
        bloc.add(const CommentsLoadRequested('card-1'));
        await pumpEventQueue();
        initialLogs.complete(testActivityLogs);
      },
      expect: () => [
        const CommentLoading(),
        CommentLoaded(comments: testComments, activityLogs: const []),
        CommentLoaded(
          comments: testComments,
          activityLogs: testActivityLogs,
          showActivityLogs: true,
          isSubmitting: false,
        ),
      ],
      verify: (_) {
        verify(() => mockRepository.getComments('card-1')).called(1);
        verify(() => mockRepository.getActivityLogs('card-1')).called(1);
        verify(
          () => mockRepository.subscribeCardRealtime(
            cardId: 'card-1',
            onCommentInserted: any(named: 'onCommentInserted'),
            onCommentDeleted: any(named: 'onCommentDeleted'),
            onActivityLogInserted: any(named: 'onActivityLogInserted'),
          ),
        ).called(1);
      },
    );

    blocTest<CommentBloc, CommentState>(
      '2. Tải bình luận thất bại phát ra [CommentLoading, CommentFailureState]',
      build: () {
        when(
          () => mockRepository.getComments('card-1'),
        ).thenThrow(const ServerFailure('Không thể tải danh sách bình luận.'));
        return commentBloc;
      },
      act: (bloc) => bloc.add(const CommentsLoadRequested('card-1')),
      expect: () => [
        const CommentLoading(),
        const CommentFailureState('Không thể tải danh sách bình luận.'),
      ],
      verify: (_) {
        verify(() => mockRepository.getComments('card-1')).called(1);
      },
    );

    blocTest<CommentBloc, CommentState>(
      '3. Gửi bình luận mới có chứa @mention thành công và cập nhật danh sách',
      seed: () => CommentLoaded(
        comments: testComments,
        activityLogs: testActivityLogs,
        showActivityLogs: true,
      ),
      build: () {
        final newComment = Comment(
          id: 'comment-3',
          cardId: 'card-1',
          userId: 'user-3',
          content: 'Xin chào @Trần B và @Nguyễn Văn A',
          createdAt: testCreatedAt.add(const Duration(minutes: 10)),
          userName: 'Lê C',
        );
        when(
          () => mockRepository.addComment(
            'card-1',
            'Xin chào @Trần B và @Nguyễn Văn A',
          ),
        ).thenAnswer((_) async => newComment);
        return commentBloc;
      },
      act: (bloc) => bloc.add(
        const CommentAddSubmitted(
          cardId: 'card-1',
          content: 'Xin chào @Trần B và @Nguyễn Văn A',
        ),
      ),
      expect: () => [
        CommentLoaded(
          comments: testComments,
          activityLogs: testActivityLogs,
          showActivityLogs: true,
          isSubmitting: true,
        ),
        CommentLoaded(
          comments: [
            ...testComments,
            Comment(
              id: 'comment-3',
              cardId: 'card-1',
              userId: 'user-3',
              content: 'Xin chào @Trần B và @Nguyễn Văn A',
              createdAt: testCreatedAt.add(const Duration(minutes: 10)),
              userName: 'Lê C',
            ),
          ],
          activityLogs: testActivityLogs,
          showActivityLogs: true,
          isSubmitting: false,
        ),
      ],
      verify: (_) {
        verify(
          () => mockRepository.addComment(
            'card-1',
            'Xin chào @Trần B và @Nguyễn Văn A',
          ),
        ).called(1);
      },
    );

    blocTest<CommentBloc, CommentState>(
      '4. Xóa bình luận thành công và loại bỏ khỏi danh sách',
      seed: () => CommentLoaded(
        comments: testComments,
        activityLogs: testActivityLogs,
        showActivityLogs: true,
      ),
      build: () {
        when(() => mockRepository.deleteComment('comment-1'))
            .thenAnswer((_) async {});
        return commentBloc;
      },
      act: (bloc) => bloc.add(const CommentDeleteSubmitted('comment-1')),
      expect: () => [
        CommentLoaded(
          comments: [testComments[1]],
          activityLogs: testActivityLogs,
          showActivityLogs: true,
        ),
      ],
      verify: (_) {
        verify(() => mockRepository.deleteComment('comment-1')).called(1);
      },
    );

    blocTest<CommentBloc, CommentState>(
      '5. Bật / tắt hiển thị nhật ký hoạt động hệ thống',
      seed: () => CommentLoaded(
        comments: testComments,
        activityLogs: testActivityLogs,
        showActivityLogs: true,
      ),
      build: () => commentBloc,
      act: (bloc) {
        bloc.add(const ToggleActivityLogsVisibility());
        bloc.add(const ToggleActivityLogsVisibility());
      },
      expect: () => [
        CommentLoaded(
          comments: testComments,
          activityLogs: testActivityLogs,
          showActivityLogs: false,
        ),
        CommentLoaded(
          comments: testComments,
          activityLogs: testActivityLogs,
          showActivityLogs: true,
        ),
      ],
    );

    blocTest<CommentBloc, CommentState>(
      '6. Nhận bình luận Realtime chống trùng lặp theo id',
      seed: () => CommentLoaded(
        comments: testComments,
        activityLogs: testActivityLogs,
        showActivityLogs: true,
      ),
      build: () => commentBloc,
      act: (bloc) {
        // Nhận bình luận mới
        final newComment = Comment(
          id: 'comment-new',
          cardId: 'card-1',
          userId: 'user-3',
          content: 'Nội dung realtime mới',
          createdAt: testCreatedAt.add(const Duration(minutes: 15)),
        );
        bloc.add(CommentRealtimeReceived(newComment));

        // Nhận lại đúng bình luận đó lần 2 (trùng id) -> Phải bỏ qua không nhân đôi
        bloc.add(CommentRealtimeReceived(newComment));
      },
      expect: () => [
        CommentLoaded(
          comments: [
            ...testComments,
            Comment(
              id: 'comment-new',
              cardId: 'card-1',
              userId: 'user-3',
              content: 'Nội dung realtime mới',
              createdAt: testCreatedAt.add(const Duration(minutes: 15)),
            ),
          ],
          activityLogs: testActivityLogs,
          showActivityLogs: true,
        ),
      ],
    );

    blocTest<CommentBloc, CommentState>(
      '7. Nhận sự kiện xóa bình luận Realtime',
      seed: () => CommentLoaded(
        comments: testComments,
        activityLogs: testActivityLogs,
        showActivityLogs: true,
      ),
      build: () => commentBloc,
      act: (bloc) => bloc.add(const CommentRealtimeDeleted('comment-2')),
      expect: () => [
        CommentLoaded(
          comments: [testComments[0]],
          activityLogs: testActivityLogs,
          showActivityLogs: true,
        ),
      ],
    );

    blocTest<CommentBloc, CommentState>(
      '8. Nhận nhật ký hoạt động Realtime chống trùng lặp theo id',
      seed: () => CommentLoaded(
        comments: testComments,
        activityLogs: testActivityLogs,
        showActivityLogs: true,
      ),
      build: () => commentBloc,
      act: (bloc) {
        final newLog = ActivityLog(
          id: 'log-new',
          boardId: 'board-1',
          cardId: 'card-1',
          userId: 'user-1',
          actionType: 'CARD_COMPLETED',
          createdAt: testCreatedAt.add(const Duration(minutes: 20)),
          userName: 'Trần B',
        );
        bloc.add(ActivityLogRealtimeReceived(newLog));
        // Gửi lại lần 2 trùng id
        bloc.add(ActivityLogRealtimeReceived(newLog));
      },
      expect: () => [
        CommentLoaded(
          comments: testComments,
          activityLogs: [
            ...testActivityLogs,
            ActivityLog(
              id: 'log-new',
              boardId: 'board-1',
              cardId: 'card-1',
              userId: 'user-1',
              actionType: 'CARD_COMPLETED',
              createdAt: testCreatedAt.add(const Duration(minutes: 20)),
              userName: 'Trần B',
            ),
          ],
          showActivityLogs: true,
        ),
      ],
    );

    test('9. Đóng CommentBloc tự động hủy kênh WebSocket an toàn chống rò rỉ bộ nhớ', () async {
      when(() => mockRepository.getComments('card-1'))
          .thenAnswer((_) async => testComments);
      when(() => mockRepository.getActivityLogs('card-1'))
          .thenAnswer((_) async => testActivityLogs);
      when(
        () => mockRepository.subscribeCardRealtime(
          cardId: 'card-1',
          onCommentInserted: any(named: 'onCommentInserted'),
          onCommentDeleted: any(named: 'onCommentDeleted'),
          onActivityLogInserted: any(named: 'onActivityLogInserted'),
        ),
      ).thenReturn(mockCommentSubscription);

      commentBloc.add(const CommentsLoadRequested('card-1'));
      await pumpEventQueue();

      verify(
        () => mockRepository.subscribeCardRealtime(
          cardId: 'card-1',
          onCommentInserted: any(named: 'onCommentInserted'),
          onCommentDeleted: any(named: 'onCommentDeleted'),
          onActivityLogInserted: any(named: 'onActivityLogInserted'),
        ),
      ).called(1);

      await commentBloc.close();

      verify(
        () => mockRepository.unsubscribeCardChannel(mockCommentSubscription),
      ).called(1);
    });
  });
}

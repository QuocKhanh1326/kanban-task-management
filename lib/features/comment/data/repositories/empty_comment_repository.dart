import '../../domain/entities/comment.dart';
import '../../domain/entities/activity_log.dart';
import '../../domain/repositories/comment_repository.dart';

class EmptyCommentRepository implements CommentRepository {
  @override
  Stream<List<Comment>> watchComments(String cardId) =>
      Stream.fromFuture(getComments(cardId));

  @override
  Future<List<Comment>> getComments(String cardId) async => [];

  @override
  Future<List<ActivityLog>> getActivityLogs(String cardId) async => [];

  @override
  Future<Comment> addComment(String cardId, String content) async => Comment(
    id: 'c_${DateTime.now().millisecondsSinceEpoch}',
    cardId: cardId,
    userId: 'u_local',
    content: content,
    createdAt: DateTime.now(),
  );

  @override
  Future<Comment> updateComment(String commentId, String content) async =>
      Comment(
        id: commentId,
        cardId: '',
        userId: 'u_local',
        content: content,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

  @override
  Future<void> deleteComment(String commentId) async {}

  @override
  CommentSubscription? subscribeCardRealtime({
    required String cardId,
    required void Function(Comment comment) onCommentInserted,
    required void Function(String commentId) onCommentDeleted,
    required void Function(ActivityLog log) onActivityLogInserted,
  }) => null;

  @override
  Future<void> unsubscribeCardChannel(CommentSubscription channel) async {}
}

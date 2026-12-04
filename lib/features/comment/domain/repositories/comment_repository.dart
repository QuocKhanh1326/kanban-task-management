import '../entities/comment.dart';
import '../entities/activity_log.dart';

abstract class CommentRepository {
  Future<List<Comment>> getComments(String cardId);

  Stream<List<Comment>> watchComments(String cardId);
  Future<List<ActivityLog>> getActivityLogs(String cardId);
  Future<Comment> addComment(String cardId, String content);
  Future<Comment> updateComment(String commentId, String content);
  Future<void> deleteComment(String commentId);
  CommentSubscription? subscribeCardRealtime({
    required String cardId,
    required void Function(Comment comment) onCommentInserted,
    required void Function(String commentId) onCommentDeleted,
    required void Function(ActivityLog log) onActivityLogInserted,
  });
  Future<void> unsubscribeCardChannel(CommentSubscription channel);
}

class CommentSubscription {
  final Future<void> Function() _cancel;
  Future<void>? _cancellation;
  CommentSubscription(this._cancel);
  Future<void> cancel() => _cancellation ??= Future<void>.sync(_cancel);
}

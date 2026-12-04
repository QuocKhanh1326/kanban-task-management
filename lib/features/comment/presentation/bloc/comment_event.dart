import '../../domain/entities/activity_log.dart';
import '../../domain/entities/comment.dart';

abstract class CommentEvent {
  const CommentEvent();
}

class CommentsLoadRequested extends CommentEvent {
  final String cardId;

  final bool silent;
  const CommentsLoadRequested(this.cardId, {this.silent = false});
}

class CommentAddSubmitted extends CommentEvent {
  final String cardId;
  final String content;

  const CommentAddSubmitted({required this.cardId, required this.content});
}

class CommentUpdateSubmitted extends CommentEvent {
  final String commentId;
  final String content;

  const CommentUpdateSubmitted({
    required this.commentId,
    required this.content,
  });
}

class CommentDeleteSubmitted extends CommentEvent {
  final String commentId;

  const CommentDeleteSubmitted(this.commentId);
}

class ToggleActivityLogsVisibility extends CommentEvent {
  const ToggleActivityLogsVisibility();
}

class CommentRealtimeReceived extends CommentEvent {
  final Comment comment;

  const CommentRealtimeReceived(this.comment);
}

class CommentRealtimeDeleted extends CommentEvent {
  final String commentId;

  const CommentRealtimeDeleted(this.commentId);
}

class ActivityLogRealtimeReceived extends CommentEvent {
  final ActivityLog log;

  const ActivityLogRealtimeReceived(this.log);
}

class CommentSubscribeRequested extends CommentEvent {
  final String cardId;

  const CommentSubscribeRequested(this.cardId);
}

class CommentUnsubscribeRequested extends CommentEvent {
  const CommentUnsubscribeRequested();
}

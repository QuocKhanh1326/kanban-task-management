import '../../domain/entities/activity_log.dart';
import '../../domain/entities/comment.dart';

// Các sự kiện tương tác với CommentBloc
abstract class CommentEvent {
  const CommentEvent();
}

// Yêu cầu tải danh sách bình luận và nhật ký hoạt động của thẻ
class CommentsLoadRequested extends CommentEvent {
  final String cardId;

  final bool silent;
  const CommentsLoadRequested(this.cardId, {this.silent = false});
}

// Yêu cầu gửi bình luận mới
class CommentAddSubmitted extends CommentEvent {
  final String cardId;
  final String content;

  const CommentAddSubmitted({required this.cardId, required this.content});
}

// Yêu cầu chỉnh sửa nội dung bình luận
class CommentUpdateSubmitted extends CommentEvent {
  final String commentId;
  final String content;

  const CommentUpdateSubmitted({
    required this.commentId,
    required this.content,
  });
}

// Yêu cầu xóa bình luận
class CommentDeleteSubmitted extends CommentEvent {
  final String commentId;

  const CommentDeleteSubmitted(this.commentId);
}

// Bật hoặc tắt hiển thị nhật ký hoạt động hệ thống
class ToggleActivityLogsVisibility extends CommentEvent {
  const ToggleActivityLogsVisibility();
}

// Nhận bình luận mới từ kênh Supabase Realtime
class CommentRealtimeReceived extends CommentEvent {
  final Comment comment;

  const CommentRealtimeReceived(this.comment);
}

// Nhận thông báo xóa bình luận từ kênh Supabase Realtime
class CommentRealtimeDeleted extends CommentEvent {
  final String commentId;

  const CommentRealtimeDeleted(this.commentId);
}

// Nhận nhật ký hoạt động mới từ kênh Supabase Realtime
class ActivityLogRealtimeReceived extends CommentEvent {
  final ActivityLog log;

  const ActivityLogRealtimeReceived(this.log);
}

// Yêu cầu đăng ký kênh Realtime cho thẻ
class CommentSubscribeRequested extends CommentEvent {
  final String cardId;

  const CommentSubscribeRequested(this.cardId);
}

// Yêu cầu hủy đăng ký kênh Realtime
class CommentUnsubscribeRequested extends CommentEvent {
  const CommentUnsubscribeRequested();
}

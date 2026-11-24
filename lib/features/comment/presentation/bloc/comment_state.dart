import 'package:flutter/foundation.dart';

import '../../domain/entities/activity_log.dart';
import '../../domain/entities/comment.dart';

// Các trạng thái phản hồi từ CommentBloc
abstract class CommentState {
  const CommentState();
}

// Trạng thái khởi tạo
class CommentInitial extends CommentState {
  const CommentInitial();
}

// Đang tải dữ liệu bình luận và nhật ký
class CommentLoading extends CommentState {
  const CommentLoading();
}

// Đã tải dữ liệu thành công
class CommentLoaded extends CommentState {
  final List<Comment> comments;
  final List<ActivityLog> activityLogs;
  final bool showActivityLogs;
  final bool isSubmitting;
  final String? errorMessage;

  const CommentLoaded({
    required this.comments,
    required this.activityLogs,
    this.showActivityLogs = true,
    this.isSubmitting = false,
    this.errorMessage,
  });

  CommentLoaded copyWith({
    List<Comment>? comments,
    List<ActivityLog>? activityLogs,
    bool? showActivityLogs,
    bool? isSubmitting,
    String? errorMessage,
  }) {
    return CommentLoaded(
      comments: comments ?? this.comments,
      activityLogs: activityLogs ?? this.activityLogs,
      showActivityLogs: showActivityLogs ?? this.showActivityLogs,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      errorMessage: errorMessage,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is CommentLoaded &&
        listEquals(other.comments, comments) &&
        listEquals(other.activityLogs, activityLogs) &&
        other.showActivityLogs == showActivityLogs &&
        other.isSubmitting == isSubmitting &&
        other.errorMessage == errorMessage;
  }

  @override
  int get hashCode => Object.hash(
    Object.hashAll(comments),
    Object.hashAll(activityLogs),
    showActivityLogs,
    isSubmitting,
    errorMessage,
  );
}

// Xảy ra lỗi khi thao tác bình luận
class CommentFailureState extends CommentState {
  final String message;

  const CommentFailureState(this.message);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is CommentFailureState && other.message == message;
  }

  @override
  int get hashCode => message.hashCode;
}

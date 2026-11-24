// Thực thể thông báo độc lập với SDK và cách lưu trữ.
class AppNotification {
  final String id;
  final String userId;
  final String actorId;
  final String? actorName;
  final String? actorAvatarUrl;
  final String boardId;
  final String? cardId;
  final String? commentId;
  final String title;
  final String type;
  final String message;
  final bool isRead;
  final DateTime createdAt;

  const AppNotification({
    required this.id,
    required this.userId,
    required this.actorId,
    this.actorName,
    this.actorAvatarUrl,
    required this.boardId,
    this.cardId,
    this.commentId,
    required this.title,
    required this.type,
    required this.message,
    this.isRead = false,
    required this.createdAt,
  });

  // Tạo bản sao đối tượng với các thuộc tính được cập nhật
  AppNotification copyWith({
    String? id,
    String? userId,
    String? actorId,
    String? actorName,
    String? actorAvatarUrl,
    String? boardId,
    String? cardId,
    String? commentId,
    String? title,
    String? type,
    String? message,
    bool? isRead,
    DateTime? createdAt,
  }) {
    return AppNotification(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      actorId: actorId ?? this.actorId,
      actorName: actorName ?? this.actorName,
      actorAvatarUrl: actorAvatarUrl ?? this.actorAvatarUrl,
      boardId: boardId ?? this.boardId,
      cardId: cardId ?? this.cardId,
      commentId: commentId ?? this.commentId,
      title: title ?? this.title,
      type: type ?? this.type,
      message: message ?? this.message,
      isRead: isRead ?? this.isRead,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  // Định dạng thời gian tương đối chuẩn tiếng Việt có dấu
  String get formattedRelativeTime => formatRelativeTime(createdAt);

  // Hàm chuyển đổi thời gian tương đối hỗ trợ kiểm thử linh hoạt
  static String formatRelativeTime(DateTime dateTime, [DateTime? relativeTo]) {
    final now = relativeTo ?? DateTime.now();
    final diff = now.difference(dateTime);

    if (diff.isNegative || diff.inSeconds < 60) {
      return 'Vừa xong';
    } else if (diff.inMinutes < 60) {
      return '${diff.inMinutes} phút trước';
    } else if (diff.inHours < 24) {
      return '${diff.inHours} giờ trước';
    } else if (diff.inDays < 7) {
      return '${diff.inDays} ngày trước';
    } else if (diff.inDays < 30) {
      final weeks = (diff.inDays / 7).floor();
      return '$weeks tuần trước';
    } else {
      final day = dateTime.day.toString().padLeft(2, '0');
      final month = dateTime.month.toString().padLeft(2, '0');
      final year = dateTime.year;
      return '$day/$month/$year';
    }
  }

  // Phân loại nhóm thông báo phục vụ lọc trên giao diện
  bool get isMention {
    final normalized = type.toUpperCase();
    return normalized.contains('MENTION');
  }

  bool get isAssignment {
    final normalized = type.toUpperCase();
    return normalized.contains('ASSIGN');
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AppNotification &&
        other.id == id &&
        other.userId == userId &&
        other.actorId == actorId &&
        other.actorName == actorName &&
        other.actorAvatarUrl == actorAvatarUrl &&
        other.boardId == boardId &&
        other.cardId == cardId &&
        other.commentId == commentId &&
        other.title == title &&
        other.type == type &&
        other.message == message &&
        other.isRead == isRead &&
        other.createdAt == createdAt;
  }

  @override
  int get hashCode => Object.hash(
    id,
    userId,
    actorId,
    actorName,
    actorAvatarUrl,
    boardId,
    cardId,
    commentId,
    title,
    type,
    message,
    isRead,
    createdAt,
  );
}

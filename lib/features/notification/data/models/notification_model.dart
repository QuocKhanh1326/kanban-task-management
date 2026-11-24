import '../../domain/entities/app_notification.dart';

// Ánh xạ payload máy chủ sang thực thể thông báo.
class NotificationModel extends AppNotification {
  const NotificationModel({
    required super.id,
    required super.userId,
    required super.actorId,
    super.actorName,
    super.actorAvatarUrl,
    required super.boardId,
    super.cardId,
    super.commentId,
    required super.title,
    required super.type,
    required super.message,
    super.isRead = false,
    required super.createdAt,
  });

  factory NotificationModel.fromMap(Map<String, dynamic> map) {
    dynamic rawProfile = map['profiles'] ?? map['profile'] ?? map['actor'];
    Map<dynamic, dynamic>? profile;
    if (rawProfile is List && rawProfile.isNotEmpty) {
      final first = rawProfile.first;
      if (first is Map) profile = first;
    } else if (rawProfile is Map) {
      profile = rawProfile;
    }

    final name =
        profile?['full_name']?.toString() ??
        map['actor_name']?.toString() ??
        map['actorName']?.toString() ??
        profile?['name']?.toString() ??
        profile?['email']?.toString();

    final avatar =
        profile?['avatar_url']?.toString() ??
        map['actor_avatar_url']?.toString() ??
        map['actorAvatarUrl']?.toString();

    DateTime parsedCreatedAt;
    final rawCreatedAt = map['created_at'] ?? map['createdAt'];
    if (rawCreatedAt != null) {
      parsedCreatedAt =
          DateTime.tryParse(rawCreatedAt.toString()) ?? DateTime.now();
    } else {
      parsedCreatedAt = DateTime.now();
    }

    final rawIsRead = map['is_read'] ?? map['isRead'];
    final bool parsedIsRead = rawIsRead is bool
        ? rawIsRead
        : (rawIsRead?.toString().toLowerCase() == 'true');

    return NotificationModel(
      id: map['id']?.toString() ?? '',
      userId: map['user_id']?.toString() ?? map['userId']?.toString() ?? '',
      actorId: map['actor_id']?.toString() ?? map['actorId']?.toString() ?? '',
      actorName: name,
      actorAvatarUrl: avatar,
      boardId: map['board_id']?.toString() ?? map['boardId']?.toString() ?? '',
      cardId: map['card_id']?.toString() ?? map['cardId']?.toString(),
      commentId: map['comment_id']?.toString() ?? map['commentId']?.toString(),
      title: map['title']?.toString() ?? '',
      type: map['type']?.toString() ?? 'SYSTEM',
      message: map['message']?.toString() ?? '',
      isRead: parsedIsRead,
      createdAt: parsedCreatedAt,
    );
  }

  factory NotificationModel.fromJson(Map<String, dynamic> json) =>
      NotificationModel.fromMap(json);

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'user_id': userId,
      'actor_id': actorId,
      'board_id': boardId,
      if (cardId != null) 'card_id': cardId,
      if (commentId != null) 'comment_id': commentId,
      'title': title,
      'type': type,
      'message': message,
      'is_read': isRead,
      'created_at': createdAt.toIso8601String(),
      if (actorName != null) 'actor_name': actorName,
      if (actorAvatarUrl != null) 'actor_avatar_url': actorAvatarUrl,
    };
  }

  Map<String, dynamic> toJson() => toMap();
  AppNotification toEntity() => this;
  static String formatRelativeTime(DateTime dateTime, [DateTime? relativeTo]) =>
      AppNotification.formatRelativeTime(dateTime, relativeTo);
}

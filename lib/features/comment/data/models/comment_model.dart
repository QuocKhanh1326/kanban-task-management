import '../../domain/entities/comment.dart';

// Mô hình dữ liệu Bình luận (CommentModel) ánh xạ bảng public.comments
class CommentModel {
  final String id;
  final String cardId;
  final String userId;
  final String content;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final String? userName;
  final String? userAvatar;
  final String? userEmail;

  const CommentModel({
    required this.id,
    required this.cardId,
    required this.userId,
    required this.content,
    required this.createdAt,
    this.updatedAt,
    this.userName,
    this.userAvatar,
    this.userEmail,
  });

  // Chuyển đổi từ dữ liệu Map của Supabase PostgREST
  factory CommentModel.fromMap(Map<String, dynamic> map) {
    final profile =
        map['profiles'] as Map<String, dynamic>? ??
        map['profile'] as Map<String, dynamic>?;

    final name =
        profile?['full_name'] as String? ??
        map['user_name'] as String? ??
        map['name'] as String? ??
        profile?['email'] as String? ??
        map['user_email'] as String?;

    final avatar =
        profile?['avatar_url'] as String? ??
        map['user_avatar'] as String? ??
        map['avatar'] as String?;

    final email =
        profile?['email'] as String? ??
        map['user_email'] as String? ??
        map['email'] as String?;

    DateTime parsedCreatedAt;
    if (map['created_at'] != null) {
      parsedCreatedAt =
          DateTime.tryParse(map['created_at'].toString()) ?? DateTime.now();
    } else {
      parsedCreatedAt = DateTime.now();
    }

    DateTime? parsedUpdatedAt;
    if (map['updated_at'] != null) {
      parsedUpdatedAt = DateTime.tryParse(map['updated_at'].toString());
    }

    return CommentModel(
      id: map['id']?.toString() ?? '',
      cardId: map['card_id']?.toString() ?? '',
      userId: map['user_id']?.toString() ?? '',
      content: map['content']?.toString() ?? '',
      createdAt: parsedCreatedAt,
      updatedAt: parsedUpdatedAt,
      userName: name,
      userAvatar: avatar,
      userEmail: email,
    );
  }

  // Chuyển đổi sang Map để thực hiện thêm mới vào Supabase
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'card_id': cardId,
      'user_id': userId,
      'content': content,
      'created_at': createdAt.toIso8601String(),
      if (updatedAt != null) 'updated_at': updatedAt!.toIso8601String(),
    };
  }

  // Chuyển đổi sang Map để lưu trữ vào SQLite cục bộ (local_comments)
  Map<String, dynamic> toLocalMap() {
    return {
      'id': id,
      'card_id': cardId,
      'user_id': userId,
      'content': content,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt?.toIso8601String(),
    };
  }

  // Khởi tạo từ Map đọc từ SQLite cục bộ (local_comments)
  factory CommentModel.fromLocalMap(Map<String, dynamic> map) {
    final profile = map['profiles'] as Map<String, dynamic>?;
    return CommentModel(
      id: map['id']?.toString() ?? '',
      cardId: map['card_id']?.toString() ?? '',
      userId: map['user_id']?.toString() ?? '',
      content: map['content']?.toString() ?? '',
      createdAt: map['created_at'] != null
          ? (DateTime.tryParse(map['created_at'].toString()) ?? DateTime.now())
          : DateTime.now(),
      updatedAt: map['updated_at'] != null
          ? DateTime.tryParse(map['updated_at'].toString())
          : null,
      userName: map['user_name'] as String? ?? profile?['full_name'] as String?,
      userAvatar:
          map['user_avatar'] as String? ?? profile?['avatar_url'] as String?,
      userEmail: map['user_email'] as String? ?? profile?['email'] as String?,
    );
  }

  // Tạo bản sao với các thuộc tính được cập nhật
  CommentModel copyWith({
    String? id,
    String? cardId,
    String? userId,
    String? content,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? userName,
    String? userAvatar,
    String? userEmail,
  }) {
    return CommentModel(
      id: id ?? this.id,
      cardId: cardId ?? this.cardId,
      userId: userId ?? this.userId,
      content: content ?? this.content,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      userName: userName ?? this.userName,
      userAvatar: userAvatar ?? this.userAvatar,
      userEmail: userEmail ?? this.userEmail,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is CommentModel &&
        other.id == id &&
        other.cardId == cardId &&
        other.userId == userId &&
        other.content == content &&
        other.createdAt == createdAt &&
        other.updatedAt == updatedAt &&
        other.userName == userName &&
        other.userAvatar == userAvatar &&
        other.userEmail == userEmail;
  }

  @override
  int get hashCode => Object.hash(
    id,
    cardId,
    userId,
    content,
    createdAt,
    updatedAt,
    userName,
    userAvatar,
    userEmail,
  );
  Comment toEntity() => Comment(
    id: id,
    cardId: cardId,
    userId: userId,
    content: content,
    createdAt: createdAt,
    updatedAt: updatedAt,
    userName: userName,
    userAvatar: userAvatar,
    userEmail: userEmail,
  );
  factory CommentModel.fromEntity(Comment entity) => CommentModel(
    id: entity.id,
    cardId: entity.cardId,
    userId: entity.userId,
    content: entity.content,
    createdAt: entity.createdAt,
    updatedAt: entity.updatedAt,
    userName: entity.userName,
    userAvatar: entity.userAvatar,
    userEmail: entity.userEmail,
  );
}

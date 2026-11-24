class Comment {
  final String id;
  final String cardId;
  final String userId;
  final String content;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final String? userName;
  final String? userAvatar;
  final String? userEmail;

  const Comment({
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

  // Tạo bản sao với các thuộc tính được cập nhật
  Comment copyWith({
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
    return Comment(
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
    return other is Comment &&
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
}

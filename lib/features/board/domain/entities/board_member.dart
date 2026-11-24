/// Dữ liệu nghiệp vụ; ánh xạ lưu trữ thuộc lớp dữ liệu.
class BoardMember {
  final String id;
  final String boardId;
  final String userId;
  final String role;
  final DateTime? joinedAt;
  final String? email;
  final String? fullName;
  final String? avatarUrl;

  const BoardMember({
    required this.id,
    required this.boardId,
    required this.userId,
    this.role = 'member',
    this.joinedAt,
    this.email,
    this.fullName,
    this.avatarUrl,
  });
  String get name => (fullName != null && fullName!.isNotEmpty)
      ? fullName!
      : (email ?? 'Thành viên');
  String get avatar => avatarUrl ?? '';

  static bool canWriteBoard(
    String userId,
    String boardId,
    Iterable<BoardMember> members, {
    String? ownerId,
  }) =>
      userId == ownerId ||
      members.any(
        (member) =>
            member.userId == userId &&
            member.boardId == boardId &&
            const {'OWNER', 'MEMBER'}.contains(member.role.toUpperCase()),
      );

  BoardMember copyWith({
    String? id,
    String? boardId,
    String? userId,
    String? role,
    DateTime? joinedAt,
    String? email,
    String? fullName,
    String? avatarUrl,
  }) {
    return BoardMember(
      id: id ?? this.id,
      boardId: boardId ?? this.boardId,
      userId: userId ?? this.userId,
      role: role ?? this.role,
      joinedAt: joinedAt ?? this.joinedAt,
      email: email ?? this.email,
      fullName: fullName ?? this.fullName,
      avatarUrl: avatarUrl ?? this.avatarUrl,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BoardMember &&
        other.id == id &&
        other.boardId == boardId &&
        other.userId == userId &&
        other.role == role;
  }

  @override
  int get hashCode {
    return id.hashCode ^ boardId.hashCode ^ userId.hashCode ^ role.hashCode;
  }
}

import '../../domain/entities/board_member.dart';

class BoardMemberModel {
  final String id;
  final String boardId;
  final String userId;
  final String role;
  final DateTime? joinedAt;
  final String? email;
  final String? fullName;
  final String? avatarUrl;

  const BoardMemberModel({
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

  factory BoardMemberModel.fromMap(Map<String, dynamic> map) {
    final profile = map['profiles'] as Map<String, dynamic>?;

    return BoardMemberModel(
      id: map['id'] as String,
      boardId: map['board_id'] as String? ?? '',
      userId: map['user_id'] as String? ?? '',
      role: map['role'] as String? ?? 'member',
      joinedAt: map['joined_at'] != null
          ? DateTime.tryParse(map['joined_at'] as String)
          : null,
      email: profile?['email'] as String?,
      fullName: profile?['full_name'] as String?,
      avatarUrl: profile?['avatar_url'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {'id': id, 'board_id': boardId, 'user_id': userId, 'role': role};
  }

  Map<String, dynamic> toLocalMap() {
    return {
      'id': id,
      'board_id': boardId,
      'user_id': userId,
      'role': role,
      'joined_at': joinedAt?.toIso8601String(),
    };
  }

  factory BoardMemberModel.fromLocalMap(Map<String, dynamic> map) {
    final profile = map['profiles'] as Map<String, dynamic>?;
    return BoardMemberModel(
      id: map['id'] as String,
      boardId: map['board_id'] as String? ?? '',
      userId: map['user_id'] as String? ?? '',
      role: map['role'] as String? ?? 'member',
      joinedAt: map['joined_at'] != null
          ? DateTime.tryParse(map['joined_at'] as String)
          : null,
      email: map['email'] as String? ?? profile?['email'] as String?,
      fullName: map['full_name'] as String? ?? profile?['full_name'] as String?,
      avatarUrl:
          map['avatar_url'] as String? ?? profile?['avatar_url'] as String?,
    );
  }

  BoardMemberModel copyWith({
    String? id,
    String? boardId,
    String? userId,
    String? role,
    DateTime? joinedAt,
    String? email,
    String? fullName,
    String? avatarUrl,
  }) {
    return BoardMemberModel(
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
    return other is BoardMemberModel &&
        other.id == id &&
        other.boardId == boardId &&
        other.userId == userId &&
        other.role == role;
  }

  @override
  int get hashCode {
    return id.hashCode ^ boardId.hashCode ^ userId.hashCode ^ role.hashCode;
  }

  BoardMember toEntity() => BoardMember(
    id: id,
    boardId: boardId,
    userId: userId,
    role: role,
    joinedAt: joinedAt,
    email: email,
    fullName: fullName,
    avatarUrl: avatarUrl,
  );
}

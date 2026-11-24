import 'dart:convert';

import '../../domain/entities/board.dart';

// Mô hình dữ liệu bảng Kanban ánh xạ bảng public.boards
class BoardModel {
  final String id;
  final String title;
  final String? description;
  final String backgroundColor;
  final String? backgroundImage;
  final bool isPrivate;
  final bool isArchived;
  final String ownerId;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final int totalTasks;
  final int doneTasks;
  final bool taskCountsKnown;
  final bool hasServerSummary;
  final int membersCount;
  final List<BoardMemberPreview> memberPreviews;
  final bool isStarred;
  final String category;

  const BoardModel({
    required this.id,
    required this.title,
    this.description,
    this.backgroundColor = '#6366F1',
    this.backgroundImage,
    this.isPrivate = false,
    this.isArchived = false,
    required this.ownerId,
    this.createdAt,
    this.updatedAt,
    this.totalTasks = 0,
    this.doneTasks = 0,
    this.taskCountsKnown = true,
    this.hasServerSummary = false,
    this.membersCount = 1,
    this.memberPreviews = const [],
    this.isStarred = false,
    this.category = 'Active',
  });

  // Tính tiến độ hoàn thành của bảng (0.0 đến 1.0)
  double get progress {
    if (totalTasks == 0) return 0.0;
    return doneTasks / totalTasks;
  }

  // Chuyển đổi từ bản ghi JSON của Supabase PostgREST
  factory BoardModel.fromMap(Map<String, dynamic> map) {
    final isPriv = map['is_private'] as bool? ?? false;
    return BoardModel(
      id: map['id'] as String,
      title: map['title'] as String? ?? 'Untitled Board',
      description: map['description'] as String?,
      backgroundColor: map['background_color'] as String? ?? '#6366F1',
      backgroundImage: map['background_image'] as String?,
      isPrivate: isPriv,
      isArchived: map['is_archived'] as bool? ?? false,
      ownerId: map['owner_id'] as String? ?? '',
      createdAt: map['created_at'] != null
          ? DateTime.tryParse(map['created_at'] as String)
          : null,
      updatedAt: map['updated_at'] != null
          ? DateTime.tryParse(map['updated_at'] as String)
          : null,
      totalTasks: map['total_tasks'] as int? ?? 0,
      doneTasks: map['done_tasks'] as int? ?? 0,
      membersCount: map['members_count'] as int? ?? 1,
      isStarred: map['is_starred'] as bool? ?? false,
      category: map['category'] as String? ?? (isPriv ? 'Personal' : 'Active'),
    );
  }

  // Chuyển đổi sang Map JSON để gửi lên Supabase
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      if (description != null) 'description': description,
      'background_color': backgroundColor,
      if (backgroundImage != null) 'background_image': backgroundImage,
      'is_private': isPrivate,
      'is_archived': isArchived,
      'owner_id': ownerId,
    };
  }

  // Chuyển đổi sang Map để lưu trữ vào SQLite cục bộ (local_boards)
  Map<String, dynamic> toLocalMap() {
    return {
      'id': id,
      'title': title,
      'description': description,
      'background_color': backgroundColor,
      'background_image': backgroundImage,
      'is_private': isPrivate ? 1 : 0,
      'is_archived': isArchived ? 1 : 0,
      if (hasServerSummary) ...{
        'is_starred': isStarred ? 1 : 0,
        'server_total_tasks': totalTasks,
        'server_done_tasks': doneTasks,
        'server_members_count': membersCount,
        'server_member_previews': encodeMemberPreviews(memberPreviews),
      },
      'owner_id': ownerId,
      'created_at': createdAt?.toIso8601String(),
      'updated_at': updatedAt?.toIso8601String(),
    };
  }

  // Khởi tạo từ Map đọc từ SQLite cục bộ (local_boards)
  factory BoardModel.fromLocalMap(Map<String, dynamic> map) {
    final isPriv = (map['is_private'] == 1 || map['is_private'] == true);
    return BoardModel(
      id: map['id'] as String,
      title: map['title'] as String? ?? 'Untitled Board',
      description: map['description'] as String?,
      backgroundColor: map['background_color'] as String? ?? '#6366F1',
      backgroundImage: map['background_image'] as String?,
      isPrivate: isPriv,
      isArchived: (map['is_archived'] == 1 || map['is_archived'] == true),
      ownerId: map['owner_id'] as String? ?? '',
      createdAt: map['created_at'] != null
          ? DateTime.tryParse(map['created_at'] as String)
          : null,
      updatedAt: map['updated_at'] != null
          ? DateTime.tryParse(map['updated_at'] as String)
          : null,
      totalTasks: (map['total_tasks'] as int?) ?? 0,
      doneTasks: (map['done_tasks'] as int?) ?? 0,
      taskCountsKnown: map['task_counts_known'] != 0,
      membersCount: (map['members_count'] as int?) ?? 1,
      memberPreviews: parseMemberPreviews(map['server_member_previews']),
      isStarred: (map['is_starred'] == 1 || map['is_starred'] == true),
      category: map['category'] as String? ?? (isPriv ? 'Personal' : 'Active'),
    );
  }

  /// Giải mã tối đa 3 thành viên xem trước từ JSONB máy chủ hoặc chuỗi JSON cục bộ.
  static List<BoardMemberPreview> parseMemberPreviews(Object? raw) {
    Object? decoded = raw;
    if (decoded is String && decoded.isNotEmpty) {
      try {
        decoded = jsonDecode(decoded);
      } catch (_) {
        return const [];
      }
    }
    if (decoded is! List) return const [];
    final previews = <BoardMemberPreview>[];
    for (final item in decoded.take(3)) {
      if (item is! Map) continue;
      final name = (item['name'] as String?)?.trim();
      final avatar = (item['avatar_url'] as String?)?.trim();
      previews.add((
        name: (name != null && name.isNotEmpty) ? name : 'Thành viên',
        avatarUrl: (avatar != null && avatar.isNotEmpty) ? avatar : null,
      ));
    }
    return List<BoardMemberPreview>.unmodifiable(previews);
  }

  /// Mã hóa danh sách xem trước thành viên để lưu gọn trong cột SQLite.
  static String encodeMemberPreviews(List<BoardMemberPreview> previews) =>
      jsonEncode([
        for (final p in previews.take(3))
          {'name': p.name, 'avatar_url': p.avatarUrl},
      ]);

  // Sao chép bản ghi với các thuộc tính cập nhật
  BoardModel copyWith({
    String? id,
    String? title,
    String? description,
    String? backgroundColor,
    String? backgroundImage,
    bool? isPrivate,
    bool? isArchived,
    String? ownerId,
    DateTime? createdAt,
    DateTime? updatedAt,
    int? totalTasks,
    int? doneTasks,
    bool? taskCountsKnown,
    bool? hasServerSummary,
    int? membersCount,
    List<BoardMemberPreview>? memberPreviews,
    bool? isStarred,
    String? category,
  }) {
    return BoardModel(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      backgroundColor: backgroundColor ?? this.backgroundColor,
      backgroundImage: backgroundImage ?? this.backgroundImage,
      isPrivate: isPrivate ?? this.isPrivate,
      isArchived: isArchived ?? this.isArchived,
      ownerId: ownerId ?? this.ownerId,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      totalTasks: totalTasks ?? this.totalTasks,
      doneTasks: doneTasks ?? this.doneTasks,
      taskCountsKnown: taskCountsKnown ?? this.taskCountsKnown,
      hasServerSummary: hasServerSummary ?? this.hasServerSummary,
      membersCount: membersCount ?? this.membersCount,
      memberPreviews: memberPreviews ?? this.memberPreviews,
      isStarred: isStarred ?? this.isStarred,
      category: category ?? this.category,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BoardModel &&
        other.id == id &&
        other.title == title &&
        other.backgroundColor == backgroundColor &&
        other.isArchived == isArchived &&
        other.ownerId == ownerId;
  }

  @override
  int get hashCode {
    return id.hashCode ^
        title.hashCode ^
        backgroundColor.hashCode ^
        isArchived.hashCode ^
        ownerId.hashCode;
  }

  Board toEntity() => Board(
    id: id,
    title: title,
    description: description,
    backgroundColor: backgroundColor,
    backgroundImage: backgroundImage,
    isPrivate: isPrivate,
    isArchived: isArchived,
    ownerId: ownerId,
    createdAt: createdAt,
    updatedAt: updatedAt,
    totalTasks: totalTasks,
    doneTasks: doneTasks,
    taskCountsKnown: taskCountsKnown,
    membersCount: membersCount,
    memberPreviews: memberPreviews,
    isStarred: isStarred,
    category: category,
  );

  factory BoardModel.fromEntity(Board board) => BoardModel(
    id: board.id,
    title: board.title,
    description: board.description,
    backgroundColor: board.backgroundColor,
    backgroundImage: board.backgroundImage,
    isPrivate: board.isPrivate,
    isArchived: board.isArchived,
    ownerId: board.ownerId,
    createdAt: board.createdAt,
    updatedAt: board.updatedAt,
    totalTasks: board.totalTasks,
    doneTasks: board.doneTasks,
    taskCountsKnown: board.taskCountsKnown,
    membersCount: board.membersCount,
    memberPreviews: board.memberPreviews,
    isStarred: board.isStarred,
    category: board.category,
  );
}

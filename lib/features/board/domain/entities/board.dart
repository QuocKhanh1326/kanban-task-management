typedef BoardMemberPreview = ({String name, String? avatarUrl});

/// Dữ liệu nghiệp vụ; ánh xạ lưu trữ thuộc lớp dữ liệu.
class Board {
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
  final int membersCount;
  final List<BoardMemberPreview> memberPreviews;
  final bool isStarred;
  final String category;

  const Board({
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
    this.membersCount = 1,
    this.memberPreviews = const [],
    this.isStarred = false,
    this.category = 'Active',
  });
  double get progress {
    if (totalTasks == 0) return 0.0;
    return doneTasks / totalTasks;
  }

  Board copyWith({
    String? id,
    String? title,
    String? description,
    bool clearDescription = false,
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
    int? membersCount,
    List<BoardMemberPreview>? memberPreviews,
    bool? isStarred,
    String? category,
  }) {
    return Board(
      id: id ?? this.id,
      title: title ?? this.title,
      description: clearDescription ? null : description ?? this.description,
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
      membersCount: membersCount ?? this.membersCount,
      memberPreviews: memberPreviews ?? this.memberPreviews,
      isStarred: isStarred ?? this.isStarred,
      category: category ?? this.category,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Board &&
        other.id == id &&
        other.title == title &&
        other.description == description &&
        other.backgroundColor == backgroundColor &&
        other.isPrivate == isPrivate &&
        other.isArchived == isArchived &&
        other.ownerId == ownerId &&
        other.isStarred == isStarred &&
        other.totalTasks == totalTasks &&
        other.doneTasks == doneTasks &&
        other.taskCountsKnown == taskCountsKnown &&
        other.membersCount == membersCount &&
        other.memberPreviews.length == memberPreviews.length &&
        memberPreviews.indexed.every(
          (entry) => entry.$2 == other.memberPreviews[entry.$1],
        );
  }

  @override
  int get hashCode {
    return id.hashCode ^
        title.hashCode ^
        description.hashCode ^
        backgroundColor.hashCode ^
        isPrivate.hashCode ^
        isArchived.hashCode ^
        ownerId.hashCode ^
        isStarred.hashCode ^
        totalTasks.hashCode ^
        doneTasks.hashCode ^
        taskCountsKnown.hashCode ^
        membersCount.hashCode ^
        Object.hashAll(memberPreviews);
  }
}

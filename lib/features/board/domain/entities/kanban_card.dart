import 'board_label.dart';
import 'card_subtask.dart';
import 'card_assignee.dart';
import '../ordering/fractional_indexing.dart';

class KanbanCard {
  final String id;
  final String columnId;
  final String boardId;
  final String title;
  final String? description;
  final double position;
  final DateTime? startDate;
  final DateTime? dueDate;
  final bool isCompleted;
  final String? coverUrl;
  final String? createdBy;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final int subtasksCount;
  final int completedSubtasksCount;
  final int commentsCount;
  final int attachmentsCount;
  final List<BoardLabel> labels;
  final List<CardSubtask> subtasks;
  final List<CardChecklist> checklists;
  final List<CardAssignee> assignees;
  final String? priority;

  const KanbanCard({
    required this.id,
    required this.columnId,
    required this.boardId,
    required this.title,
    this.description,
    required this.position,
    this.startDate,
    this.dueDate,
    this.isCompleted = false,
    this.coverUrl,
    this.createdBy,
    this.createdAt,
    this.updatedAt,
    this.subtasksCount = 0,
    this.completedSubtasksCount = 0,
    this.commentsCount = 0,
    this.attachmentsCount = 0,
    this.labels = const [],
    this.subtasks = const [],
    this.checklists = const [],
    this.assignees = const [],
    this.priority = 'MEDIUM',
  });

  /// Thêm cuối danh sách việc phụ, lập lại vị trí khi không còn khe số hợp lệ.
  KanbanCard appendSubtask(CardSubtask task) {
    final plan = FractionalIndexing.planInsertion(
      subtasks.map((row) => PositionAssignment(row.id, row.position)).toList(),
      movedId: task.id,
      index: subtasks.length,
    );
    final positions = {for (final row in plan) row.id: row.position};
    final ordered = [
      for (final row in subtasks) row.copyWith(position: positions[row.id]),
      task.copyWith(cardId: id, position: positions[task.id]),
    ]..sort((a, b) => a.position.compareTo(b.position));
    return copyWith(
      subtasks: ordered,
      subtasksCount: ordered.length,
      completedSubtasksCount: ordered.where((row) => row.isCompleted).length,
    );
  }

  /// Giữ dữ liệu mới nhất cho các trường không được sửa trong bản nháp.
  KanbanCard applyEdits(KanbanCard edited, {required KanbanCard base}) {
    final mergedLists = _mergeEdits(
      checklists,
      base.checklists,
      edited.checklists,
      (list) => list.id,
      merge: (current, old, next) => (
        id: current.id,
        title: old.title != next.title ? next.title : current.title,
      ),
    );
    var mergedTasks = _mergeEdits(
      subtasks,
      base.subtasks,
      edited.subtasks,
      (task) => task.id,
      merge: (current, old, next) => current.copyWith(
        title: old.title != next.title ? next.title : current.title,
        checklistId: old.checklistId != next.checklistId
            ? next.checklistId
            : current.checklistId,
        position: old.position != next.position
            ? next.position
            : current.position,
        isCompleted: old.isCompleted != next.isCompleted
            ? next.isCompleted
            : current.isCompleted,
      ),
    );
    final knownIds = {
      ...base.subtasks.map((task) => task.id),
      ...subtasks.map((task) => task.id),
    };
    final addedTasks = edited.subtasks
        .where((task) => !knownIds.contains(task.id))
        .toList();
    if (addedTasks.isNotEmpty) {
      final addedIds = addedTasks.map((task) => task.id).toSet();
      var snapshot = copyWith(
        subtasks: mergedTasks
            .where((task) => !addedIds.contains(task.id))
            .toList(),
      );
      for (final task in addedTasks) {
        snapshot = snapshot.appendSubtask(task);
      }
      mergedTasks = snapshot.subtasks;
    }
    final remainingLists = mergedLists.map((list) => list.id).toSet();
    final removedLists = {...base.checklists, ...checklists}
        .map((list) => list.id)
        .where((id) => !remainingLists.contains(id))
        .toSet();
    mergedTasks = mergedTasks
        .where((task) => !removedLists.contains(task.checklistId))
        .toList();
    return KanbanCard(
      id: id,
      boardId: boardId,
      createdBy: createdBy,
      createdAt: createdAt,
      updatedAt: updatedAt,
      columnId: base.columnId != edited.columnId ? edited.columnId : columnId,
      title: base.title != edited.title ? edited.title : title,
      description: base.description != edited.description
          ? edited.description
          : description,
      position: base.position != edited.position ? edited.position : position,
      startDate: base.startDate != edited.startDate
          ? edited.startDate
          : startDate,
      dueDate: base.dueDate != edited.dueDate ? edited.dueDate : dueDate,
      isCompleted: base.isCompleted != edited.isCompleted
          ? edited.isCompleted
          : isCompleted,
      coverUrl: base.coverUrl != edited.coverUrl ? edited.coverUrl : coverUrl,
      commentsCount: base.commentsCount != edited.commentsCount
          ? edited.commentsCount
          : commentsCount,
      attachmentsCount: base.attachmentsCount != edited.attachmentsCount
          ? edited.attachmentsCount
          : attachmentsCount,
      priority: (base.priority ?? 'MEDIUM') != (edited.priority ?? 'MEDIUM')
          ? (edited.priority ?? 'MEDIUM')
          : (priority ?? 'MEDIUM'),
      labels: _mergeEdits(
        labels,
        base.labels,
        edited.labels,
        (label) => label.id,
      ),
      assignees: _mergeEdits(
        assignees,
        base.assignees,
        edited.assignees,
        (member) => member.id,
      ),
      subtasks: mergedTasks,
      checklists: mergedLists,
      subtasksCount: mergedTasks.length,
      completedSubtasksCount: mergedTasks
          .where((task) => task.isCompleted)
          .length,
    );
  }

  static List<T> _mergeEdits<T>(
    List<T> current,
    List<T> base,
    List<T> edited,
    String Function(T) id, {
    T Function(T, T, T)? merge,
  }) {
    final result = {for (final item in current) id(item): item};
    final original = {for (final item in base) id(item): item};
    final nextIds = edited.map(id).toSet();
    for (final key in original.keys) {
      if (!nextIds.contains(key)) result.remove(key);
    }
    for (final item in edited) {
      final key = id(item);
      if (!original.containsKey(key)) {
        result[key] = item;
      } else if (result.containsKey(key) && merge != null) {
        result[key] = merge(result[key] as T, original[key] as T, item);
      }
    }
    return result.values.toList();
  }

  // Bản sao cập nhật linh hoạt (Cần thiết cho Optimistic UI update khi kéo thả thẻ)
  KanbanCard copyWith({
    String? id,
    String? columnId,
    String? boardId,
    String? title,
    String? description,
    bool clearDescription = false,
    double? position,
    DateTime? startDate,
    bool clearStartDate = false,
    DateTime? dueDate,
    bool clearDueDate = false,
    bool? isCompleted,
    String? coverUrl,
    bool clearCoverUrl = false,
    String? createdBy,
    DateTime? createdAt,
    DateTime? updatedAt,
    int? subtasksCount,
    int? completedSubtasksCount,
    int? commentsCount,
    int? attachmentsCount,
    List<BoardLabel>? labels,
    List<CardSubtask>? subtasks,
    List<CardChecklist>? checklists,
    List<CardAssignee>? assignees,
    String? priority,
  }) {
    return KanbanCard(
      id: id ?? this.id,
      columnId: columnId ?? this.columnId,
      boardId: boardId ?? this.boardId,
      title: title ?? this.title,
      description: clearDescription ? null : (description ?? this.description),
      position: position ?? this.position,
      startDate: clearStartDate ? null : (startDate ?? this.startDate),
      dueDate: clearDueDate ? null : (dueDate ?? this.dueDate),
      isCompleted: isCompleted ?? this.isCompleted,
      coverUrl: clearCoverUrl ? null : (coverUrl ?? this.coverUrl),
      createdBy: createdBy ?? this.createdBy,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      subtasksCount: subtasksCount ?? this.subtasksCount,
      completedSubtasksCount:
          completedSubtasksCount ?? this.completedSubtasksCount,
      commentsCount: commentsCount ?? this.commentsCount,
      attachmentsCount: attachmentsCount ?? this.attachmentsCount,
      labels: List.unmodifiable(labels ?? this.labels),
      subtasks: List.unmodifiable(subtasks ?? this.subtasks),
      checklists: List.unmodifiable(checklists ?? this.checklists),
      assignees: List.unmodifiable(assignees ?? this.assignees),
      priority: priority ?? this.priority,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is KanbanCard &&
        other.id == id &&
        other.columnId == columnId &&
        other.boardId == boardId &&
        other.title == title &&
        other.description == description &&
        other.position == position &&
        other.startDate == startDate &&
        other.dueDate == dueDate &&
        other.isCompleted == isCompleted &&
        other.coverUrl == coverUrl &&
        other.subtasksCount == subtasksCount &&
        other.completedSubtasksCount == completedSubtasksCount &&
        other.commentsCount == commentsCount &&
        other.attachmentsCount == attachmentsCount &&
        _sameItems(other.labels, labels) &&
        _sameItems(other.subtasks, subtasks) &&
        _sameItems(other.checklists, checklists) &&
        _sameItems(other.assignees, assignees) &&
        other.priority == priority;
  }

  @override
  int get hashCode => Object.hash(
    id,
    columnId,
    boardId,
    title,
    description,
    position,
    startDate,
    dueDate,
    isCompleted,
    coverUrl,
    subtasksCount,
    completedSubtasksCount,
    commentsCount,
    attachmentsCount,
    Object.hashAll(labels),
    Object.hashAll(subtasks),
    Object.hashAll(checklists),
    Object.hashAll(assignees),
    priority,
  );

  static bool _sameItems<T>(List<T> left, List<T> right) {
    if (left.length != right.length) return false;
    for (var i = 0; i < left.length; i++) {
      if (left[i] != right[i]) return false;
    }
    return true;
  }
}

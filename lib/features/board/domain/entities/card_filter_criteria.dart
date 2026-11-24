import 'kanban_card.dart';

// Mô hình tiêu chí lọc và tìm kiếm thẻ công việc trên bảng Kanban
class CardFilterCriteria {
  final String searchQuery;
  final Set<String> priorities;
  final Set<String> completionStatuses;
  final Set<String> assigneeIds;
  final Set<String> labelIds;
  final String dueDate;

  const CardFilterCriteria({
    this.searchQuery = '',
    this.priorities = const {},
    this.completionStatuses = const {},
    this.assigneeIds = const {},
    this.labelIds = const {},
    this.dueDate = 'all',
  });

  static const empty = CardFilterCriteria();

  /// Chỉ số vùng đang hiển thị phải được đổi sang thứ tự đầy đủ trước khi ghi.
  int resolveDropIndex(
    List<KanbanCard> cards, {
    required String movedCardId,
    required String targetColumnId,
    required int visibleIndex,
  }) {
    final ordered =
        cards
            .where(
              (card) =>
                  card.columnId == targetColumnId && card.id != movedCardId,
            )
            .toList()
          ..sort(
            (a, b) => a.position != b.position
                ? a.position.compareTo(b.position)
                : a.id.compareTo(b.id),
          );
    final visible = ordered.where(matches).toList();
    final index = visibleIndex.clamp(0, visible.length);
    return index == visible.length
        ? ordered.length
        : ordered.indexOf(visible[index]);
  }

  // Kiểm tra bộ lọc có đang trong trạng thái mặc định hay không
  bool get isEmpty =>
      searchQuery.trim().isEmpty &&
      priorities.isEmpty &&
      completionStatuses.isEmpty &&
      assigneeIds.isEmpty &&
      labelIds.isEmpty &&
      (dueDate.toLowerCase() == 'all');

  // Đếm tổng số lượng tiêu chí lọc đang được kích hoạt
  int get activeFilterCount {
    int count = 0;
    if (searchQuery.trim().isNotEmpty) count++;
    count += priorities.length;
    count += completionStatuses.length;
    count += assigneeIds.length;
    count += labelIds.length;
    if (dueDate.toLowerCase() != 'all') count++;
    return count;
  }

  // Kiểm tra một thẻ có thỏa mãn đồng thời tất cả các tiêu chí lọc đang áp dụng
  bool matches(KanbanCard card, {DateTime? now}) {
    if (isEmpty) return true;

    // 1. Lọc theo từ khóa tìm kiếm (tiêu đề, mô tả hoặc tên nhãn)
    if (searchQuery.trim().isNotEmpty) {
      final query = searchQuery.trim().toLowerCase();
      final inTitle = card.title.toLowerCase().contains(query);
      final inDesc =
          card.description != null &&
          card.description!.toLowerCase().contains(query);
      final inLabels = card.labels.any(
        (l) => l.name.toLowerCase().contains(query),
      );
      if (!inTitle && !inDesc && !inLabels) return false;
    }

    // 2. Lọc theo Trạng thái hoàn thành (Hoàn tất / Chưa hoàn tất)
    if (completionStatuses.isNotEmpty) {
      final isComp = card.isCompleted;
      final hasCompleted = completionStatuses.contains('completed');
      final hasUncompleted = completionStatuses.contains('uncompleted');
      if (hasCompleted && !hasUncompleted && !isComp) return false;
      if (hasUncompleted && !hasCompleted && isComp) return false;
    }

    // 3. Lọc theo Mức độ ưu tiên (Priority)
    if (priorities.isNotEmpty) {
      final cardPriority = (card.priority ?? 'MEDIUM').toUpperCase();
      final matchesPriority = priorities.contains(cardPriority);

      final matchesLabel = card.labels.any((l) {
        final upper = l.name.toUpperCase();
        return priorities.contains(upper) ||
            (priorities.contains('URGENT') &&
                (upper.contains('KHẨN CẤP') || upper.contains('URGENT'))) ||
            (priorities.contains('HIGH') &&
                (upper.contains('CAO') || upper.contains('HIGH'))) ||
            (priorities.contains('MEDIUM') &&
                (upper.contains('TRUNG BÌNH') || upper.contains('MEDIUM'))) ||
            (priorities.contains('LOW') &&
                (upper.contains('THẤP') || upper.contains('LOW')));
      });

      if (!matchesPriority && !matchesLabel) return false;
    }

    // 4. Lọc theo người được giao thẻ.
    if (assigneeIds.isNotEmpty &&
        !card.assignees.any((assignee) => assigneeIds.contains(assignee.id))) {
      return false;
    }

    // 5. Lọc theo định danh nhãn của bảng.
    if (labelIds.isNotEmpty &&
        !card.labels.any((label) => labelIds.contains(label.id))) {
      return false;
    }

    // 6. Lọc theo Hạn chót (Due Date)
    final normalizedDue = dueDate.toLowerCase();
    final deadline = card.dueDate;
    if (normalizedDue == 'none') return deadline == null;
    if (normalizedDue != 'all') {
      if (deadline == null) return false;
      final reference = now ?? DateTime.now();
      if (normalizedDue == 'next_24h') {
        return !deadline.isBefore(reference) &&
            !deadline.isAfter(reference.add(const Duration(hours: 24)));
      }
      final todayStart = DateTime(
        reference.year,
        reference.month,
        reference.day,
      );
      final todayEnd = DateTime(
        reference.year,
        reference.month,
        reference.day,
        23,
        59,
        59,
        999,
      );

      if (normalizedDue == 'overdue') {
        if (!deadline.isBefore(todayStart)) return false;
      } else if (normalizedDue == 'today' || normalizedDue == 'due today') {
        if (deadline.isBefore(todayStart) || deadline.isAfter(todayEnd)) {
          return false;
        }
      } else if (normalizedDue == 'week' || normalizedDue == 'due this week') {
        final local = reference.toLocal();
        final monday = local.day - (local.weekday - DateTime.monday);
        final weekStart = DateTime(local.year, local.month, monday);
        final nextWeekStart = DateTime(local.year, local.month, monday + 7);
        return !deadline.isBefore(weekStart) &&
            deadline.isBefore(nextWeekStart);
      }
    }

    return true;
  }

  // Tạo bản sao với các thuộc tính cập nhật mới
  CardFilterCriteria copyWith({
    String? searchQuery,
    Set<String>? priorities,
    Set<String>? completionStatuses,
    Set<String>? assigneeIds,
    Set<String>? labelIds,
    String? dueDate,
  }) {
    return CardFilterCriteria(
      searchQuery: searchQuery ?? this.searchQuery,
      priorities: priorities ?? this.priorities,
      completionStatuses: completionStatuses ?? this.completionStatuses,
      assigneeIds: assigneeIds ?? this.assigneeIds,
      labelIds: labelIds ?? this.labelIds,
      dueDate: dueDate ?? this.dueDate,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is CardFilterCriteria &&
        other.searchQuery == searchQuery &&
        other.priorities.length == priorities.length &&
        other.priorities.containsAll(priorities) &&
        other.completionStatuses.length == completionStatuses.length &&
        other.completionStatuses.containsAll(completionStatuses) &&
        other.assigneeIds.length == assigneeIds.length &&
        other.assigneeIds.containsAll(assigneeIds) &&
        other.labelIds.length == labelIds.length &&
        other.labelIds.containsAll(labelIds) &&
        other.dueDate == dueDate;
  }

  @override
  int get hashCode => Object.hash(
    searchQuery,
    Object.hashAll(priorities),
    Object.hashAll(completionStatuses),
    Object.hashAll(assigneeIds),
    Object.hashAllUnordered(labelIds),
    dueDate,
  );

  @override
  String toString() {
    return 'CardFilterCriteria(searchQuery: $searchQuery, priorities: $priorities, completionStatuses: $completionStatuses, assigneeIds: $assigneeIds, labelIds: $labelIds, dueDate: $dueDate)';
  }
}

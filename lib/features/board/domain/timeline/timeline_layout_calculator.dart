import '../entities/board_column.dart';
import '../entities/card_dependency.dart';
import '../entities/kanban_card.dart';
import 'dependency_cycle_detector.dart';

enum TimelineScale { day, week, month }

enum TimelineBarStatus { completed, conflict, overdue, inProgress }

class TimelineItem {
  final KanbanCard card;
  final String columnId;
  final String columnTitle;
  final DateTime startDate;
  final DateTime endDate;
  final TimelineBarStatus status;
  final bool isSingleDateMilestone;

  const TimelineItem({
    required this.card,
    required this.columnId,
    required this.columnTitle,
    required this.startDate,
    required this.endDate,
    required this.status,
    required this.isSingleDateMilestone,
  });

  int get durationDays => endDate.difference(startDate).inDays + 1;
}

class TimelineLayoutResult {
  final DateTime rangeStart;
  final DateTime rangeEnd;
  final List<TimelineItem> items;
  final List<KanbanCard> unscheduledCards;
  final List<DependencyConflict> conflicts;
  final Set<String> conflictCardIds;

  const TimelineLayoutResult({
    required this.rangeStart,
    required this.rangeEnd,
    required this.items,
    required this.unscheduledCards,
    required this.conflicts,
    required this.conflictCardIds,
  });

  int get totalDays => rangeEnd.difference(rangeStart).inDays + 1;
}

class TimelineLayoutCalculator {
  static const int _paddingDays = 3;

  const TimelineLayoutCalculator._();

  static TimelineLayoutResult build({
    required List<BoardColumn> columns,
    required List<KanbanCard> cards,
    required List<CardDependency> dependencies,
    DateTime? today,
  }) {
    final now = today ?? DateTime.now();
    final todayDay = _dateOnly(now);

    final activeColumns = columns.where((col) => !col.isArchived).toList()
      ..sort((a, b) => a.position.compareTo(b.position));
    final columnById = <String, BoardColumn>{
      for (final col in activeColumns) col.id: col,
    };
    final columnOrder = <String, int>{
      for (var i = 0; i < activeColumns.length; i++) activeColumns[i].id: i,
    };

    final activeCards = cards
        .where((card) => columnById.containsKey(card.columnId))
        .toList();

    final conflicts = DependencyCycleDetector.findScheduleConflicts(
      cards: activeCards,
      dependencies: dependencies,
    );
    final conflictCardIds = conflicts
        .map((conflict) => conflict.successor.id)
        .toSet();

    final items = <TimelineItem>[];
    final unscheduled = <KanbanCard>[];

    for (final card in activeCards) {
      final rawStart = card.startDate;
      final rawDue = card.dueDate;
      if (rawStart == null && rawDue == null) {
        unscheduled.add(card);
        continue;
      }

      DateTime startDay;
      DateTime endDay;
      bool singleMilestone = false;

      if (rawStart != null && rawDue != null) {
        startDay = _dateOnly(rawStart);
        endDay = _dateOnly(rawDue);
        if (startDay.isAfter(endDay)) {
          startDay = endDay;
        }
      } else if (rawDue != null) {
        startDay = _dateOnly(rawDue);
        endDay = startDay;
        singleMilestone = true;
      } else {
        startDay = _dateOnly(rawStart!);
        endDay = startDay;
        singleMilestone = true;
      }

      final status = _resolveStatus(
        card: card,
        endDay: endDay,
        todayDay: todayDay,
        hasConflict: conflictCardIds.contains(card.id),
      );

      final column = columnById[card.columnId]!;
      items.add(
        TimelineItem(
          card: card,
          columnId: column.id,
          columnTitle: column.title,
          startDate: startDay,
          endDate: endDay,
          status: status,
          isSingleDateMilestone: singleMilestone,
        ),
      );
    }

    items.sort((a, b) {
      final colCmp = (columnOrder[a.columnId] ?? 0).compareTo(
        columnOrder[b.columnId] ?? 0,
      );
      if (colCmp != 0) return colCmp;
      final startCmp = a.startDate.compareTo(b.startDate);
      if (startCmp != 0) return startCmp;
      return a.card.position.compareTo(b.card.position);
    });

    unscheduled.sort((a, b) {
      final colCmp = (columnOrder[a.columnId] ?? 0).compareTo(
        columnOrder[b.columnId] ?? 0,
      );
      if (colCmp != 0) return colCmp;
      return a.position.compareTo(b.position);
    });

    var minDay = todayDay;
    var maxDay = todayDay;
    for (final item in items) {
      if (item.startDate.isBefore(minDay)) minDay = item.startDate;
      if (item.endDate.isAfter(maxDay)) maxDay = item.endDate;
    }

    final rangeStart = minDay.subtract(const Duration(days: _paddingDays));
    final rangeEnd = maxDay.add(const Duration(days: _paddingDays));

    return TimelineLayoutResult(
      rangeStart: rangeStart,
      rangeEnd: rangeEnd,
      items: List<TimelineItem>.unmodifiable(items),
      unscheduledCards: List<KanbanCard>.unmodifiable(unscheduled),
      conflicts: List<DependencyConflict>.unmodifiable(conflicts),
      conflictCardIds: Set<String>.unmodifiable(conflictCardIds),
    );
  }

  static TimelineBarStatus _resolveStatus({
    required KanbanCard card,
    required DateTime endDay,
    required DateTime todayDay,
    required bool hasConflict,
  }) {
    if (card.isCompleted) return TimelineBarStatus.completed;
    if (hasConflict) return TimelineBarStatus.conflict;
    if (endDay.isBefore(todayDay)) return TimelineBarStatus.overdue;
    return TimelineBarStatus.inProgress;
  }

  static DateTime _dateOnly(DateTime value) {
    return DateTime(value.year, value.month, value.day);
  }
}

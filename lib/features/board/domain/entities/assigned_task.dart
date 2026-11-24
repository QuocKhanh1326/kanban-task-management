import 'board.dart';
import 'board_column.dart';
import 'board_member.dart';
import 'kanban_card.dart';

enum TaskDateGroup { overdue, today, upcoming, undated, completed }

class AssignedTask {
  const AssignedTask({
    required this.card,
    required this.board,
    required this.columns,
    this.members = const [],
  });

  final KanbanCard card;
  final Board board;
  final List<BoardColumn> columns;
  final List<BoardMember> members;

  BoardColumn get column =>
      columns.firstWhere((row) => row.id == card.columnId);

  TaskDateGroup dateGroup(DateTime now) {
    if (card.isCompleted) return TaskDateGroup.completed;
    final due = card.dueDate?.toLocal();
    if (due == null) return TaskDateGroup.undated;
    final day = DateTime(due.year, due.month, due.day);
    final local = now.toLocal();
    final today = DateTime(local.year, local.month, local.day);
    if (day.isBefore(today)) return TaskDateGroup.overdue;
    return day == today ? TaskDateGroup.today : TaskDateGroup.upcoming;
  }
}

class MyTasksSnapshot {
  const MyTasksSnapshot({
    this.tasks = const [],
    this.boards = const [],
    this.hasSnapshot = false,
    this.isOffline = false,
  });

  final List<AssignedTask> tasks;
  final List<Board> boards;
  final bool hasSnapshot;
  final bool isOffline;
}

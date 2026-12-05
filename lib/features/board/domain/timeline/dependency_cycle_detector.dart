import '../entities/card_dependency.dart';
import '../entities/kanban_card.dart';

class DependencyConflict {
  final CardDependency dependency;
  final KanbanCard predecessor;
  final KanbanCard successor;
  final int overlapDays;

  const DependencyConflict({
    required this.dependency,
    required this.predecessor,
    required this.successor,
    required this.overlapDays,
  });

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is DependencyConflict &&
        other.dependency == dependency &&
        other.predecessor == predecessor &&
        other.successor == successor &&
        other.overlapDays == overlapDays;
  }

  @override
  int get hashCode => Object.hash(dependency, predecessor, successor, overlapDays);
}

class DependencyCycleDetector {
  const DependencyCycleDetector._();

  static bool wouldCreateCycle({
    required List<CardDependency> existing,
    required String predecessorCardId,
    required String successorCardId,
  }) {
    if (predecessorCardId == successorCardId) {
      return true;
    }

    final adjacency = <String, List<String>>{};
    for (final edge in existing) {
      adjacency.putIfAbsent(edge.predecessorCardId, () => []).add(
        edge.successorCardId,
      );
    }

    final visited = <String>{};
    final stack = <String>[successorCardId];

    while (stack.isNotEmpty) {
      final current = stack.removeLast();
      if (current == predecessorCardId) {
        return true;
      }
      if (!visited.add(current)) {
        continue;
      }
      final nextNodes = adjacency[current];
      if (nextNodes != null) {
        stack.addAll(nextNodes);
      }
    }

    return false;
  }

  static Set<String> blockedPredecessorIds({
    required String targetCardId,
    required List<CardDependency> existing,
  }) {
    final blocked = <String>{targetCardId};
    final candidatePool = <String>{};

    for (final edge in existing) {
      candidatePool.add(edge.predecessorCardId);
      candidatePool.add(edge.successorCardId);
      if (edge.successorCardId == targetCardId) {
        blocked.add(edge.predecessorCardId);
      }
    }

    for (final candidateId in candidatePool) {
      if (blocked.contains(candidateId)) continue;
      if (wouldCreateCycle(
        existing: existing,
        predecessorCardId: candidateId,
        successorCardId: targetCardId,
      )) {
        blocked.add(candidateId);
      }
    }

    return blocked;
  }

  static List<DependencyConflict> findScheduleConflicts({
    required List<KanbanCard> cards,
    required List<CardDependency> dependencies,
  }) {
    final cardById = <String, KanbanCard>{
      for (final card in cards) card.id: card,
    };
    final conflicts = <DependencyConflict>[];

    for (final dependency in dependencies) {
      final predecessor = cardById[dependency.predecessorCardId];
      final successor = cardById[dependency.successorCardId];
      if (predecessor == null || successor == null) continue;

      final predDue = predecessor.dueDate;
      final succStart = successor.startDate;
      if (predDue == null || succStart == null) continue;

      final predEndDay = DateTime(predDue.year, predDue.month, predDue.day);
      final succStartDay = DateTime(
        succStart.year,
        succStart.month,
        succStart.day,
      );

      if (succStartDay.isBefore(predEndDay)) {
        conflicts.add(
          DependencyConflict(
            dependency: dependency,
            predecessor: predecessor,
            successor: successor,
            overlapDays: predEndDay.difference(succStartDay).inDays,
          ),
        );
      }
    }

    return conflicts;
  }
}

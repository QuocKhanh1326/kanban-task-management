import '../../domain/entities/kanban_card.dart';

abstract class CardEvent {
  const CardEvent();
}

class CardsFetchRequested extends CardEvent {
  final String boardId;
  final bool silent;

  const CardsFetchRequested(this.boardId, {this.silent = false});
}

class CardQuickCreated extends CardEvent {
  final String boardId;
  final String columnId;
  final String title;
  final double? position;

  const CardQuickCreated({
    required this.boardId,
    required this.columnId,
    required this.title,
    this.position,
  });
}

class CardMoved extends CardEvent {
  final String cardId;
  final String targetColumnId;
  final double? newPosition;
  final int? targetIndex;
  final String boardId;

  const CardMoved({
    required this.cardId,
    required this.targetColumnId,
    this.newPosition,
    this.targetIndex,
    required this.boardId,
  }) : assert((newPosition == null) != (targetIndex == null));
}

class CardUpdated extends CardEvent {
  final KanbanCard card;
  final String boardId;
  final KanbanCard? base;

  const CardUpdated({required this.card, required this.boardId, this.base});
}

class CardDeleted extends CardEvent {
  final String cardId;
  final String boardId;

  const CardDeleted({required this.cardId, required this.boardId});
}

class CardDragStateChanged extends CardEvent {
  final bool isDragging;

  const CardDragStateChanged(this.isDragging);
}

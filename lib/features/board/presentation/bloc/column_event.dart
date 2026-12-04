abstract class ColumnEvent {
  const ColumnEvent();
}

class ColumnFetchRequested extends ColumnEvent {
  final String boardId;
  final bool silent;

  const ColumnFetchRequested(this.boardId, {this.silent = false});
}

typedef ColumnsFetchRequested = ColumnFetchRequested;

class ColumnCreateSubmitted extends ColumnEvent {
  final String boardId;
  final String title;
  final double? position;

  const ColumnCreateSubmitted({
    required this.boardId,
    required this.title,
    this.position,
  });
}

class ColumnUpdateTitleSubmitted extends ColumnEvent {
  final String columnId;
  final String newTitle;
  final String boardId;

  const ColumnUpdateTitleSubmitted({
    required this.columnId,
    required this.newTitle,
    required this.boardId,
  });
}

class ColumnDeleteSubmitted extends ColumnEvent {
  final String columnId;
  final String boardId;

  const ColumnDeleteSubmitted({required this.columnId, required this.boardId});
}

class ColumnArchiveSubmitted extends ColumnEvent {
  const ColumnArchiveSubmitted(this.columnId, this.isArchived);

  final String columnId;
  final bool isArchived;
}

class ColumnMoved extends ColumnEvent {
  final String columnId;
  final double? newPosition;
  final int? targetIndex;
  final String boardId;

  const ColumnMoved({
    required this.columnId,
    this.newPosition,
    this.targetIndex,
    required this.boardId,
  }) : assert((newPosition == null) != (targetIndex == null));
}

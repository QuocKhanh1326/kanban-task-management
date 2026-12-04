import '../../domain/entities/board.dart';

abstract class BoardEvent {
  const BoardEvent();
}

class BoardFetchListRequested extends BoardEvent {
  final bool silent;
  final bool localOnly;
  const BoardFetchListRequested({this.silent = false, this.localOnly = false});
}

class BoardCreateSubmitted extends BoardEvent {
  final String title;
  final String? description;
  final String backgroundColor;
  final bool isPrivate;

  const BoardCreateSubmitted({
    required this.title,
    this.description,
    this.backgroundColor = '#6366F1',
    this.isPrivate = false,
  });
}

class BoardUpdateSubmitted extends BoardEvent {
  final Board board;

  const BoardUpdateSubmitted(this.board);
}

class BoardArchiveSubmitted extends BoardEvent {
  final String boardId;
  final bool isArchived;

  const BoardArchiveSubmitted({
    required this.boardId,
    required this.isArchived,
  });
}

class BoardDeleteRequested extends BoardEvent {
  final String boardId;

  const BoardDeleteRequested(this.boardId);
}

class BoardStarToggled extends BoardEvent {
  final String boardId;
  const BoardStarToggled(this.boardId);
}

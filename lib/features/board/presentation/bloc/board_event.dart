import '../../domain/entities/board.dart';

// Cac su kien tuong tac voi BoardBloc
abstract class BoardEvent {
  const BoardEvent();
}

// Yêu cầu nạp danh sách bảng của người dùng
class BoardFetchListRequested extends BoardEvent {
  final bool silent;
  final bool localOnly;
  const BoardFetchListRequested({this.silent = false, this.localOnly = false});
}

// Yêu cầu tạo bảng Kanban mới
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

// Yêu cầu cập nhật thông tin bảng
class BoardUpdateSubmitted extends BoardEvent {
  final Board board;

  const BoardUpdateSubmitted(this.board);
}

// Yêu cầu lưu trữ hoặc mở lại bảng
class BoardArchiveSubmitted extends BoardEvent {
  final String boardId;
  final bool isArchived;

  const BoardArchiveSubmitted({
    required this.boardId,
    required this.isArchived,
  });
}

// Yêu cầu xóa vĩnh viễn bảng Kanban
class BoardDeleteRequested extends BoardEvent {
  final String boardId;

  const BoardDeleteRequested(this.boardId);
}

/// Gắn hoặc gỡ dấu sao chỉ lưu theo tài khoản trên thiết bị.
class BoardStarToggled extends BoardEvent {
  final String boardId;
  const BoardStarToggled(this.boardId);
}

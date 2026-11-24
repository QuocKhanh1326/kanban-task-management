// Cac su kien tuong tac voi ColumnBloc
abstract class ColumnEvent {
  const ColumnEvent();
}

// Yêu cầu tải danh sách các cột của một bảng (hỗ trợ silent refresh từ WebSocket Realtime)
class ColumnFetchRequested extends ColumnEvent {
  final String boardId;
  final bool silent;

  const ColumnFetchRequested(this.boardId, {this.silent = false});
}

// Bí danh cho ColumnFetchRequested để hỗ trợ cú pháp số nhiều ColumnsFetchRequested
typedef ColumnsFetchRequested = ColumnFetchRequested;

// Yêu cầu tạo cột mới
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

// Yêu cầu đổi tên cột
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

// Yêu cầu xóa cột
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

// Yêu cầu kéo thả thay đổi vị trí cột (Column Drag & Drop)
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

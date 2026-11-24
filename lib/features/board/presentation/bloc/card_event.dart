import '../../domain/entities/kanban_card.dart';

// Các sự kiện tương tác với CardBloc
abstract class CardEvent {
  const CardEvent();
}

// Yêu cầu tải toàn bộ thẻ công việc của bảng (hỗ trợ silent refresh không gây nháy loading)
class CardsFetchRequested extends CardEvent {
  final String boardId;
  final bool silent;

  const CardsFetchRequested(this.boardId, {this.silent = false});
}

// Yêu cầu tạo thẻ nhanh ở chân cột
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

// Yêu cầu kéo - thả thẻ (di chuyển thẻ trong cùng cột hoặc sang cột khác)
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

// Yêu cầu cập nhật thông tin chi tiết thẻ
class CardUpdated extends CardEvent {
  final KanbanCard card;
  final String boardId;
  final KanbanCard? base;

  const CardUpdated({required this.card, required this.boardId, this.base});
}

// Yêu cầu xóa thẻ công việc
class CardDeleted extends CardEvent {
  final String cardId;
  final String boardId;

  const CardDeleted({required this.cardId, required this.boardId});
}

// Thay đổi trạng thái đang kéo thẻ để chống xung đột với WebSocket Realtime
class CardDragStateChanged extends CardEvent {
  final bool isDragging;

  const CardDragStateChanged(this.isDragging);
}

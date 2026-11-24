import '../../domain/entities/board_label.dart';

// Các sự kiện nghiệp vụ quản lý Nhãn phân loại (LabelEvent)
abstract class LabelEvent {
  const LabelEvent();
}

// Yêu cầu tải danh sách nhãn theo Bảng
class LabelsRequested extends LabelEvent {
  final String boardId;

  final bool silent;
  const LabelsRequested({required this.boardId, this.silent = false});
}

// Tạo mới nhãn phân loại cho Bảng
class LabelCreateSubmitted extends LabelEvent {
  final String boardId;
  final String name;
  final String colorHex;

  const LabelCreateSubmitted({
    required this.boardId,
    required this.name,
    required this.colorHex,
  });
}

// Cập nhật thông tin nhãn (Tên hoặc mã màu)
class LabelUpdateSubmitted extends LabelEvent {
  final String labelId;
  final String boardId;
  final String name;
  final String colorHex;

  const LabelUpdateSubmitted({
    required this.labelId,
    required this.boardId,
    required this.name,
    required this.colorHex,
  });
}

// Xóa nhãn khỏi Bảng
class LabelDeleteSubmitted extends LabelEvent {
  final String labelId;
  final String boardId;

  const LabelDeleteSubmitted({required this.labelId, required this.boardId});
}

// Gán nhãn vào thẻ công việc
class LabelAssignSubmitted extends LabelEvent {
  final String cardId;
  final String labelId;
  final BoardLabel label;

  const LabelAssignSubmitted({
    required this.cardId,
    required this.labelId,
    required this.label,
  });
}

// Gỡ nhãn khỏi thẻ công việc
class LabelRemoveSubmitted extends LabelEvent {
  final String cardId;
  final String labelId;

  const LabelRemoveSubmitted({required this.cardId, required this.labelId});
}

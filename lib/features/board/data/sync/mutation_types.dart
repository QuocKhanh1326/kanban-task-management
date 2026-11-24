/// Định nghĩa các loại đột biến thao tác dữ liệu ngoại tuyến trong KBoard.
enum MutationType {
  // Tạo bảng cha trước khi đồng bộ cột và thẻ.
  createBoard,
  // Thao tác Thẻ công việc (Cards)
  createCard,
  updateCard,
  moveCard,
  deleteCard,

  // Thao tác Cột quy trình (Columns)
  createColumn,
  updateColumn,
  moveColumn,
  deleteColumn,

  // Thao tác Nhiệm vụ con (Subtasks)
  createChecklist,
  updateChecklist,
  deleteChecklist,
  createSubtask,
  updateSubtask,
  deleteSubtask,

  // Thao tác Bình luận (Comments)
  createComment,
  deleteComment,

  createLabel,

  // Thao tác Nhãn và Phân công thành viên (Labels & Members)
  addLabel,
  removeLabel,
  assignUser,
  unassignUser;

  /// Chuyển đổi từ chuỗi lưu trong cơ sở dữ liệu sang MutationType an toàn
  static MutationType fromString(String value) {
    final trimmed = value.trim();
    for (final type in MutationType.values) {
      if (type.name.toLowerCase() == trimmed.toLowerCase()) {
        return type;
      }
    }

    // Hỗ trợ tương thích ngược với các chuỗi viết hoa hoặc dạng snake_case
    final lower = trimmed.toLowerCase();
    switch (lower) {
      case 'create_board':
        return MutationType.createBoard;
      case 'create':
      case 'create_card':
        return MutationType.createCard;
      case 'update':
      case 'update_card':
        return MutationType.updateCard;
      case 'move':
      case 'move_card':
        return MutationType.moveCard;
      case 'delete':
      case 'delete_card':
        return MutationType.deleteCard;
      case 'create_column':
        return MutationType.createColumn;
      case 'update_column':
        return MutationType.updateColumn;
      case 'move_column':
        return MutationType.moveColumn;
      case 'delete_column':
        return MutationType.deleteColumn;
      case 'create_checklist':
        return MutationType.createChecklist;
      case 'update_checklist':
        return MutationType.updateChecklist;
      case 'delete_checklist':
        return MutationType.deleteChecklist;
      case 'create_subtask':
        return MutationType.createSubtask;
      case 'update_subtask':
        return MutationType.updateSubtask;
      case 'delete_subtask':
        return MutationType.deleteSubtask;
      case 'create_comment':
        return MutationType.createComment;
      case 'delete_comment':
        return MutationType.deleteComment;
      case 'create_label':
        return MutationType.createLabel;
      case 'add_label':
        return MutationType.addLabel;
      case 'remove_label':
        return MutationType.removeLabel;
      case 'assign_user':
        return MutationType.assignUser;
      case 'unassign_user':
        return MutationType.unassignUser;
      default:
        throw ArgumentError('Không nhận diện được loại đột biến: $value');
    }
  }

  /// Chuyển đổi an toàn không ném ngoại lệ
  static MutationType? tryFromString(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    try {
      return fromString(value);
    } catch (_) {
      return null;
    }
  }

  /// Chuyển đổi sang chuỗi chuẩn lưu trữ vào cơ sở dữ liệu SQLite
  String toDbString() => name;

  /// Kiểm tra xem có phải thao tác tạo mới hay không
  bool get isCreate =>
      this == MutationType.createBoard ||
      this == MutationType.createCard ||
      this == MutationType.createColumn ||
      this == MutationType.createChecklist ||
      this == MutationType.createSubtask ||
      this == MutationType.createComment ||
      this == MutationType.createLabel;

  /// Kiểm tra xem có phải thao tác cập nhật hay không
  bool get isUpdate =>
      this == MutationType.updateCard ||
      this == MutationType.updateColumn ||
      this == MutationType.updateChecklist ||
      this == MutationType.updateSubtask;

  /// Kiểm tra xem có phải thao tác di chuyển vị trí hay không
  bool get isMove =>
      this == MutationType.moveCard || this == MutationType.moveColumn;

  /// Kiểm tra xem có phải thao tác xóa hay không
  bool get isDelete =>
      this == MutationType.deleteCard ||
      this == MutationType.deleteColumn ||
      this == MutationType.deleteChecklist ||
      this == MutationType.deleteSubtask ||
      this == MutationType.deleteComment;
}

/// Trạng thái xử lý của một đột biến trong hàng đợi ngoại tuyến
enum MutationStatus {
  pending,
  syncing,
  failed;

  /// Chuyển đổi từ chuỗi lưu trong CSDL sang MutationStatus
  static MutationStatus fromString(String value) {
    final trimmed = value.trim();
    for (final status in MutationStatus.values) {
      if (status.name.toLowerCase() == trimmed.toLowerCase()) {
        return status;
      }
    }
    return MutationStatus.pending;
  }

  /// Chuyển đổi an toàn không ném ngoại lệ
  static MutationStatus? tryFromString(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    for (final status in MutationStatus.values) {
      if (status.name.toLowerCase() == value.trim().toLowerCase()) {
        return status;
      }
    }
    return null;
  }

  /// Chuyển đổi sang chuỗi chuẩn lưu trữ vào CSDL
  String toDbString() => name;
}

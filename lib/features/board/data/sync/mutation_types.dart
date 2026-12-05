enum MutationType {
  createBoard,
  createCard,
  updateCard,
  moveCard,
  deleteCard,

  createColumn,
  updateColumn,
  moveColumn,
  deleteColumn,

  createChecklist,
  updateChecklist,
  deleteChecklist,
  createSubtask,
  updateSubtask,
  deleteSubtask,

  createComment,
  deleteComment,

  createLabel,

  addLabel,
  removeLabel,
  assignUser,
  unassignUser,

  addCardDependency,
  removeCardDependency;

  static MutationType fromString(String value) {
    final trimmed = value.trim();
    for (final type in MutationType.values) {
      if (type.name.toLowerCase() == trimmed.toLowerCase()) {
        return type;
      }
    }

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
      case 'add_card_dependency':
        return MutationType.addCardDependency;
      case 'remove_card_dependency':
        return MutationType.removeCardDependency;
      default:
        throw ArgumentError('Không nhận diện được loại đột biến: $value');
    }
  }

  static MutationType? tryFromString(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    try {
      return fromString(value);
    } catch (_) {
      return null;
    }
  }

  String toDbString() => name;

  bool get isCreate =>
      this == MutationType.createBoard ||
      this == MutationType.createCard ||
      this == MutationType.createColumn ||
      this == MutationType.createChecklist ||
      this == MutationType.createSubtask ||
      this == MutationType.createComment ||
      this == MutationType.createLabel;

  bool get isUpdate =>
      this == MutationType.updateCard ||
      this == MutationType.updateColumn ||
      this == MutationType.updateChecklist ||
      this == MutationType.updateSubtask;

  bool get isMove =>
      this == MutationType.moveCard || this == MutationType.moveColumn;

  bool get isDelete =>
      this == MutationType.deleteCard ||
      this == MutationType.deleteColumn ||
      this == MutationType.deleteChecklist ||
      this == MutationType.deleteSubtask ||
      this == MutationType.deleteComment;
}

enum MutationStatus {
  pending,
  syncing,
  failed;

  static MutationStatus fromString(String value) {
    final trimmed = value.trim();
    for (final status in MutationStatus.values) {
      if (status.name.toLowerCase() == trimmed.toLowerCase()) {
        return status;
      }
    }
    return MutationStatus.pending;
  }

  static MutationStatus? tryFromString(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    for (final status in MutationStatus.values) {
      if (status.name.toLowerCase() == value.trim().toLowerCase()) {
        return status;
      }
    }
    return null;
  }

  String toDbString() => name;
}

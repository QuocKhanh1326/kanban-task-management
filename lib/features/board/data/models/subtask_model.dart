import '../../domain/entities/card_subtask.dart';

// Mô hình dữ liệu Công việc phụ (Subtask / Checklist item)
class SubtaskModel {
  final String id;
  final String cardId;
  final String title;
  final String? checklistId;
  final bool isCompleted;
  final double position;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const SubtaskModel({
    required this.id,
    required this.cardId,
    required this.title,
    this.checklistId,
    this.isCompleted = false,
    required this.position,
    this.createdAt,
    this.updatedAt,
  });

  // Chuyển đổi từ Map JSON của Supabase PostgREST
  factory SubtaskModel.fromMap(Map<String, dynamic> map) {
    return SubtaskModel(
      id: map['id'] as String,
      cardId: map['card_id'] as String,
      title: map['title'] as String,
      checklistId: map['checklist_id'] as String?,
      isCompleted: map['is_completed'] as bool? ?? false,
      position: (map['position'] as num?)?.toDouble() ?? 65536.0,
      createdAt: map['created_at'] != null
          ? DateTime.tryParse(map['created_at'] as String)
          : null,
      updatedAt: map['updated_at'] != null
          ? DateTime.tryParse(map['updated_at'] as String)
          : null,
    );
  }

  // Chuyển đổi sang Map JSON để lưu trữ vào Supabase
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'card_id': cardId,
      'title': title,
      if (checklistId != null) 'checklist_id': checklistId,
      'is_completed': isCompleted,
      'position': position,
      if (createdAt != null) 'created_at': createdAt!.toIso8601String(),
      if (updatedAt != null) 'updated_at': updatedAt!.toIso8601String(),
    };
  }

  // Chuyển đổi sang Map để lưu trữ vào SQLite cục bộ (local_subtasks)
  Map<String, dynamic> toLocalMap() {
    return {
      'id': id,
      'card_id': cardId,
      'title': title,
      if (checklistId != null) 'checklist_id': checklistId,
      'is_completed': isCompleted ? 1 : 0,
      'position': position,
      'created_at': createdAt?.toIso8601String(),
      'updated_at': updatedAt?.toIso8601String(),
    };
  }

  // Khởi tạo từ Map đọc từ SQLite cục bộ (local_subtasks)
  factory SubtaskModel.fromLocalMap(Map<String, dynamic> map) {
    return SubtaskModel(
      id: map['id'] as String,
      cardId: map['card_id'] as String? ?? '',
      title: map['title'] as String? ?? '',
      checklistId: map['checklist_id'] as String?,
      isCompleted: (map['is_completed'] == 1 || map['is_completed'] == true),
      position: (map['position'] as num?)?.toDouble() ?? 65536.0,
      createdAt: map['created_at'] != null
          ? DateTime.tryParse(map['created_at'] as String)
          : null,
      updatedAt: map['updated_at'] != null
          ? DateTime.tryParse(map['updated_at'] as String)
          : null,
    );
  }

  // Tạo bản sao đối tượng với các thuộc tính cập nhật linh hoạt
  SubtaskModel copyWith({
    String? id,
    String? cardId,
    String? title,
    bool? isCompleted,
    double? position,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return SubtaskModel(
      id: id ?? this.id,
      cardId: cardId ?? this.cardId,
      title: title ?? this.title,
      checklistId: checklistId,
      isCompleted: isCompleted ?? this.isCompleted,
      position: position ?? this.position,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is SubtaskModel &&
        other.id == id &&
        other.cardId == cardId &&
        other.title == title &&
        other.checklistId == checklistId &&
        other.isCompleted == isCompleted &&
        other.position == position;
  }

  @override
  int get hashCode =>
      Object.hash(id, cardId, title, checklistId, isCompleted, position);

  CardSubtask toEntity() => CardSubtask(
    id: id,
    cardId: cardId,
    title: title,
    checklistId: checklistId,
    isCompleted: isCompleted,
    position: position,
    createdAt: createdAt,
    updatedAt: updatedAt,
  );

  factory SubtaskModel.fromEntity(CardSubtask task) => SubtaskModel(
    id: task.id,
    cardId: task.cardId,
    title: task.title,
    checklistId: task.checklistId,
    isCompleted: task.isCompleted,
    position: task.position,
    createdAt: task.createdAt,
    updatedAt: task.updatedAt,
  );
}

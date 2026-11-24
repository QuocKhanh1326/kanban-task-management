import '../../domain/entities/board_label.dart';

// Mô hình dữ liệu Nhãn phân loại (Label) tương thích bảng public.labels
class LabelModel {
  final String id;
  final String boardId;
  final String name;
  final String colorHex;
  final DateTime? createdAt;

  const LabelModel({
    required this.id,
    required this.boardId,
    required this.name,
    required this.colorHex,
    this.createdAt,
  });

  // Chuyển đổi từ Map JSON của Supabase PostgREST
  factory LabelModel.fromMap(Map<String, dynamic> map) {
    return LabelModel(
      id: map['id'] as String,
      boardId: (map['board_id'] ?? '') as String,
      name: (map['name'] ?? '') as String,
      colorHex: (map['color_hex'] ?? '#6366F1') as String,
      createdAt: map['created_at'] != null
          ? DateTime.tryParse(map['created_at'] as String)
          : null,
    );
  }

  // Chuyển đổi sang Map JSON để INSERT hoặc UPDATE vào Supabase
  Map<String, dynamic> toMap() {
    return {'id': id, 'board_id': boardId, 'name': name, 'color_hex': colorHex};
  }

  // Chuyển đổi sang Map để lưu trữ vào SQLite cục bộ (local_labels)
  Map<String, dynamic> toLocalMap() {
    return {
      'id': id,
      'board_id': boardId,
      'name': name,
      'color_hex': colorHex,
      'created_at': createdAt?.toIso8601String(),
    };
  }

  // Khởi tạo từ Map đọc từ SQLite cục bộ (local_labels)
  factory LabelModel.fromLocalMap(Map<String, dynamic> map) {
    return LabelModel(
      id: map['id'] as String,
      boardId: (map['board_id'] ?? '') as String,
      name: (map['name'] ?? '') as String,
      colorHex: (map['color_hex'] ?? '#6366F1') as String,
      createdAt: map['created_at'] != null
          ? DateTime.tryParse(map['created_at'] as String)
          : null,
    );
  }

  // Tạo bản sao cập nhật linh hoạt
  LabelModel copyWith({
    String? id,
    String? boardId,
    String? name,
    String? colorHex,
    DateTime? createdAt,
  }) {
    return LabelModel(
      id: id ?? this.id,
      boardId: boardId ?? this.boardId,
      name: name ?? this.name,
      colorHex: colorHex ?? this.colorHex,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is LabelModel &&
        other.id == id &&
        other.boardId == boardId &&
        other.name == name &&
        other.colorHex == colorHex;
  }

  @override
  int get hashCode =>
      id.hashCode ^ boardId.hashCode ^ name.hashCode ^ colorHex.hashCode;

  BoardLabel toEntity() => BoardLabel(
    id: id,
    boardId: boardId,
    name: name,
    colorHex: colorHex,
    createdAt: createdAt,
  );

  factory LabelModel.fromEntity(BoardLabel label) => LabelModel(
    id: label.id,
    boardId: label.boardId,
    name: label.name,
    colorHex: label.colorHex,
    createdAt: label.createdAt,
  );
}

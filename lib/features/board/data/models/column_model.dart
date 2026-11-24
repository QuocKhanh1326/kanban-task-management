import '../../domain/entities/board_column.dart';

// Mô hình dữ liệu cột trạng thái ánh xạ bảng public.columns
class ColumnModel {
  final String id;
  final String boardId;
  final String title;
  final double position;
  final bool isArchived;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final int cardsCount;

  const ColumnModel({
    required this.id,
    required this.boardId,
    required this.title,
    required this.position,
    this.isArchived = false,
    this.createdAt,
    this.updatedAt,
    this.cardsCount = 0,
  });

  // Chuyển đổi từ bản ghi JSON của Supabase PostgREST
  factory ColumnModel.fromMap(Map<String, dynamic> map) {
    return ColumnModel(
      id: map['id'] as String,
      boardId: map['board_id'] as String? ?? '',
      title: map['title'] as String? ?? 'Untitled Column',
      position: (map['position'] as num?)?.toDouble() ?? 1000.0,
      isArchived: map['is_archived'] as bool? ?? false,
      createdAt: map['created_at'] != null
          ? DateTime.tryParse(map['created_at'] as String)
          : null,
      updatedAt: map['updated_at'] != null
          ? DateTime.tryParse(map['updated_at'] as String)
          : null,
      cardsCount: map['cards_count'] as int? ?? 0,
    );
  }

  // Chuyển đổi sang Map JSON để gửi lên Supabase
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'board_id': boardId,
      'title': title,
      'position': position,
      'is_archived': isArchived,
    };
  }

  // Chuyển đổi sang Map để lưu trữ vào SQLite cục bộ (local_columns)
  Map<String, dynamic> toLocalMap() {
    return {
      'id': id,
      'board_id': boardId,
      'title': title,
      'position': position,
      'is_archived': isArchived ? 1 : 0,
      'created_at': createdAt?.toIso8601String(),
      'updated_at': updatedAt?.toIso8601String(),
    };
  }

  // Khởi tạo từ Map đọc từ SQLite cục bộ (local_columns)
  factory ColumnModel.fromLocalMap(Map<String, dynamic> map) {
    return ColumnModel(
      id: map['id'] as String,
      boardId: map['board_id'] as String? ?? '',
      title: map['title'] as String? ?? 'Untitled Column',
      position: (map['position'] as num?)?.toDouble() ?? 1000.0,
      isArchived: (map['is_archived'] == 1 || map['is_archived'] == true),
      createdAt: map['created_at'] != null
          ? DateTime.tryParse(map['created_at'] as String)
          : null,
      updatedAt: map['updated_at'] != null
          ? DateTime.tryParse(map['updated_at'] as String)
          : null,
      cardsCount: (map['cards_count'] as int?) ?? 0,
    );
  }

  // Sao chép bản ghi với các thuộc tính cập nhật
  ColumnModel copyWith({
    String? id,
    String? boardId,
    String? title,
    double? position,
    bool? isArchived,
    DateTime? createdAt,
    DateTime? updatedAt,
    int? cardsCount,
  }) {
    return ColumnModel(
      id: id ?? this.id,
      boardId: boardId ?? this.boardId,
      title: title ?? this.title,
      position: position ?? this.position,
      isArchived: isArchived ?? this.isArchived,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      cardsCount: cardsCount ?? this.cardsCount,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ColumnModel &&
        other.id == id &&
        other.boardId == boardId &&
        other.title == title &&
        other.position == position;
  }

  @override
  int get hashCode {
    return id.hashCode ^ boardId.hashCode ^ title.hashCode ^ position.hashCode;
  }

  BoardColumn toEntity() => BoardColumn(
    id: id,
    boardId: boardId,
    title: title,
    position: position,
    isArchived: isArchived,
    createdAt: createdAt,
    updatedAt: updatedAt,
    cardsCount: cardsCount,
  );
}

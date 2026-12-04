import '../../domain/entities/board_label.dart';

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

  Map<String, dynamic> toMap() {
    return {'id': id, 'board_id': boardId, 'name': name, 'color_hex': colorHex};
  }

  Map<String, dynamic> toLocalMap() {
    return {
      'id': id,
      'board_id': boardId,
      'name': name,
      'color_hex': colorHex,
      'created_at': createdAt?.toIso8601String(),
    };
  }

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

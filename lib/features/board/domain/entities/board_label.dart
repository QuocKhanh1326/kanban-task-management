class BoardLabel {
  final String id;
  final String boardId;
  final String name;
  final String colorHex;
  final DateTime? createdAt;

  const BoardLabel({
    required this.id,
    required this.boardId,
    required this.name,
    required this.colorHex,
    this.createdAt,
  });
  BoardLabel copyWith({
    String? id,
    String? boardId,
    String? name,
    String? colorHex,
    DateTime? createdAt,
  }) {
    return BoardLabel(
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
    return other is BoardLabel &&
        other.id == id &&
        other.boardId == boardId &&
        other.name == name &&
        other.colorHex == colorHex;
  }

  @override
  int get hashCode =>
      id.hashCode ^ boardId.hashCode ^ name.hashCode ^ colorHex.hashCode;
}

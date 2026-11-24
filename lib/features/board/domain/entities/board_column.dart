/// Dữ liệu nghiệp vụ; ánh xạ lưu trữ thuộc lớp dữ liệu.
class BoardColumn {
  final String id;
  final String boardId;
  final String title;
  final double position;
  final bool isArchived;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final int cardsCount;

  const BoardColumn({
    required this.id,
    required this.boardId,
    required this.title,
    required this.position,
    this.isArchived = false,
    this.createdAt,
    this.updatedAt,
    this.cardsCount = 0,
  });
  BoardColumn copyWith({
    String? id,
    String? boardId,
    String? title,
    double? position,
    bool? isArchived,
    DateTime? createdAt,
    DateTime? updatedAt,
    int? cardsCount,
  }) {
    return BoardColumn(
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
    return other is BoardColumn &&
        other.id == id &&
        other.boardId == boardId &&
        other.title == title &&
        other.position == position &&
        other.isArchived == isArchived;
  }

  @override
  int get hashCode => Object.hash(id, boardId, title, position, isArchived);
}

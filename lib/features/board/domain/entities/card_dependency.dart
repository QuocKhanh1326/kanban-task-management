class CardDependency {
  final String id;
  final String boardId;
  final String predecessorCardId;
  final String successorCardId;
  final String? createdBy;
  final DateTime? createdAt;

  const CardDependency({
    required this.id,
    required this.boardId,
    required this.predecessorCardId,
    required this.successorCardId,
    this.createdBy,
    this.createdAt,
  });

  CardDependency copyWith({
    String? id,
    String? boardId,
    String? predecessorCardId,
    String? successorCardId,
    String? createdBy,
    DateTime? createdAt,
  }) {
    return CardDependency(
      id: id ?? this.id,
      boardId: boardId ?? this.boardId,
      predecessorCardId: predecessorCardId ?? this.predecessorCardId,
      successorCardId: successorCardId ?? this.successorCardId,
      createdBy: createdBy ?? this.createdBy,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is CardDependency &&
        other.id == id &&
        other.boardId == boardId &&
        other.predecessorCardId == predecessorCardId &&
        other.successorCardId == successorCardId &&
        other.createdBy == createdBy &&
        other.createdAt == createdAt;
  }

  @override
  int get hashCode => Object.hash(
    id,
    boardId,
    predecessorCardId,
    successorCardId,
    createdBy,
    createdAt,
  );
}

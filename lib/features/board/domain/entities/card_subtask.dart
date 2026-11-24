typedef CardChecklist = ({String id, String title});

class CardSubtask {
  final String id;
  final String cardId;
  final String title;
  final String? checklistId;
  final bool isCompleted;
  final double position;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const CardSubtask({
    required this.id,
    required this.cardId,
    required this.title,
    this.checklistId,
    this.isCompleted = false,
    required this.position,
    this.createdAt,
    this.updatedAt,
  });

  // Tạo bản sao đối tượng với các thuộc tính cập nhật linh hoạt
  CardSubtask copyWith({
    String? id,
    String? cardId,
    String? title,
    String? checklistId,
    bool? isCompleted,
    double? position,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return CardSubtask(
      id: id ?? this.id,
      cardId: cardId ?? this.cardId,
      title: title ?? this.title,
      checklistId: checklistId ?? this.checklistId,
      isCompleted: isCompleted ?? this.isCompleted,
      position: position ?? this.position,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is CardSubtask &&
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
}

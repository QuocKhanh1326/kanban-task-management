class CardAssigneeModel {
  final String id;
  final String cardId;
  final String userId;
  final DateTime? assignedAt;

  const CardAssigneeModel({
    required this.id,
    required this.cardId,
    required this.userId,
    this.assignedAt,
  });

  factory CardAssigneeModel.fromMap(Map<String, dynamic> map) {
    return CardAssigneeModel(
      id: map['id'] as String? ?? '',
      cardId: map['card_id'] as String? ?? '',
      userId: map['user_id'] as String? ?? '',
      assignedAt: map['assigned_at'] != null
          ? DateTime.tryParse(map['assigned_at'] as String)
          : null,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'card_id': cardId,
      'user_id': userId,
      if (assignedAt != null) 'assigned_at': assignedAt!.toIso8601String(),
    };
  }

  Map<String, dynamic> toLocalMap() {
    return {
      'id': id,
      'card_id': cardId,
      'user_id': userId,
      'assigned_at': assignedAt?.toIso8601String(),
    };
  }

  factory CardAssigneeModel.fromLocalMap(Map<String, dynamic> map) {
    return CardAssigneeModel(
      id: map['id'] as String? ?? '',
      cardId: map['card_id'] as String? ?? '',
      userId: map['user_id'] as String? ?? '',
      assignedAt: map['assigned_at'] != null
          ? DateTime.tryParse(map['assigned_at'] as String)
          : null,
    );
  }

  CardAssigneeModel copyWith({
    String? id,
    String? cardId,
    String? userId,
    DateTime? assignedAt,
  }) {
    return CardAssigneeModel(
      id: id ?? this.id,
      cardId: cardId ?? this.cardId,
      userId: userId ?? this.userId,
      assignedAt: assignedAt ?? this.assignedAt,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is CardAssigneeModel &&
        other.id == id &&
        other.cardId == cardId &&
        other.userId == userId &&
        other.assignedAt == assignedAt;
  }

  @override
  int get hashCode => Object.hash(id, cardId, userId, assignedAt);
}

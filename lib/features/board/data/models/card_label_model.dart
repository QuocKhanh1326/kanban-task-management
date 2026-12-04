class CardLabelModel {
  final String id;
  final String cardId;
  final String labelId;

  const CardLabelModel({
    required this.id,
    required this.cardId,
    required this.labelId,
  });

  factory CardLabelModel.fromMap(Map<String, dynamic> map) {
    return CardLabelModel(
      id: map['id'] as String? ?? '',
      cardId: map['card_id'] as String? ?? '',
      labelId: map['label_id'] as String? ?? '',
    );
  }

  Map<String, dynamic> toMap() {
    return {'id': id, 'card_id': cardId, 'label_id': labelId};
  }

  Map<String, dynamic> toLocalMap() {
    return {'id': id, 'card_id': cardId, 'label_id': labelId};
  }

  factory CardLabelModel.fromLocalMap(Map<String, dynamic> map) {
    return CardLabelModel(
      id: map['id'] as String? ?? '',
      cardId: map['card_id'] as String? ?? '',
      labelId: map['label_id'] as String? ?? '',
    );
  }

  CardLabelModel copyWith({String? id, String? cardId, String? labelId}) {
    return CardLabelModel(
      id: id ?? this.id,
      cardId: cardId ?? this.cardId,
      labelId: labelId ?? this.labelId,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is CardLabelModel &&
        other.id == id &&
        other.cardId == cardId &&
        other.labelId == labelId;
  }

  @override
  int get hashCode => Object.hash(id, cardId, labelId);
}

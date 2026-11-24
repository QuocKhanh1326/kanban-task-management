// Mô hình liên kết Thẻ và Nhãn phân loại (CardLabel) tương thích bảng public.card_labels và local_card_labels
class CardLabelModel {
  final String id;
  final String cardId;
  final String labelId;

  const CardLabelModel({
    required this.id,
    required this.cardId,
    required this.labelId,
  });

  // Chuyển đổi từ Map JSON của Supabase PostgREST
  factory CardLabelModel.fromMap(Map<String, dynamic> map) {
    return CardLabelModel(
      id: map['id'] as String? ?? '',
      cardId: map['card_id'] as String? ?? '',
      labelId: map['label_id'] as String? ?? '',
    );
  }

  // Chuyển đổi sang Map JSON gửi lên Supabase
  Map<String, dynamic> toMap() {
    return {'id': id, 'card_id': cardId, 'label_id': labelId};
  }

  // Chuyển đổi sang Map để lưu trữ vào SQLite cục bộ (local_card_labels)
  Map<String, dynamic> toLocalMap() {
    return {'id': id, 'card_id': cardId, 'label_id': labelId};
  }

  // Khởi tạo từ Map đọc từ SQLite cục bộ (local_card_labels)
  factory CardLabelModel.fromLocalMap(Map<String, dynamic> map) {
    return CardLabelModel(
      id: map['id'] as String? ?? '',
      cardId: map['card_id'] as String? ?? '',
      labelId: map['label_id'] as String? ?? '',
    );
  }

  // Tạo bản sao với các thuộc tính được thay thế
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

// Mô hình liên kết Thẻ và Người phụ trách (CardAssignee) tương thích bảng public.card_assignees và local_card_assignees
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

  // Chuyển đổi từ Map JSON của Supabase PostgREST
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

  // Chuyển đổi sang Map JSON gửi lên Supabase
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'card_id': cardId,
      'user_id': userId,
      if (assignedAt != null) 'assigned_at': assignedAt!.toIso8601String(),
    };
  }

  // Chuyển đổi sang Map để lưu trữ vào SQLite cục bộ (local_card_assignees)
  Map<String, dynamic> toLocalMap() {
    return {
      'id': id,
      'card_id': cardId,
      'user_id': userId,
      'assigned_at': assignedAt?.toIso8601String(),
    };
  }

  // Khởi tạo từ Map đọc từ SQLite cục bộ (local_card_assignees)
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

  // Tạo bản sao với các thuộc tính được thay thế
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

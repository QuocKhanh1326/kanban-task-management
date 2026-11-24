import 'dart:convert';

import 'mutation_types.dart';

// Mô hình dữ liệu Hàng đợi đột biến cục bộ tương thích bảng local_pending_mutations
class PendingMutationModel {
  final String id;
  final String entityId;
  final String mutationType;
  final String payload;
  final String status;
  final DateTime createdAt;
  final int retryCount;

  const PendingMutationModel({
    required this.id,
    required this.entityId,
    required this.mutationType,
    required this.payload,
    this.status = 'pending',
    required this.createdAt,
    this.retryCount = 0,
  });

  // Khởi tạo tiện ích nhận Map payload và tự động mã hóa JSON
  factory PendingMutationModel.withPayloadMap({
    required String id,
    required String entityId,
    required String mutationType,
    required Map<String, dynamic> payloadMap,
    String status = 'pending',
    DateTime? createdAt,
    int retryCount = 0,
  }) {
    return PendingMutationModel(
      id: id,
      entityId: entityId,
      mutationType: mutationType,
      payload: jsonEncode(payloadMap),
      status: status,
      createdAt: createdAt ?? DateTime.now(),
      retryCount: retryCount,
    );
  }

  // Tiện ích giải mã JSON payload an toàn sang Map<String, dynamic>
  Map<String, dynamic> get payloadMap => decodePayload(payload);

  static Map<String, dynamic> decodePayload(String payload) {
    if (payload.trim().isEmpty) return <String, dynamic>{};
    try {
      final decoded = jsonDecode(payload);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) {
        return decoded.map((k, v) => MapEntry(k.toString(), v));
      }
    } catch (_) {}
    return <String, dynamic>{};
  }

  // Tiện ích lấy enum MutationType nếu khớp
  MutationType? get type => MutationType.tryFromString(mutationType);

  // Tiện ích lấy enum MutationStatus
  MutationStatus get mutationStatus => MutationStatus.fromString(status);

  // Khởi tạo từ Map đọc từ SQLite cục bộ (local_pending_mutations)
  factory PendingMutationModel.fromLocalMap(Map<String, dynamic> map) {
    return PendingMutationModel(
      id: map['id'] as String? ?? '',
      entityId: map['entity_id'] as String? ?? '',
      mutationType: map['mutation_type'] as String? ?? '',
      payload: map['payload'] as String? ?? '',
      status: map['status'] as String? ?? 'pending',
      createdAt: map['created_at'] != null
          ? (DateTime.tryParse(map['created_at'] as String) ?? DateTime.now())
          : DateTime.now(),
      retryCount: (map['retry_count'] as num?)?.toInt() ?? 0,
    );
  }

  // Chuyển đổi sang Map để lưu trữ vào SQLite cục bộ (local_pending_mutations)
  Map<String, dynamic> toLocalMap() {
    return {
      'id': id,
      'entity_id': entityId,
      'mutation_type': mutationType,
      'payload': payload,
      'status': status,
      'created_at': createdAt.toIso8601String(),
      'retry_count': retryCount,
    };
  }

  // Tạo bản sao với các thuộc tính được thay thế
  PendingMutationModel copyWith({
    String? id,
    String? entityId,
    String? mutationType,
    String? payload,
    String? status,
    DateTime? createdAt,
    int? retryCount,
  }) {
    return PendingMutationModel(
      id: id ?? this.id,
      entityId: entityId ?? this.entityId,
      mutationType: mutationType ?? this.mutationType,
      payload: payload ?? this.payload,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      retryCount: retryCount ?? this.retryCount,
    );
  }

  // Tạo bản sao với payload mới được mã hóa từ Map
  PendingMutationModel copyWithPayloadMap(Map<String, dynamic> newPayloadMap) {
    return copyWith(payload: jsonEncode(newPayloadMap));
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is PendingMutationModel &&
        other.id == id &&
        other.entityId == entityId &&
        other.mutationType == mutationType &&
        other.payload == payload &&
        other.status == status &&
        other.createdAt == createdAt &&
        other.retryCount == retryCount;
  }

  @override
  int get hashCode => Object.hash(
    id,
    entityId,
    mutationType,
    payload,
    status,
    createdAt,
    retryCount,
  );
}

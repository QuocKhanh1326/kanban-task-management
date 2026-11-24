// Mô hình dữ liệu Metadata đồng bộ tương thích bảng local_sync_metadata
class SyncMetadataModel {
  final String entityKey;
  final DateTime lastSyncedAt;

  const SyncMetadataModel({
    required this.entityKey,
    required this.lastSyncedAt,
  });

  // Khởi tạo từ Map đọc từ SQLite cục bộ (local_sync_metadata)
  factory SyncMetadataModel.fromLocalMap(Map<String, dynamic> map) {
    return SyncMetadataModel(
      entityKey: map['entity_key'] as String? ?? '',
      lastSyncedAt: map['last_synced_at'] != null
          ? (DateTime.tryParse(map['last_synced_at'] as String) ??
                DateTime.now())
          : DateTime.now(),
    );
  }

  // Chuyển đổi sang Map để lưu trữ vào SQLite cục bộ (local_sync_metadata)
  Map<String, dynamic> toLocalMap() {
    return {
      'entity_key': entityKey,
      'last_synced_at': lastSyncedAt.toIso8601String(),
    };
  }

  // Tạo bản sao với các thuộc tính được thay thế
  SyncMetadataModel copyWith({String? entityKey, DateTime? lastSyncedAt}) {
    return SyncMetadataModel(
      entityKey: entityKey ?? this.entityKey,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is SyncMetadataModel &&
        other.entityKey == entityKey &&
        other.lastSyncedAt == lastSyncedAt;
  }

  @override
  int get hashCode => Object.hash(entityKey, lastSyncedAt);
}

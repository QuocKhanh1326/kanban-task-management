class SyncMetadataModel {
  final String entityKey;
  final DateTime lastSyncedAt;

  const SyncMetadataModel({
    required this.entityKey,
    required this.lastSyncedAt,
  });

  factory SyncMetadataModel.fromLocalMap(Map<String, dynamic> map) {
    return SyncMetadataModel(
      entityKey: map['entity_key'] as String? ?? '',
      lastSyncedAt: map['last_synced_at'] != null
          ? (DateTime.tryParse(map['last_synced_at'] as String) ??
                DateTime.now())
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toLocalMap() {
    return {
      'entity_key': entityKey,
      'last_synced_at': lastSyncedAt.toIso8601String(),
    };
  }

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

import 'package:sqflite/sqflite.dart';

import 'app_database.dart';

/// Giao diện nguồn dữ liệu quản trị mốc thời gian đồng bộ gia tăng (Delta Sync) cục bộ
abstract class SyncMetadataLocalDataSource {
  /// Khởi tạo factory trỏ tới cài đặt mặc định
  factory SyncMetadataLocalDataSource({
    Database? database,
    AppDatabase? appDatabase,
  }) = SyncMetadataLocalDataSourceImpl;

  /// Lấy mốc thời gian ISO-8601 UTC đã đồng bộ lần trước của một thực thể
  /// Trả về null nếu thực thể chưa từng được đồng bộ hoặc bản ghi không tồn tại
  Future<DateTime?> getLastSyncedAt(String entityKey);

  /// Lưu hoặc cập nhật mốc thời gian đồng bộ thành công của một thực thể (chuẩn hóa UTC)
  Future<void> setLastSyncedAt(String entityKey, DateTime timestamp);

  Future<void> advanceFromRemote(String entityKey, Iterable<DateTime?> times);

  /// Xóa mốc thời gian đồng bộ của một thực thể cụ thể
  Future<void> clearMetadata(String entityKey);

  /// Dọn dẹp sạch toàn bộ mốc thời gian đồng bộ trong cơ sở dữ liệu (khi đăng xuất)
  Future<void> clearAll();
}

/// Triển khai SyncMetadataLocalDataSource trực tiếp trên cơ sở dữ liệu SQLite
class SyncMetadataLocalDataSourceImpl implements SyncMetadataLocalDataSource {
  final Database? database;
  final AppDatabase _appDatabase;

  SyncMetadataLocalDataSourceImpl({this.database, AppDatabase? appDatabase})
    : _appDatabase = appDatabase ?? AppDatabase.instance;

  Future<DatabaseExecutor> get _db =>
      AppDatabase.executor(database, _appDatabase);

  @override
  Future<void> advanceFromRemote(
    String entityKey,
    Iterable<DateTime?> times,
  ) async {
    final previous = await getLastSyncedAt(entityKey);
    DateTime? latest;
    for (final time in times) {
      if (time != null && (latest == null || time.isAfter(latest))) {
        latest = time.toUtc();
      }
    }
    if (latest == null) return;
    // Lặp lại mốc cuối để nhận cả các bản ghi mới có cùng thời gian cập nhật.
    final next = latest.subtract(const Duration(microseconds: 1));
    if (previous == null || next.isAfter(previous)) {
      await setLastSyncedAt(entityKey, next);
    }
  }

  @override
  Future<DateTime?> getLastSyncedAt(String entityKey) async {
    final db = await _db;
    final results = await db.query(
      AppDatabase.tableSyncMetadata,
      columns: ['last_synced_at'],
      where: 'entity_key = ?',
      whereArgs: [entityKey],
      limit: 1,
    );

    if (results.isEmpty) {
      return null;
    }

    final rawValue = results.first['last_synced_at'] as String?;
    if (rawValue == null) {
      return null;
    }

    final parsed = DateTime.tryParse(rawValue);
    return parsed?.toUtc();
  }

  @override
  Future<void> setLastSyncedAt(String entityKey, DateTime timestamp) async {
    final db = await _db;
    final utcIsoString = timestamp.toUtc().toIso8601String();

    await db.insert(AppDatabase.tableSyncMetadata, {
      'entity_key': entityKey,
      'last_synced_at': utcIsoString,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<void> clearMetadata(String entityKey) async {
    final db = await _db;
    await db.delete(
      AppDatabase.tableSyncMetadata,
      where: 'entity_key = ?',
      whereArgs: [entityKey],
    );
  }

  @override
  Future<void> clearAll() async {
    final db = await _db;
    await db.delete(AppDatabase.tableSyncMetadata);
  }
}

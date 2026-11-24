import 'package:sqflite/sqflite.dart';

import 'app_database.dart';

/// Bổ sung thông tin hồ sơ mà không xóa liên kết con hoặc ghi đè bằng dữ liệu chưa biết.
Future<void> saveLocalProfile(
  DatabaseExecutor db,
  Map<String, dynamic> profile,
) async {
  final batch = db.batch();
  addLocalProfileToBatch(batch, profile);
  await batch.commit(noResult: true);
}

/// Gộp hồ sơ cùng lượt ghi quan hệ, giữ các trường đã biết khi dữ liệu mới thiếu.
void addLocalProfileToBatch(Batch batch, Map<String, dynamic> profile) {
  final id = profile['id'];
  if (id is! String || id.isEmpty) return;
  final values = Map<String, dynamic>.from(
    profile,
  )..removeWhere((key, value) => value == null || (key != 'id' && value == ''));
  batch.insert(AppDatabase.tableProfiles, {
    ...values,
    'email': values['email'] ?? '',
  }, conflictAlgorithm: ConflictAlgorithm.ignore);
  batch.update(
    AppDatabase.tableProfiles,
    values,
    where: 'id = ?',
    whereArgs: [id],
  );
}

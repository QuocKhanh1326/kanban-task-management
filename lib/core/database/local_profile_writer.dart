import 'package:sqflite/sqflite.dart';

import 'app_database.dart';

Future<void> saveLocalProfile(
  DatabaseExecutor db,
  Map<String, dynamic> profile,
) async {
  final batch = db.batch();
  addLocalProfileToBatch(batch, profile);
  await batch.commit(noResult: true);
}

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

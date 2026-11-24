import 'package:sqflite/sqflite.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/errors/failures.dart';
import '../models/user_profile_model.dart';

/// Chỉ đọc và lưu hồ sơ của tài khoản đang đăng nhập trong SQLite hiện hành.
class AuthLocalDataSource {
  AuthLocalDataSource({required this.currentAccountId, this.database});

  final String? Function() currentAccountId;
  final Database? database;

  void _check(String id) {
    if (currentAccountId() != id) {
      throw const AuthFailure('Phiên đăng nhập đã thay đổi.');
    }
  }

  Future<UserProfileModel?> read(String id) async {
    _check(id);
    final db = await AppDatabase.executor(database, AppDatabase.instance);
    _check(id);
    final rows = await db.query(
      AppDatabase.tableProfiles,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    _check(id);
    return rows.isEmpty ? null : UserProfileModel.fromLocalMap(rows.single);
  }

  Future<void> save(UserProfileModel profile) async {
    _check(profile.id);
    final db = await AppDatabase.executor(database, AppDatabase.instance);
    _check(profile.id);
    await AppDatabase.transaction(db, (txn) async {
      _check(profile.id);
      final values = profile.toLocalMap();
      await txn.insert(
        AppDatabase.tableProfiles,
        values,
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
      await txn.update(
        AppDatabase.tableProfiles,
        values,
        where: 'id = ?',
        whereArgs: [profile.id],
      );
      _check(profile.id);
    });
  }
}

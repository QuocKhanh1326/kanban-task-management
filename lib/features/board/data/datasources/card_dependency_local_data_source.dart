import 'package:sqflite/sqflite.dart';

import '../../../../core/database/app_database.dart';
import '../models/card_dependency_model.dart';

abstract class CardDependencyLocalDataSource {
  factory CardDependencyLocalDataSource({
    Database? database,
    AppDatabase? appDatabase,
  }) = CardDependencyLocalDataSourceImpl;

  Future<List<CardDependencyModel>> getByBoard(String boardId);

  Future<void> upsertDependency(CardDependencyModel dependency);

  Future<void> deleteEdge({
    required String predecessorCardId,
    required String successorCardId,
  });

  Future<void> replaceBoardDependencies(
    String boardId,
    List<CardDependencyModel> dependencies,
  );
}

class CardDependencyLocalDataSourceImpl
    implements CardDependencyLocalDataSource {
  final Database? database;
  final AppDatabase _appDatabase;

  CardDependencyLocalDataSourceImpl({this.database, AppDatabase? appDatabase})
    : _appDatabase = appDatabase ?? AppDatabase.instance;

  Future<DatabaseExecutor> get _db =>
      AppDatabase.executor(database, _appDatabase);

  @override
  Future<List<CardDependencyModel>> getByBoard(String boardId) async {
    final db = await _db;
    final rows = await db.query(
      AppDatabase.tableCardDependencies,
      where: 'board_id = ?',
      whereArgs: [boardId],
      orderBy: 'created_at ASC, id ASC',
    );
    return rows.map(CardDependencyModel.fromLocalMap).toList();
  }

  @override
  Future<void> upsertDependency(CardDependencyModel dependency) async {
    final db = await _db;
    final map = dependency.toLocalMap();
    final updated = await db.update(
      AppDatabase.tableCardDependencies,
      map,
      where: 'predecessor_card_id = ? AND successor_card_id = ?',
      whereArgs: [
        dependency.predecessorCardId,
        dependency.successorCardId,
      ],
    );
    if (updated == 0) {
      await db.insert(AppDatabase.tableCardDependencies, map);
    }
  }

  @override
  Future<void> deleteEdge({
    required String predecessorCardId,
    required String successorCardId,
  }) async {
    final db = await _db;
    await db.delete(
      AppDatabase.tableCardDependencies,
      where: 'predecessor_card_id = ? AND successor_card_id = ?',
      whereArgs: [predecessorCardId, successorCardId],
    );
  }

  @override
  Future<void> replaceBoardDependencies(
    String boardId,
    List<CardDependencyModel> dependencies,
  ) async {
    final db = await _db;
    await AppDatabase.transaction(db, (txn) async {
      await txn.delete(
        AppDatabase.tableCardDependencies,
        where: 'board_id = ?',
        whereArgs: [boardId],
      );
      for (final dep in dependencies) {
        await txn.insert(
          AppDatabase.tableCardDependencies,
          dep.toLocalMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }
}

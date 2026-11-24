import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:taks_management_kanban/core/database/app_database.dart';
import 'package:taks_management_kanban/features/board/data/datasources/board_local_data_source.dart';
import 'package:taks_management_kanban/features/board/data/datasources/board_remote_data_source.dart';
import 'package:taks_management_kanban/features/board/data/models/board_model.dart';
import 'package:taks_management_kanban/features/board/data/repositories/board_repository_impl.dart';

class _Remote extends Mock implements BoardRemoteDataSource {}

void main() {
  setUpAll(sqfliteFfiInit);
  test('Dấu sao giữ qua đóng/mở DB và snapshot không ghi đè; tài khoản khác độc lập', () async {
    final folder = await Directory.systemTemp.createTemp('kanban_star_');
    addTearDown(() => folder.delete(recursive: true));
    addTearDown(AppDatabase.instance.close);
    final remote = _Remote();
    final path = '${folder.path}/account-a.db';
    var db = await AppDatabase.instance.openAppDatabase(
      path: path,
      factory: databaseFactoryFfi,
    );
    final local = BoardLocalDataSource(database: db);
    const board = BoardModel(id: 'b', title: 'Bảng thử', ownerId: 'owner');
    await local.saveBoard(board);
    final repo = BoardRepositoryImpl(
      remoteDataSource: remote,
      localDataSource: local,
    );
    await repo.setStarred('b', true);
    await local.reconcileBoards([board.copyWith(title: 'Tiêu đề từ máy chủ')]);
    expect((await local.getBoards()).single.isStarred, isTrue);
    await AppDatabase.instance.close();
    db = await AppDatabase.instance.openAppDatabase(
      path: path,
      factory: databaseFactoryFfi,
    );
    final restarted = BoardLocalDataSource(database: db);
    expect((await restarted.getBoards()).single.isStarred, isTrue);
    await restarted.setStarred('b', false);
    await AppDatabase.instance.close();
    db = await AppDatabase.instance.openAppDatabase(
      path: path,
      factory: databaseFactoryFfi,
    );
    expect(
      (await BoardLocalDataSource(database: db).getBoards()).single.isStarred,
      isFalse,
    );
    await BoardLocalDataSource(database: db).setStarred('b', true);
    await AppDatabase.instance.close();
    final other = await AppDatabase.instance.openAppDatabase(
      path: '${folder.path}/account-b.db',
      factory: databaseFactoryFfi,
    );
    final otherLocal = BoardLocalDataSource(database: other);
    await otherLocal.saveBoard(board);
    expect((await otherLocal.getBoards()).single.isStarred, isFalse);
    verifyZeroInteractions(remote);
    await AppDatabase.instance.close();
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:taks_management_kanban/core/database/app_database.dart';
import 'package:taks_management_kanban/core/database/sync_metadata_local_data_source.dart';
import 'package:taks_management_kanban/core/errors/failures.dart';
import 'package:taks_management_kanban/core/services/network_info_service.dart';
import 'package:taks_management_kanban/features/board/data/datasources/card_dependency_local_data_source.dart';
import 'package:taks_management_kanban/features/board/data/datasources/card_dependency_remote_data_source.dart';
import 'package:taks_management_kanban/features/board/data/models/card_dependency_model.dart';
import 'package:taks_management_kanban/features/board/data/repositories/card_dependency_repository_impl.dart';
import 'package:taks_management_kanban/features/board/data/sync/mutation_compactor.dart';
import 'package:taks_management_kanban/features/board/data/sync/mutation_queue_local_data_source.dart';
import 'package:taks_management_kanban/features/board/data/sync/mutation_types.dart';

class MockCardDependencyRemoteDataSource extends Mock
    implements CardDependencyRemoteDataSource {}

class MockNetworkInfoService extends Mock implements NetworkInfoService {}

Future<Database> _openInMemoryV9() async {
  return databaseFactoryFfi.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      version: AppDatabase.databaseVersion,
      onConfigure: AppDatabase.onConfigure,
      onCreate: AppDatabase.onCreate,
      onUpgrade: AppDatabase.onUpgrade,
    ),
  );
}

Future<void> _seedBoardAndCards(Database db) async {
  await db.insert(AppDatabase.tableBoards, {
    'id': 'b1',
    'title': 'Bảng test',
    'owner_id': 'u1',
  });
  await db.insert(AppDatabase.tableColumns, {
    'id': 'col1',
    'board_id': 'b1',
    'title': 'Cột 1',
    'position': 1024.0,
  });
  for (final id in ['c1', 'c2', 'c3']) {
    await db.insert(AppDatabase.tableCards, {
      'id': id,
      'column_id': 'col1',
      'board_id': 'b1',
      'title': 'Thẻ $id',
      'position': 1024.0,
    });
  }
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() {
    AppDatabase.instance.accountIdProvider = () => 'u1';
    CardDependencyRepositoryImpl.clearMemoryCache();
  });

  tearDown(() {
    AppDatabase.instance.accountIdProvider = null;
    CardDependencyRepositoryImpl.clearMemoryCache();
  });

  test('Nâng cấp SQLite v8 -> v9 tạo bảng local_card_dependencies kèm khóa ngoại', () async {
    final legacy = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(version: 8, singleInstance: false),
    );
    await legacy.execute('PRAGMA foreign_keys = ON;');
    await legacy.execute('CREATE TABLE local_boards (id TEXT PRIMARY KEY, title TEXT)');
    await legacy.execute('CREATE TABLE local_cards (id TEXT PRIMARY KEY, board_id TEXT)');
    await AppDatabase.onUpgrade(legacy, 8, AppDatabase.databaseVersion);

    final tables = await legacy.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table' AND name='local_card_dependencies'",
    );
    expect(tables, hasLength(1));
    await legacy.close();
  });

  test('MutationCompactor triệt tiêu cặp addCardDependency + removeCardDependency khi offline', () async {
    final db = await _openInMemoryV9();
    addTearDown(db.close);

    const edgeKey = 'dep:c1:c2';
    await MutationCompactor.enqueue(
      db,
      entityId: edgeKey,
      type: MutationType.addCardDependency,
      payload: {
        'id': 'd1',
        'board_id': 'b1',
        'predecessor_card_id': 'c1',
        'successor_card_id': 'c2',
      },
    );
    expect(await db.query(AppDatabase.tablePendingMutations), hasLength(1));

    await MutationCompactor.enqueue(
      db,
      entityId: edgeKey,
      type: MutationType.removeCardDependency,
      payload: {
        'board_id': 'b1',
        'predecessor_card_id': 'c1',
        'successor_card_id': 'c2',
      },
    );
    expect(await db.query(AppDatabase.tablePendingMutations), isEmpty);
  });

  test('CardDependencyRepositoryImpl lưu SQLite + xếp hàng đồng bộ khi offline và chặn vòng lặp', () async {
    final db = await _openInMemoryV9();
    addTearDown(db.close);
    await _seedBoardAndCards(db);

    final remote = MockCardDependencyRemoteDataSource();
    final network = MockNetworkInfoService();
    when(() => network.isConnected).thenAnswer((_) async => false);

    final local = CardDependencyLocalDataSource(database: db);
    final queue = MutationQueueLocalDataSource(database: db);
    final repo = CardDependencyRepositoryImpl(
      remoteDataSource: remote,
      localDataSource: local,
      mutationQueue: queue,
      syncMetadata: SyncMetadataLocalDataSource(database: db),
      networkInfo: network,
    );

    final created = await repo.addDependency(
      boardId: 'b1',
      predecessorCardId: 'c1',
      successorCardId: 'c2',
    );
    expect(created.predecessorCardId, 'c1');
    expect(created.successorCardId, 'c2');

    final list = await repo.fetchDependencies('b1');
    expect(list, hasLength(1));
    expect(await queue.getPendingCount(), 1);
    verifyNever(() => remote.addDependency(
      id: any(named: 'id'),
      boardId: any(named: 'boardId'),
      predecessorCardId: any(named: 'predecessorCardId'),
      successorCardId: any(named: 'successorCardId'),
      createdBy: any(named: 'createdBy'),
    ));

    await expectLater(
      repo.addDependency(
        boardId: 'b1',
        predecessorCardId: 'c2',
        successorCardId: 'c1',
      ),
      throwsA(isA<ServerFailure>()),
    );

    await repo.removeDependency(
      boardId: 'b1',
      predecessorCardId: 'c1',
      successorCardId: 'c2',
    );
    expect(await repo.getLocalDependencies('b1'), isEmpty);
    expect(await queue.getPendingCount(), 0);
  });

  test('ON DELETE CASCADE tự xóa phụ thuộc khi xóa thẻ nguồn hoặc đích', () async {
    final db = await _openInMemoryV9();
    addTearDown(db.close);
    await _seedBoardAndCards(db);

    final local = CardDependencyLocalDataSource(database: db);
    await local.upsertDependency(
      const CardDependencyModel(
        id: 'd1',
        boardId: 'b1',
        predecessorCardId: 'c1',
        successorCardId: 'c2',
      ),
    );
    expect(await local.getByBoard('b1'), hasLength(1));

    await db.delete(AppDatabase.tableCards, where: 'id = ?', whereArgs: ['c1']);
    expect(await local.getByBoard('b1'), isEmpty);
  });
}

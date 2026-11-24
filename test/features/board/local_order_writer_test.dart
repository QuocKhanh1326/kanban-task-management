import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
// Bộ vận chuyển giả lập xác minh hợp đồng HTTP của sender.
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
// ignore: depend_on_referenced_packages
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;
import 'package:taks_management_kanban/core/database/app_database.dart';
import 'package:taks_management_kanban/features/board/data/sync/mutation_queue_local_data_source.dart';
import 'package:taks_management_kanban/features/board/data/sync/mutation_types.dart';
import 'package:taks_management_kanban/core/database/sync_metadata_local_data_source.dart';
import 'package:taks_management_kanban/core/services/network_info_service.dart';
import 'package:taks_management_kanban/features/board/data/sync/offline_sync_worker.dart';
import 'package:taks_management_kanban/core/errors/failures.dart';
import 'package:taks_management_kanban/features/board/data/datasources/board_local_data_source.dart';
import 'package:taks_management_kanban/features/board/data/datasources/board_remote_data_source.dart';
import 'package:taks_management_kanban/features/board/data/datasources/card_local_data_source.dart';
import 'package:taks_management_kanban/features/board/data/datasources/card_remote_data_source.dart';
import 'package:taks_management_kanban/features/board/data/datasources/offline_mutation_remote_data_source.dart';
import 'package:taks_management_kanban/features/board/data/models/board_model.dart';
import 'package:taks_management_kanban/features/board/data/models/card_model.dart';
import 'package:taks_management_kanban/features/board/data/models/column_model.dart';
import 'package:taks_management_kanban/features/board/data/models/subtask_model.dart';
import 'package:taks_management_kanban/features/board/domain/entities/card_subtask.dart';
import 'package:taks_management_kanban/features/board/data/repositories/board_repository_impl.dart';
import 'package:taks_management_kanban/features/board/data/repositories/card_repository_impl.dart';

class MockNetworkInfoService extends Mock implements NetworkInfoService {}

class MockCardRemoteDataSource extends Mock implements CardRemoteDataSource {}

class MockBoardRemoteDataSource extends Mock implements BoardRemoteDataSource {}

class SwitchingOrderLocal extends CardLocalDataSourceImpl {
  final void Function() afterRead;
  SwitchingOrderLocal(Database database, this.afterRead)
    : super(database: database);
  @override
  Future<List<CardModel>> getCardsForOrdering(
    String boardId,
    String columnId,
  ) async {
    final rows = await super.getCardsForOrdering(boardId, columnId);
    afterRead();
    return rows;
  }
}

void main() {
  const testBoardId = 'board-offline-101';
  const testColumnId1 = 'col-offline-101';
  const testColumnId2 = 'col-offline-102';
  late Database db;
  late CardLocalDataSource cardLocalDataSource;
  late BoardLocalDataSource boardLocalDataSource;
  late MutationQueueLocalDataSource mutationQueue;
  late MockNetworkInfoService mockNetworkInfo;
  late MockCardRemoteDataSource mockCardRemote;
  late CardRepositoryImpl cardRepository;
  late BoardRepositoryImpl boardRepository;
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });
  setUp(() async {
    db = await AppDatabase.instance.openAppDatabase(path: inMemoryDatabasePath);
    cardLocalDataSource = CardLocalDataSource(database: db);
    boardLocalDataSource = BoardLocalDataSource(database: db);
    mutationQueue = MutationQueueLocalDataSource(database: db);
    final metadata = SyncMetadataLocalDataSource(database: db);
    mockNetworkInfo = MockNetworkInfoService();
    mockCardRemote = MockCardRemoteDataSource();
    when(() => mockCardRemote.getCardRelations(any()))
        .thenAnswer((_) async => []);
    cardRepository = CardRepositoryImpl(
      remoteDataSource: mockCardRemote,
      localDataSource: cardLocalDataSource,
      mutationQueue: mutationQueue,
      syncMetadata: metadata,
      networkInfo: mockNetworkInfo,
    );
    boardRepository = BoardRepositoryImpl(
      remoteDataSource: MockBoardRemoteDataSource(),
      localDataSource: boardLocalDataSource,
      cardLocalDataSource: cardLocalDataSource,
      mutationQueue: mutationQueue,
      syncMetadata: metadata,
      networkInfo: mockNetworkInfo,
    );
    await boardLocalDataSource.saveBoard(
      const BoardModel(id: testBoardId, title: 'Bảng thử', ownerId: 'owner'),
    );
    await cardLocalDataSource.saveColumns(testBoardId, const [
      ColumnModel(
        id: testColumnId1,
        boardId: testBoardId,
        title: 'A',
        position: 1000,
      ),
      ColumnModel(
        id: testColumnId2,
        boardId: testBoardId,
        title: 'B',
        position: 2000,
      ),
    ]);
  });
  tearDown(() async {
    await AppDatabase.instance.close();
  });

  Future<void> seedTightOrder() async {
    await cardLocalDataSource.saveCards(testBoardId, const [
      CardModel(
        id: 'order-a',
        boardId: testBoardId,
        columnId: testColumnId2,
        title: 'A',
        position: 1,
      ),
      CardModel(
        id: 'order-b',
        boardId: testBoardId,
        columnId: testColumnId2,
        title: 'B',
        position: 1.0000000000000002,
      ),
      CardModel(
        id: 'order-m',
        boardId: testBoardId,
        columnId: testColumnId1,
        title: 'Giữ tên',
        description: 'Giữ mô tả',
        priority: 'HIGH',
        position: 99,
      ),
    ]);
  }

  test('RA-06L: Tạo thẻ cuối cột chuẩn hóa vị trí và giữ thuộc tính', () async {
    when(() => mockNetworkInfo.isConnected).thenAnswer((_) async => false);
    await cardLocalDataSource.saveCard(
      const CardModel(
        id: 'last',
        boardId: testBoardId,
        columnId: testColumnId1,
        title: 'Giữ tên',
        description: 'Giữ mô tả',
        priority: 'HIGH',
        position: 1e25,
      ),
    );
    final created = await cardRepository.createCard(
      boardId: testBoardId,
      columnId: testColumnId1,
      title: ' Mới ',
    );
    final rows = await cardLocalDataSource.getCardsForOrdering(
      testBoardId,
      testColumnId1,
    );
    expect(rows.map((c) => c.id), ['last', created.id]);
    expect(rows.map((c) => c.position), [65536, 131072]);
    expect(created.position, 131072);
    expect(created.title, 'Mới');
    final previous = await cardLocalDataSource.getCardById('last');
    expect(previous!.description, 'Giữ mô tả');
    expect(previous.priority, 'HIGH');
    final commands = await mutationQueue.getPendingMutations();
    expect(commands.map((m) => m.type), [
      MutationType.moveCard,
      MutationType.createCard,
    ]);
    expect(commands.last.payloadMap['position'], 131072);
  });

  test('RA-06L: Hai lần tạo cuối cột dùng thứ tự cục bộ mới nhất', () async {
    when(() => mockNetworkInfo.isConnected).thenAnswer((_) async => false);
    final rows = await Future.wait([
      for (var i = 0; i < 2; i++)
        cardRepository.createCard(
          boardId: testBoardId,
          columnId: testColumnId1,
          title: 'Thẻ $i',
        ),
    ]);
    final positions = rows.map((c) => c.position).toList()..sort();
    expect(positions, [65536, 131072]);
    expect(await mutationQueue.getPendingMutations(), hasLength(2));
  });

  test('RA-06L: Tạo cột cuối bảng chuẩn hóa trước khi ghi lệnh tạo', () async {
    when(() => mockNetworkInfo.isConnected).thenAnswer((_) async => false);
    await cardLocalDataSource.updateColumnPosition(testColumnId2, 1e25);
    final created = await boardRepository.createColumn(
      boardId: testBoardId,
      title: 'C',
    );
    final rows = await cardLocalDataSource.getColumns(testBoardId);
    expect(rows.map((c) => c.id), [testColumnId1, testColumnId2, created.id]);
    expect(rows.map((c) => c.position), [65536, 131072, 196608]);
    expect(created.position, 196608);
    final commands = await mutationQueue.getPendingMutations();
    expect(commands.map((m) => m.type), [
      MutationType.moveColumn,
      MutationType.moveColumn,
      MutationType.createColumn,
    ]);
  });

  test('RA-06L: Lỗi tạo sau chuẩn hóa hoàn tác vị trí và hàng đợi', () async {
    await cardLocalDataSource.saveCard(
      const CardModel(
        id: 'last',
        boardId: testBoardId,
        columnId: testColumnId1,
        title: 'Cũ',
        position: 1e25,
      ),
    );
    await db.execute(
      "CREATE TRIGGER fail_new BEFORE INSERT ON local_cards WHEN NEW.title = 'Lỗi' BEGIN SELECT RAISE(ABORT, 'Không tạo được'); END",
    );
    await expectLater(
      cardRepository.createCard(
        boardId: testBoardId,
        columnId: testColumnId1,
        title: 'Lỗi',
      ),
      throwsA(isA<DatabaseException>()),
    );
    expect((await cardLocalDataSource.getCardById('last'))!.position, 1e25);
    expect(await mutationQueue.getPendingMutations(), isEmpty);
    expect(await cardLocalDataSource.getCards(testBoardId), hasLength(1));
  });

  test(
    'RA-06L: Lưu việc phụ mới ghép với dữ liệu mới nhất và tạo đủ mutation',
    () async {
      when(() => mockNetworkInfo.isConnected).thenAnswer((_) async => false);
      const base = CardModel(
        id: 'parent',
        boardId: testBoardId,
        columnId: testColumnId1,
        title: 'Thẻ',
        position: 1,
      );
      await cardLocalDataSource.saveCard(
        base.copyWith(
          subtasks: const [
            SubtaskModel(
              id: 'old-task',
              cardId: 'parent',
              title: 'Đã làm',
              position: 1e25,
              isCompleted: true,
            ),
          ],
        ),
      );
      final edited = base.toEntity().appendSubtask(
        const CardSubtask(
          id: 'new-task',
          cardId: 'parent',
          title: 'Mới',
          position: 0,
        ),
      );
      await cardRepository.updateCard(edited, base: base.toEntity());
      final saved = (await cardLocalDataSource.getCardById('parent'))!;
      expect(saved.subtasks.map((s) => s.id), ['old-task', 'new-task']);
      expect(saved.subtasks.map((s) => s.position), [65536, 131072]);
      expect(saved.completedSubtasksCount, 1);
      final commands = await mutationQueue.getPendingMutations();
      final oldTask = commands.singleWhere((m) => m.entityId == 'old-task');
      final newTask = commands.singleWhere((m) => m.entityId == 'new-task');
      expect(oldTask.type, MutationType.updateSubtask);
      expect(oldTask.payloadMap['position'], 65536);
      expect(oldTask.payloadMap.containsKey('title'), isFalse);
      expect(newTask.type, MutationType.createSubtask);
      expect(newTask.payloadMap['position'], 131072);
    },
  );

  test(
    'RA-06L: Đổi tài khoản khi tạo không để lại thẻ hoặc mutation',
    () async {
      var account = 'order-a';
      final previousProvider = AppDatabase.instance.accountIdProvider;
      AppDatabase.instance.accountIdProvider = () => account;
      try {
        final repository = CardRepositoryImpl(
          remoteDataSource: mockCardRemote,
          localDataSource: SwitchingOrderLocal(db, () => account = 'order-b'),
          mutationQueue: mutationQueue,
        );
        await expectLater(
          repository.createCard(
            boardId: testBoardId,
            columnId: testColumnId1,
            title: 'Mới',
          ),
          throwsStateError,
        );
      } finally {
        AppDatabase.instance.accountIdProvider = previousProvider;
      }
      expect(await cardLocalDataSource.getCards(testBoardId), isEmpty);
      expect(await mutationQueue.getPendingMutations(), isEmpty);
    },
  );

  test('RA-06L: Lỗi tạo cột hoàn tác cả các cột đã chuẩn hóa', () async {
    await cardLocalDataSource.updateColumnPosition(testColumnId2, 1e25);
    await db.execute(
      "CREATE TRIGGER fail_column BEFORE INSERT ON local_columns WHEN NEW.title = 'Lỗi' BEGIN SELECT RAISE(ABORT, 'Không tạo được'); END",
    );
    await expectLater(
      boardRepository.createColumn(boardId: testBoardId, title: 'Lỗi'),
      throwsA(isA<DatabaseException>()),
    );
    final rows = await cardLocalDataSource.getColumns(testBoardId);
    expect(rows.map((c) => c.position), [1000, 1e25]);
    expect(await mutationQueue.getPendingMutations(), isEmpty);
  });

  test('RA-06K: Đánh lại vị trí thẻ chưa gửi gộp vào lệnh tạo', () async {
    await seedTightOrder();
    when(() => mockNetworkInfo.isConnected).thenAnswer((_) async => false);
    final created = await cardRepository.createCard(
      boardId: testBoardId,
      columnId: testColumnId1,
      title: 'Mới',
      position: 10,
    );
    await cardRepository.moveCardAtIndex(
      boardId: testBoardId,
      cardId: created.id,
      targetColumnId: testColumnId2,
      index: 1,
    );
    final commands = await mutationQueue.getPendingMutations();
    final own = commands.where((m) => m.entityId == created.id).single;
    expect(own.type, MutationType.createCard);
    expect(own.payloadMap['column_id'], testColumnId2);
    expect(own.payloadMap['position'], 131072);
    expect(commands, hasLength(3));
  });

  test('RA-06K: Đánh lại vị trí cột chưa gửi gộp vào lệnh tạo', () async {
    await cardLocalDataSource.saveColumns(testBoardId, const [
      ColumnModel(
        id: testColumnId1,
        boardId: testBoardId,
        title: 'A',
        position: 1,
      ),
      ColumnModel(
        id: testColumnId2,
        boardId: testBoardId,
        title: 'B',
        position: 1.0000000000000002,
      ),
    ]);
    when(() => mockNetworkInfo.isConnected).thenAnswer((_) async => false);
    final created = await boardRepository.createColumn(
      boardId: testBoardId,
      title: 'Mới',
      position: 10,
    );
    await boardRepository.moveColumnAtIndex(
      boardId: testBoardId,
      columnId: created.id,
      index: 1,
    );
    final commands = await mutationQueue.getPendingMutations();
    final own = commands.where((m) => m.entityId == created.id).single;
    expect(own.type, MutationType.createColumn);
    expect(own.payloadMap['position'], 131072);
    expect(commands, hasLength(3));
  });

  test('RA-06K: Di chuyển theo chỉ số đánh lại vị trí và queue trong cùng giao dịch', () async {
    await seedTightOrder();
    final result = await cardRepository.moveCardAtIndex(
      boardId: testBoardId,
      cardId: 'order-m',
      targetColumnId: testColumnId2,
      index: 1,
    );
    expect(result.map((p) => p.id), ['order-a', 'order-m', 'order-b']);
    final rows = await cardLocalDataSource.getCardsForOrdering(
      testBoardId,
      testColumnId2,
    );
    expect(rows.map((c) => c.id), ['order-a', 'order-m', 'order-b']);
    expect(rows.map((c) => c.position), [65536, 131072, 196608]);
    final moved = (await cardLocalDataSource.getCardById('order-m'))!;
    expect(
      [moved.title, moved.description, moved.priority],
      ['Giữ tên', 'Giữ mô tả', 'HIGH'],
    );
    final commands = await mutationQueue.getPendingMutations();
    expect(commands, hasLength(3));
    expect(commands.every((m) => m.type == MutationType.moveCard), isTrue);
    expect(
      commands.every(
        (m) =>
            !m.payloadMap.containsKey('title') &&
            !m.payloadMap.containsKey('priority'),
      ),
      isTrue,
    );
    await cardRepository.moveCardAtIndex(
      boardId: testBoardId,
      cardId: 'order-m',
      targetColumnId: testColumnId2,
      index: 2,
    );
    expect(await mutationQueue.getPendingCount(), 3);
    expect(
      (await cardLocalDataSource.getCardsForOrdering(
        testBoardId,
        testColumnId2,
      )).last.id,
      'order-m',
    );
  });

  test(
    'RA-06K: Lỗi giữa đánh lại vị trí rollback cả các hàng đã ghi và queue',
    () async {
      await seedTightOrder();
      await db.execute(
        "CREATE TRIGGER fail_order BEFORE UPDATE OF position ON local_cards WHEN NEW.id = 'order-m' BEGIN SELECT RAISE(ABORT, 'Lỗi thử nghiệm'); END",
      );
      await expectLater(
        cardRepository.moveCardAtIndex(
          boardId: testBoardId,
          cardId: 'order-m',
          targetColumnId: testColumnId2,
          index: 1,
        ),
        throwsA(isA<DatabaseException>()),
      );
      expect((await cardLocalDataSource.getCardById('order-a'))!.position, 1);
      expect(
        (await cardLocalDataSource.getCardById('order-m'))!.columnId,
        testColumnId1,
      );
      expect(await mutationQueue.getPendingCount(), 0);
    },
  );

  test('RA-06K: Đánh lại thứ tự cột giữ ID và queue moveColumn', () async {
    await cardLocalDataSource.saveColumns(testBoardId, const [
      ColumnModel(
        id: testColumnId1,
        boardId: testBoardId,
        title: 'A',
        position: 1,
      ),
      ColumnModel(
        id: testColumnId2,
        boardId: testBoardId,
        title: 'B',
        position: 1.0000000000000002,
      ),
      ColumnModel(
        id: 'order-column',
        boardId: testBoardId,
        title: 'Giữ tên cột',
        position: 10,
      ),
    ]);
    await boardRepository.moveColumnAtIndex(
      boardId: testBoardId,
      columnId: 'order-column',
      index: 1,
    );
    final columns = await cardLocalDataSource.getColumns(testBoardId);
    expect(columns.map((c) => c.id), [
      testColumnId1,
      'order-column',
      testColumnId2,
    ]);
    expect(columns.map((c) => c.position), [65536, 131072, 196608]);
    expect(columns[1].title, 'Giữ tên cột');
    expect(
      (await mutationQueue.getPendingMutations()).every(
        (m) => m.type == MutationType.moveColumn,
      ),
      isTrue,
    );
  });

  test(
    'RA-06K: Cột đích khác bảng bị từ chối trước khi ghi vị trí hoặc queue',
    () async {
      await seedTightOrder();
      await boardLocalDataSource.saveBoard(
        const BoardModel(id: 'foreign', title: 'Khác', ownerId: 'u'),
      );
      await cardLocalDataSource.saveColumn(
        const ColumnModel(
          id: 'foreign-column',
          boardId: 'foreign',
          title: 'Khác',
          position: 1,
        ),
      );
      await expectLater(
        cardRepository.moveCardAtIndex(
          boardId: testBoardId,
          cardId: 'order-m',
          targetColumnId: 'foreign-column',
          index: 0,
        ),
        throwsA(isA<ServerFailure>()),
      );
      expect(
        (await cardLocalDataSource.getCardById('order-m'))!.columnId,
        testColumnId1,
      );
      expect(await mutationQueue.getPendingCount(), 0);
    },
  );

  test(
    'RA-06K: Lô thứ tự gửi lại sau mất ACK giữ mutation còn chờ và hội tụ',
    () async {
      await seedTightOrder();
      await cardRepository.moveCardAtIndex(
        boardId: testBoardId,
        cardId: 'order-m',
        targetColumnId: testColumnId2,
        index: 1,
      );
      final remote = <String, double>{};
      final originalQueue = await mutationQueue.getPendingMutations();
      final failureIndex = originalQueue.indexWhere(
        (m) => m.entityId == 'order-m',
      );
      expect(failureIndex, greaterThanOrEqualTo(0));
      var loseAck = true;
      final worker = OfflineSyncWorker(
        queue: mutationQueue,
        accountId: () => 'order-account',
        isConnected: () async => true,
        send: (mutation) async {
          remote[mutation.entityId] = (mutation.payloadMap['position'] as num)
              .toDouble();
          if (mutation.entityId == 'order-m' && loseAck) {
            loseAck = false;
            throw TimeoutException('Mất xác nhận thử nghiệm');
          }
        },
      );
      addTearDown(worker.dispose);
      await worker.sync();
      // Mốc thời gian trùng nhau được phân xử bằng ID; kiểm tra đúng phần FIFO chưa ACK.
      expect(
        (await mutationQueue.getPendingMutations()).map((m) => m.id),
        originalQueue.skip(failureIndex).map((m) => m.id),
      );
      expect(
        (await mutationQueue.protectedEntityIds()).contains('order-m'),
        isTrue,
      );
      await worker.sync();
      expect(await mutationQueue.getPendingCount(), 0);
      expect(remote, {'order-a': 65536, 'order-m': 131072, 'order-b': 196608});
      expect(
        (await cardLocalDataSource.getCardsForOrdering(
          testBoardId,
          testColumnId2,
        )).map((c) => c.id),
        ['order-a', 'order-m', 'order-b'],
      );
    },
  );

  test(
    'RA-06K: Đổi phiên sau đọc thứ tự rollback và không ghi bằng phiên mới',
    () async {
      await seedTightOrder();
      var account = 'order-a';
      final previousProvider = AppDatabase.instance.accountIdProvider;
      AppDatabase.instance.accountIdProvider = () => account;
      try {
        final repository = CardRepositoryImpl(
          remoteDataSource: mockCardRemote,
          localDataSource: SwitchingOrderLocal(db, () => account = 'order-b'),
          mutationQueue: mutationQueue,
        );
        await expectLater(
          repository.moveCardAtIndex(
            boardId: testBoardId,
            cardId: 'order-m',
            targetColumnId: testColumnId2,
            index: 1,
          ),
          throwsStateError,
        );
      } finally {
        AppDatabase.instance.accountIdProvider = previousProvider;
      }
      expect(await mutationQueue.getPendingCount(), 0);
      expect((await cardLocalDataSource.getCardById('order-a'))!.position, 1);
      expect(
        (await cardLocalDataSource.getCardById('order-m'))!.columnId,
        testColumnId1,
      );
    },
  );

  test('RA-06K: Sender SDK gửi lô vị trí bằng PATCH hiện hành, không thêm payload nội bộ', () async {
    await seedTightOrder();
    await cardRepository.moveCardAtIndex(
      boardId: testBoardId,
      cardId: 'order-m',
      targetColumnId: testColumnId2,
      index: 1,
    );
    final sent = <String, double>{};
    final client = sb.SupabaseClient(
      'https://example.supabase.co',
      'anon-test',
      httpClient: MockClient((request) async {
        expect(request.url.path, endsWith('/cards'));
        final id = request.url.queryParameters['id']!.substring(3);
        if (request.method == 'GET') {
          return http.Response(
            jsonEncode({'column_id': testColumnId2, 'position': 1}),
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }
        expect(request.method, 'PATCH');
        final data = jsonDecode(request.body) as Map<String, dynamic>;
        expect(data.keys.toSet(), {'column_id', 'position'});
        sent[id] = (data['position'] as num).toDouble();
        return http.Response(
          jsonEncode({'id': id}),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(client.dispose);
    final sendErrors = <String>[];
    final sender = OfflineMutationRemoteDataSource(client);
    final worker = OfflineSyncWorker(
      queue: mutationQueue,
      send: (mutation) async {
        try {
          await sender.send(mutation);
        } catch (error, stack) {
          sendErrors.add(
            '$error\n${stack.toString().split('\n').take(6).join('\n')}',
          );
          rethrow;
        }
      },
      accountId: () => 'order-account',
      isConnected: () async => true,
    );
    addTearDown(worker.dispose);
    final previousProvider = AppDatabase.instance.accountIdProvider;
    AppDatabase.instance.accountIdProvider = () => 'order-account';
    try {
      await worker.sync();
      expect(sendErrors, isEmpty);
      expect(sent, {'order-a': 65536, 'order-m': 131072, 'order-b': 196608});
      expect(await mutationQueue.getPendingCount(), 0);
    } finally {
      AppDatabase.instance.accountIdProvider = previousProvider;
    }
  });

  test(
    'RA-06K: Phản hồi remote bắt đầu trước đánh lại vị trí không kéo cache lùi',
    () async {
      await seedTightOrder();
      final before = await cardLocalDataSource.getCards(testBoardId);
      final started = Completer<void>();
      final response = Completer<List<CardModel>>();
      when(() => mockNetworkInfo.isConnected).thenAnswer((_) async => true);
      when(() => mockCardRemote.getCards(testBoardId)).thenAnswer((_) {
        started.complete();
        return response.future;
      });
      final fetching = cardRepository.fetchCards(testBoardId);
      await started.future;
      await cardRepository.moveCardAtIndex(
        boardId: testBoardId,
        cardId: 'order-m',
        targetColumnId: testColumnId2,
        index: 1,
      );
      response.complete(before);
      final current = await fetching;
      expect(current.map((c) => c.id), ['order-a', 'order-m', 'order-b']);
      expect(current.map((c) => c.position), [65536, 131072, 196608]);
      expect(
        (await cardLocalDataSource.getCardById('order-m'))!.columnId,
        testColumnId2,
      );
    },
  );
}

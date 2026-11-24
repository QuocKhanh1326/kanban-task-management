import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:taks_management_kanban/core/database/app_database.dart';
import 'package:taks_management_kanban/core/database/delta_sync.dart';
import 'package:taks_management_kanban/features/board/data/datasources/my_tasks_remote_data_source.dart';
import 'package:taks_management_kanban/features/board/data/models/board_member_model.dart';
import 'package:taks_management_kanban/core/database/sync_metadata_local_data_source.dart';
import 'package:taks_management_kanban/core/errors/failures.dart';
import 'package:taks_management_kanban/core/services/network_info_service.dart';
import 'package:taks_management_kanban/features/board/data/datasources/board_local_data_source.dart';
import 'package:taks_management_kanban/features/board/data/datasources/card_local_data_source.dart';
import 'package:taks_management_kanban/features/board/data/models/board_model.dart';
import 'package:taks_management_kanban/features/board/data/models/card_model.dart';
import 'package:taks_management_kanban/features/board/data/models/column_model.dart';
import 'package:taks_management_kanban/features/board/data/repositories/my_tasks_repository_impl.dart';

class _Network extends Mock implements NetworkInfoService {}

class _Remote extends Mock implements MyTasksRemoteDataSource {}

void main() {
  late Database db;
  late CardLocalDataSource cards;
  late SyncMetadataLocalDataSource metadata;
  late MyTasksRepositoryImpl repository;
  late _Network network;
  var account = 'me';
  late _Remote remote;
  late List<BoardModel> remoteBoards;
  late List<CardModel> remoteCards;
  late List<ColumnModel> remoteColumns;

  setUp(() async {
    sqfliteFfiInit();
    account = 'me';

    db = await AppDatabase.instance.openAppDatabase(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    AppDatabase.instance.accountIdProvider = () => account;
    final boards = BoardLocalDataSource(database: db);
    cards = CardLocalDataSource(database: db);
    metadata = SyncMetadataLocalDataSource(database: db);
    await boards.saveBoard(
      const BoardModel(id: 'b', title: 'Bảng của tôi', ownerId: 'owner'),
    );
    await cards.saveColumn(
      const ColumnModel(id: 'c', boardId: 'b', title: 'Chờ duyệt', position: 1),
    );
    await cards.saveCard(
      const CardModel(
        id: 'mine',
        boardId: 'b',
        columnId: 'c',
        title: 'Việc được giao',
        position: 1,
        assignees: [
          {'id': 'me', 'name': 'An'},
          {'id': 'other', 'name': 'Bình'},
        ],
      ),
    );
    await cards.saveCard(
      const CardModel(
        id: 'other',
        boardId: 'b',
        columnId: 'c',
        title: 'Việc người khác',
        position: 2,
        assignees: [
          {'id': 'other', 'name': 'Bình'},
        ],
      ),
    );
    network = _Network();
    when(() => network.isConnected).thenAnswer((_) async => false);
    remote = _Remote();
    remoteBoards = [
      const BoardModel(id: 'b', title: 'Bảng mới', ownerId: 'owner'),
    ];
    remoteCards = [
      (await cards.getCardById('mine'))!.copyWith(title: 'Tên máy chủ'),
    ];
    remoteColumns = [
      const ColumnModel(id: 'c', boardId: 'b', title: 'Cột mới', position: 1),
    ];
    when(remote.getBoards).thenAnswer((_) async => remoteBoards);
    when(() => remote.getAssignedCards('me'))
        .thenAnswer((_) async => remoteCards);
    when(() => remote.getColumns(any())).thenAnswer((_) async => remoteColumns);
    when(() => remote.getMembers(any()))
        .thenAnswer((_) async => <BoardMemberModel>[]);
    repository = MyTasksRepositoryImpl(
      accountId: 'me',
      currentAccountId: () => account,
      database: db,
      network: network,
      remoteDataSource: remote,
    );
  });
  tearDown(() async {
    AppDatabase.instance.accountIdProvider = null;
    await AppDatabase.instance.close();
  });

  test('Đọc đúng thẻ được giao từ cache và phân biệt cache một phần', () async {
    final snapshot = await repository.read();
    expect(snapshot.tasks.map((task) => task.card.id), ['mine']);
    expect(snapshot.tasks.single.column.title, 'Chờ duyệt');
    expect(snapshot.hasSnapshot, isFalse);
    final offline = await repository.refresh();
    expect(offline.isOffline, isTrue);
    verifyNever(() => remote.getAssignedCards(any()));
  });

  test(
    'Bộ lọc chứa cả bảng không có việc được giao, bỏ bảng lưu trữ và mất quyền',
    () async {
      final boards = BoardLocalDataSource(database: db);
      await boards.saveBoards([
        const BoardModel(
          id: 'empty',
          title: 'Bảng chưa giao việc',
          ownerId: 'me',
        ),
        const BoardModel(
          id: 'archived',
          title: 'Bảng lưu trữ',
          ownerId: 'me',
          isArchived: true,
        ),
        const BoardModel(
          id: 'revoked',
          title: 'Bảng mất quyền',
          ownerId: 'other',
        ),
      ]);
      await metadata.setLastSyncedAt('revoked_board:revoked', DateTime.now());
      final snapshot = await repository.read();
      expect(
        snapshot.boards.map((board) => board.id),
        unorderedEquals(['b', 'empty']),
      );
      expect(snapshot.tasks.map((task) => task.card.id), ['mine']);
      expect(
        (await repository.refresh()).boards.map((board) => board.id),
        unorderedEquals(['b', 'empty']),
      );
    },
  );

  test(
    'Gỡ người phụ trách hoặc thu hồi quyền loại thẻ khỏi danh sách',
    () async {
      final saved = await cards.getCardById('mine');
      await cards.saveCard(saved!.copyWith(assignees: []));
      expect((await repository.read()).tasks, isEmpty);
      await cards.saveCard(saved);
      await metadata.setLastSyncedAt('revoked_board:b', DateTime.now());
      expect((await repository.read()).tasks, isEmpty);
    },
  );

  test('Bảng lưu trữ và thẻ đã xóa không còn xuất hiện', () async {
    await db.update(
      'local_boards',
      {'is_archived': 1},
      where: 'id = ?',
      whereArgs: ['b'],
    );
    expect((await repository.read()).tasks, isEmpty);
    await db.update(
      'local_boards',
      {'is_archived': 0},
      where: 'id = ?',
      whereArgs: ['b'],
    );
    await cards.deleteCard('mine');
    expect((await repository.read()).tasks, isEmpty);
  });

  test('Làm mới chưa hoàn tất không được đánh dấu danh sách đầy đủ', () async {
    when(() => network.isConnected).thenAnswer((_) async => true);
    when(() => remote.getMembers(any()))
        .thenThrow(const ServerFailure('Tải chưa hoàn tất'));
    final unfinished = MyTasksRepositoryImpl(
      accountId: 'me',
      currentAccountId: () => account,
      database: db,
      network: network,
      remoteDataSource: remote,
    );
    await expectLater(unfinished.refresh(), throwsA(isA<ServerFailure>()));
    expect((await unfinished.read()).tasks.single.card.id, 'mine');
    expect((await unfinished.read()).hasSnapshot, isFalse);
  });

  test(
    'Làm mới không gọi đồng bộ toàn tài khoản và từ chối tài khoản cũ',
    () async {
      when(() => network.isConnected).thenAnswer((_) async => true);
      expect((await repository.refresh()).hasSnapshot, isTrue);
      verify(() => remote.getAssignedCards('me')).called(1);
      verify(remote.getBoards).called(1);
      verify(() => remote.getColumns(['b'])).called(1);
      account = 'new-account';
      await expectLater(repository.read(), throwsA(isA<AuthFailure>()));
    },
  );
  test(
    'Gỡ giao chỉ xóa liên kết của tôi, giữ thẻ và người phụ trách khác',
    () async {
      when(() => network.isConnected).thenAnswer((_) async => true);
      remoteCards = [];
      remoteBoards = [
        ...remoteBoards,
        const BoardModel(id: 'empty', title: 'Bảng trống', ownerId: 'me'),
      ];
      final result = await repository.refresh();
      expect(result.tasks, isEmpty);
      expect(result.boards.map((b) => b.id), unorderedEquals(['b', 'empty']));
      final kept = await cards.getCardById('mine');
      expect(kept, isNotNull);
      expect(kept!.assignees.map((a) => a['id']), ['other']);
      expect(await cards.getCardById('other'), isNotNull);
      expect(result.hasSnapshot, isTrue);
    },
  );

  test(
    'Mất quyền không còn việc của tôi, không xóa hàng đợi hoặc cache bảng',
    () async {
      when(() => network.isConnected).thenAnswer((_) async => true);
      remoteBoards = [];
      remoteCards = [];
      final result = await repository.refresh();
      expect(result.tasks, isEmpty);
      expect(result.boards, isEmpty);
      expect(await db.query(AppDatabase.tableCards), hasLength(2));
      expect(await metadata.getLastSyncedAt('revoked_board:b'), isNotNull);
    },
  );

  Future<void> pending(String id, String type, Map<String, dynamic> payload) =>
      db
          .insert(AppDatabase.tablePendingMutations, {
            'id': 'pending-$id',
            'entity_id': id,
            'mutation_type': type,
            'payload': jsonEncode(payload),
            'status': 'pending',
            'created_at': DateTime.now().toUtc().toIso8601String(),
            'retry_count': 0,
          })
          .then((_) {});

  test(
    'Không đè sửa ngoại tuyến hoặc làm mất thẻ tạo và giao chưa gửi',
    () async {
      when(() => network.isConnected).thenAnswer((_) async => true);
      final mine = (await cards.getCardById('mine'))!;
      await cards.saveCard(
        mine.copyWith(title: 'Tên chưa gửi', priority: 'HIGH'),
      );
      await pending('mine', 'updateCard', {'title': 'Tên chưa gửi'});
      await cards.saveCard(
        mine.copyWith(id: 'local-new', title: 'Thẻ mới ngoại tuyến'),
      );
      await pending('local-new', 'createCard', {
        'board_id': 'b',
        'column_id': 'c',
      });
      final result = await repository.refresh();
      expect(
        result.tasks.map((t) => t.card.title),
        containsAll(['Tên chưa gửi', 'Thẻ mới ngoại tuyến']),
      );
      expect((await cards.getCardById('mine'))!.priority, 'HIGH');
      expect(await db.query(AppDatabase.tablePendingMutations), hasLength(2));
    },
  );

  test('Không hồi sinh người phụ trách vừa gỡ ngoại tuyến', () async {
    when(() => network.isConnected).thenAnswer((_) async => true);
    final mine = (await cards.getCardById('mine'))!;
    await cards.saveCard(
      mine.copyWith(
        assignees: [
          {'id': 'other', 'name': 'Bình'},
        ],
      ),
    );
    await pending('mine:me', 'unassignUser', {
      'card_id': 'mine',
      'user_id': 'me',
    });
    expect((await repository.refresh()).tasks, isEmpty);
    expect(await db.query(AppDatabase.tablePendingMutations), hasLength(1));
  });

  test(
    'Phản hồi cũ sau ghi mới không đè cache hoặc đánh dấu snapshot',
    () async {
      when(() => network.isConnected).thenAnswer((_) async => true);
      final started = Completer<void>();
      final columns = Completer<List<ColumnModel>>();
      when(() => remote.getColumns(any())).thenAnswer((_) {
        started.complete();
        return columns.future;
      });
      final refreshing = repository.refresh();
      await started.future;
      invalidateRemoteReads();
      await cards.saveCard(
        (await cards.getCardById('mine'))!.copyWith(title: 'Ghi mới hơn'),
      );
      columns.complete(remoteColumns);
      final result = await refreshing;
      expect(result.tasks.single.card.title, 'Ghi mới hơn');
      expect(result.hasSnapshot, isFalse);
    },
  );

  test('Thiếu cột cha phải rollback, không ghi snapshot đầy đủ', () async {
    when(() => network.isConnected).thenAnswer((_) async => true);
    remoteCards = [remoteCards.single.copyWith(columnId: 'missing')];
    await expectLater(repository.refresh(), throwsA(isA<ServerFailure>()));
    expect((await cards.getCardById('mine'))!.title, 'Việc được giao');
    expect((await repository.read()).hasSnapshot, isFalse);
  });

  test('Bảng và thẻ được giao bắt đầu tải song song', () async {
    when(() => network.isConnected).thenAnswer((_) async => true);
    final boardGate = Completer<List<BoardModel>>();
    final cardGate = Completer<List<CardModel>>();
    var started = 0;
    when(remote.getBoards).thenAnswer((_) {
      started++;
      return boardGate.future;
    });
    when(() => remote.getAssignedCards('me')).thenAnswer((_) {
      started++;
      return cardGate.future;
    });
    final refreshing = repository.refresh();
    await pumpEventQueue();
    expect(started, 2);
    boardGate.complete(remoteBoards);
    cardGate.complete(remoteCards);
    expect((await refreshing).tasks.single.card.title, 'Tên máy chủ');
  });

  test(
    'Đổi tài khoản trong lúc đọc không ghi dữ liệu hoặc marker phiên cũ',
    () async {
      when(() => network.isConnected).thenAnswer((_) async => true);
      when(() => remote.getMembers(any())).thenAnswer((_) async {
        account = 'another';
        return <BoardMemberModel>[];
      });
      await expectLater(repository.refresh(), throwsA(isA<StateError>()));
      final cached = await db.query(
        AppDatabase.tableCards,
        where: 'id = ?',
        whereArgs: ['mine'],
      );
      expect(cached.single['title'], 'Việc được giao');
      expect(await db.query(AppDatabase.tableSyncMetadata), isEmpty);
    },
  );
}

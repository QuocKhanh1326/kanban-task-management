part of '../offline_first_repository_test.dart';

void _registerBoardCreationCases(_OfflineRepositoryFixture fixture) {
  test('OFF-BOARD: Tạo bảng trả cache và queue mà không chờ máy chủ', () async {
    AppDatabase.instance.accountIdProvider = () => 'offline-owner';
    addTearDown(() => AppDatabase.instance.accountIdProvider = null);
    when(() => fixture.mockNetworkInfo.isConnected)
        .thenAnswer((_) async => false);
    final board = await fixture.boardRepository.createBoard(
      title: 'Bảng ngoại tuyến',
    );
    expect(board, isNot(isA<BoardModel>()));
    expect(board.id, matches(RegExp(r'^[0-9a-f-]{36}$')));
    expect(board.ownerId, 'offline-owner');
    expect(
      (await fixture.boardLocalDataSource.getBoardById(board.id))?.title,
      'Bảng ngoại tuyến',
    );
    final pending = (await fixture.mutationQueue.getPendingMutations())
        .singleWhere((m) => m.type == MutationType.createBoard);
    expect(pending.mutationType, 'createBoard');
    expect(pending.entityId, board.id);
    verifyNever(
      () => fixture.mockBoardRemote.createBoard(
        title: any(named: 'title'),
        description: any(named: 'description'),
        backgroundColor: any(named: 'backgroundColor'),
        isPrivate: any(named: 'isPrivate'),
      ),
    );
  });

  test('OFF-BOARD: Mở bảng chưa đồng bộ không chờ dữ liệu máy chủ', () async {
    AppDatabase.instance.accountIdProvider = () => 'offline-owner';
    addTearDown(() => AppDatabase.instance.accountIdProvider = null);
    when(() => fixture.mockNetworkInfo.isConnected)
        .thenAnswer((_) async => true);
    final board = await fixture.boardRepository.createBoard(title: 'Bảng mới');
    for (final status in ['pending', 'syncing', 'failed']) {
      await fixture.db.update(AppDatabase.tablePendingMutations, {
        'status': status,
      });
      expect(await fixture.boardRepository.getBoardById(board.id), board);
      expect(await fixture.boardRepository.fetchColumns(board.id), isEmpty);
      expect(
        await fixture.boardRepository.fetchBoardMembers(board.id),
        isEmpty,
      );
      expect(await fixture.cardRepository.fetchCards(board.id), isEmpty);
    }
    verifyNever(() => fixture.mockBoardRemote.getBoardById(any()));
    verifyNever(() => fixture.mockBoardRemote.getColumns(any()));
    verifyNever(() => fixture.mockBoardRemote.getBoardMembers(any()));
    verifyNever(() => fixture.mockCardRemote.getCards(any()));
  });

  test(
    'OFF-BOARD: Bảng lỗi chặn con; thử lại gửi bảng rồi cột rồi thẻ',
    () async {
      AppDatabase.instance.accountIdProvider = () => 'offline-owner';
      addTearDown(() => AppDatabase.instance.accountIdProvider = null);
      when(() => fixture.mockNetworkInfo.isConnected)
          .thenAnswer((_) async => false);
      final board = await fixture.boardRepository.createBoard(
        title: 'Bảng mới',
      );
      final column = await fixture.boardRepository.createColumn(
        boardId: board.id,
        title: 'Cột mới',
        position: 1,
      );
      await fixture.cardRepository.createCard(
        boardId: board.id,
        columnId: column.id,
        title: 'Thẻ mới',
        position: 1,
      );
      var failBoard = true;
      final sent = <MutationType>[];
      final worker = OfflineSyncWorker(
        queue: fixture.mutationQueue,
        accountId: () => 'offline-owner',
        isConnected: () async => true,
        send: (mutation) async {
          if (mutation.type == MutationType.createBoard && failBoard) {
            throw const FormatException('Chưa thể tạo bảng.');
          }
          sent.add(mutation.type!);
        },
      );
      addTearDown(worker.dispose);
      await worker.sync();
      expect(sent, isEmpty);
      expect(
        (await fixture.boardLocalDataSource.getBoardById(board.id))?.title,
        'Bảng mới',
      );
      failBoard = false;
      await worker.retryFailed();
      expect(sent, [
        MutationType.createBoard,
        ...List.filled(6, MutationType.createLabel),
        MutationType.createColumn,
        MutationType.createCard,
      ]);
      expect(await fixture.mutationQueue.getPendingCount(), 0);
    },
  );

  test(
    'OFF-BOARD: Đối soát không ẩn bảng đang chờ tạo và chưa gửi con',
    () async {
      await fixture.db.insert(AppDatabase.tablePendingMutations, {
        'id': 'board-create',
        'entity_id': testBoardId,
        'mutation_type': 'createBoard',
        'payload': jsonEncode({'title': 'Bảng', 'owner_id': 'owner'}),
        'status': 'pending',
        'created_at': '2026-10-26T00:00:00Z',
        'retry_count': 0,
      });
      await fixture.boardLocalDataSource.reconcileBoards([]);
      expect(
        await fixture.boardLocalDataSource.getBoardById(testBoardId),
        isNotNull,
      );
      await fixture.mutationQueue.enqueueMutation(
        entityId: testColumnId1,
        type: MutationType.createColumn,
        payload: {'board_id': testBoardId, 'title': 'Cột', 'position': 1},
      );
      final child = (await fixture.mutationQueue.getPendingMutations())
          .firstWhere((m) => m.entityId == testColumnId1);
      var sent = false;
      await fixture.mutationQueue.dispatch(child, () async {
        sent = true;
      });
      expect(sent, isFalse);
    },
  );
}

part of '../offline_first_repository_test.dart';

void _registerBoardDeleteCases(_OfflineRepositoryFixture fixture) {
  test(
    'FR-08.3: Lưu trữ và mở lại cột giữ nguyên thẻ, chỉ gửi cờ trạng thái',
    () async {
      when(() => fixture.mockNetworkInfo.isConnected)
          .thenAnswer((_) async => false);
      final card = CardModel(
        id: 'card-kept-with-column',
        boardId: testBoardId,
        columnId: testColumnId1,
        title: 'Thẻ cần giữ',
        position: 1000,
        createdAt: DateTime.utc(2026, 11, 1),
      );
      await fixture.cardLocalDataSource.saveCards(testBoardId, [card]);

      await fixture.boardRepository.setColumnArchived(testColumnId1, true);
      expect(
        (await fixture.boardRepository.fetchColumns(testBoardId))
            .first
            .isArchived,
        isTrue,
      );
      expect(
        (await fixture.cardLocalDataSource.getColumns(testBoardId))
            .map((c) => c.id),
        isNot(contains(testColumnId1)),
      );
      expect(
        (await fixture.cardLocalDataSource.getCardById(card.id))?.columnId,
        testColumnId1,
      );
      final archive =
          (await fixture.mutationQueue.getPendingMutations()).single;
      expect(archive.mutationType, 'updateColumn');
      expect(archive.payloadMap['is_archived'], isTrue);

      await fixture.boardRepository.setColumnArchived(testColumnId1, false);
      expect(
        (await fixture.boardRepository.fetchColumns(testBoardId))
            .first
            .isArchived,
        isFalse,
      );
      expect(
        (await fixture.cardLocalDataSource.getCardById(card.id))?.columnId,
        testColumnId1,
      );
      final restore =
          (await fixture.mutationQueue.getPendingMutations()).single;
      expect(restore.mutationType, 'updateColumn');
      expect(restore.payloadMap['is_archived'], isFalse);
    },
  );

  test(
    'FR-15.1: Lưu trữ rồi mở lại bảng giữ nguyên cột, thẻ và dấu sao',
    () async {
      when(() => fixture.mockNetworkInfo.isConnected)
          .thenAnswer((_) async => true);
      when(() => fixture.mockBoardRemote.archiveBoard(testBoardId, any()))
          .thenAnswer((_) async {});
      await fixture.boardRepository.setStarred(testBoardId, true);
      final card = CardModel(
        id: 'card-archive',
        boardId: testBoardId,
        columnId: testColumnId1,
        title: 'Thẻ giữ lại',
        position: 1000,
        createdAt: DateTime.utc(2026, 1, 1),
      );
      await fixture.cardLocalDataSource.saveCards(testBoardId, [card]);

      await fixture.boardRepository.archiveBoard(testBoardId, true);
      final archived =
          (await fixture.boardRepository.readCachedBoards()).single;
      expect(archived.isArchived, isTrue);
      expect(archived.isStarred, isTrue);
      expect(
        await fixture.boardLocalDataSource.getBoards(isArchived: false),
        isEmpty,
      );

      await fixture.boardRepository.archiveBoard(testBoardId, false);
      final reopened =
          (await fixture.boardRepository.readCachedBoards()).single;
      expect(reopened.id, archived.id);
      expect(reopened.isArchived, isFalse);
      expect(reopened.isStarred, isTrue);
      expect(
        (await fixture.cardLocalDataSource.getCards(testBoardId)).single.id,
        card.id,
      );
      expect(reopened.totalTasks, 1);
    },
  );

  test(
    'RA-05A: Biên Repository trả entity từ cache cho bảng, cột và thành viên',
    () async {
      when(() => fixture.mockNetworkInfo.isConnected)
          .thenAnswer((_) async => false);
      await fixture.boardLocalDataSource.saveMembers(testBoardId, [
        const BoardMemberModel(
          id: 'member-domain',
          boardId: testBoardId,
          userId: 'user-owner-001',
          role: 'OWNER',
          fullName: 'Chủ bảng',
        ),
      ]);
      final boards = await fixture.boardRepository.fetchBoards();
      final board = await fixture.boardRepository.getBoardById(testBoardId);
      final columns = await fixture.boardRepository.fetchColumns(testBoardId);
      final members = await fixture.boardRepository.fetchBoardMembers(
        testBoardId,
      );
      expect(boards.single, isNot(isA<BoardModel>()));
      expect(board, isNot(isA<BoardModel>()));
      expect(columns.first, isNot(isA<ColumnModel>()));
      expect(members.single, isNot(isA<BoardMemberModel>()));
      expect(board.id, testBoardId);
      expect(columns.map((c) => c.id), [testColumnId1, testColumnId2]);
      expect(members.single.role, 'OWNER');
      expect(
        (await fixture.boardRepository.watchBoards().first).single,
        isNot(isA<BoardModel>()),
      );
      expect(
        (await fixture.boardRepository.watchColumns(testBoardId).first).first,
        isNot(isA<ColumnModel>()),
      );
      verifyNever(() => fixture.mockBoardRemote.getBoards());
    },
  );

  test('BOARD-DELETE: Phản hồi máy chủ cũ không khôi phục bảng đã xóa trong SQLite', () async {
    when(() => fixture.mockNetworkInfo.isConnected)
        .thenAnswer((_) async => true);
    final response = Completer<List<BoardModel>>();
    final started = Completer<void>();
    final board = (await fixture.boardLocalDataSource.getBoardById(
      testBoardId,
    ))!;
    when(() => fixture.mockBoardRemote.getBoards()).thenAnswer((_) {
      started.complete();
      return response.future;
    });
    when(() => fixture.mockBoardRemote.deleteBoard(testBoardId))
        .thenAnswer((_) async {});
    final read = fixture.boardRepository.fetchBoards();
    await started.future;
    await fixture.boardRepository.deleteBoard(testBoardId);
    response.complete([board]);
    expect(await read, isEmpty);
    expect(
      await fixture.boardLocalDataSource.getBoardById(testBoardId),
      isNull,
    );
  });

  test(
    'BOARD-DELETE: Không xóa bảng khi lệnh tạo có thể còn được gửi lại',
    () async {
      AppDatabase.instance.accountIdProvider = () => 'offline-owner';
      addTearDown(() => AppDatabase.instance.accountIdProvider = null);
      final board = await fixture.boardRepository.createBoard(
        title: 'Bảng chưa đồng bộ',
      );
      when(() => fixture.mockBoardRemote.deleteBoard(board.id))
          .thenAnswer((_) async {});
      await expectLater(
        fixture.boardRepository.deleteBoard(board.id),
        throwsA(isA<ServerFailure>()),
      );
      verifyNever(() => fixture.mockBoardRemote.deleteBoard(any()));
      expect(
        await fixture.boardLocalDataSource.getBoardById(board.id),
        isNotNull,
      );
    },
  );

  test(
    'BOARD-DELETE: Xóa bảng đã xác nhận dọn lệnh con, giữ lệnh bảng khác',
    () async {
      when(() => fixture.mockBoardRemote.deleteBoard(testBoardId))
          .thenAnswer((_) async {});
      await fixture.mutationQueue.enqueueMutation(
        entityId: testColumnId1,
        type: MutationType.updateColumn,
        payload: {'board_id': testBoardId, 'title': 'Đổi tên'},
      );
      await fixture.mutationQueue.enqueueMutation(
        entityId: 'comment-deleted',
        type: MutationType.deleteComment,
        payload: {'card_id': 'card-deleted', 'board_id': testBoardId},
      );
      await fixture.mutationQueue.enqueueMutation(
        entityId: 'other-column',
        type: MutationType.updateColumn,
        payload: {'board_id': 'other-board', 'title': 'Giữ lại'},
      );
      await fixture.boardRepository.deleteBoard(testBoardId);
      expect(
        (await fixture.mutationQueue.getPendingMutations()).map(
          (m) => m.entityId,
        ),
        ['other-column'],
      );
    },
  );

  test(
    'BOARD-DELETE: Mặc định theo tài khoản đối soát và xóa không tự khóa DB',
    () async {
      final root = AppDatabase.instance;
      final target = await root
          .forAccount('delete-account')
          .openAppDatabase(path: inMemoryDatabasePath);
      root.accountIdProvider = () => 'delete-account';
      addTearDown(() => root.accountIdProvider = null);
      await root.recoverLegacyData(confirmedAccountId: 'delete-account');
      final source = BoardLocalDataSource();
      when(() => fixture.mockNetworkInfo.isConnected)
          .thenAnswer((_) async => true);
      final board = (await source.getBoardById(testBoardId))!;
      when(() => fixture.mockBoardRemote.getBoards())
          .thenAnswer((_) async => [board]);
      when(() => fixture.mockBoardRemote.deleteBoard(testBoardId))
          .thenAnswer((_) async {});
      final repository = BoardRepositoryImpl(
        remoteDataSource: fixture.mockBoardRemote,
        networkInfo: fixture.mockNetworkInfo,
      );
      await repository.fetchBoards().timeout(const Duration(seconds: 2));
      await repository
          .deleteBoard(testBoardId)
          .timeout(const Duration(seconds: 2));
      expect(await target.query(AppDatabase.tableBoards), isEmpty);
    },
  );
}

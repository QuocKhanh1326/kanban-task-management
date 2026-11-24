part of '../offline_first_repository_test.dart';

void _registerDeltaSessionCases(_OfflineRepositoryFixture fixture) {
  group('OFF-03: Tính toàn vẹn dữ liệu ngoại tuyến', () {
    test('Dashboard đếm thành viên đã lưu của từng bảng', () async {
      final boards = fixture.boardLocalDataSource;
      final initial = (await boards.getBoards()).singleWhere(
        (board) => board.id == testBoardId,
      );
      expect(initial.membersCount, 0);
      await boards.saveMembers(testBoardId, [
        for (var i = 0; i < 4; i++)
          BoardMemberModel(
            id: 'member-$i',
            boardId: testBoardId,
            userId: 'user-$i',
            fullName: 'Thành viên $i',
            avatarUrl: 'https://example.test/avatar-$i.png',
            joinedAt: DateTime.utc(2026, 1, i + 1),
          ),
      ]);
      final updated = (await boards.getBoards()).singleWhere(
        (board) => board.id == testBoardId,
      );
      expect(updated.membersCount, 4);
      final board = updated.toEntity();
      expect(board.memberPreviews.map((member) => member.avatarUrl), [
        for (var i = 0; i < 3; i++) 'https://example.test/avatar-$i.png',
      ]);
      expect(board.copyWith(memberPreviews: const []), isNot(board));
    });
    test(
      'Số việc chỉ được xác nhận sau lượt tải thẻ, kể cả bảng rỗng',
      () async {
        Future<bool> countsKnown() async =>
            (await fixture.boardRepository.readCachedBoards())
                .singleWhere((board) => board.id == testBoardId)
                .taskCountsKnown;

        expect(await countsKnown(), isFalse);
        when(() => fixture.mockNetworkInfo.isConnected)
            .thenAnswer((_) async => false);
        expect(await fixture.cardRepository.fetchCards(testBoardId), isEmpty);
        expect(await countsKnown(), isFalse);

        when(() => fixture.mockNetworkInfo.isConnected)
            .thenAnswer((_) async => true);
        when(() => fixture.mockCardRemote.getCards(testBoardId))
            .thenAnswer((_) async => []);
        expect(await fixture.cardRepository.fetchCards(testBoardId), isEmpty);
        expect(await countsKnown(), isTrue);
      },
    );
    test(
      'Hai lượt tải cột lần đầu cùng nhận dữ liệu máy chủ khi worker chạy',
      () async {
        await fixture.cardLocalDataSource.deleteColumn(testColumnId1);
        await fixture.cardLocalDataSource.deleteColumn(testColumnId2);
        when(() => fixture.mockNetworkInfo.isConnected)
            .thenAnswer((_) async => true);
        final requested = Completer<void>();
        final response = Completer<List<ColumnModel>>();
        when(() => fixture.mockBoardRemote.getColumns(testBoardId))
            .thenAnswer((_) {
              if (!requested.isCompleted) requested.complete();
              return response.future;
            });
        final first = fixture.boardRepository.fetchColumns(testBoardId);
        await requested.future;
        beginRemoteRead('board_columns_$testBoardId', supersede: false);
        final second = fixture.boardRepository.fetchColumns(testBoardId);
        await Future<void>.delayed(Duration.zero);
        response.complete([
          ColumnModel(
            id: testColumnId1,
            boardId: testBoardId,
            title: 'Cột máy chủ',
            position: 1000,
            createdAt: DateTime.utc(2026),
          ),
        ]);
        final results = await Future.wait([first, second]);
        expect(
          results.map((columns) => columns.map((column) => column.id).toList()),
          [
            [testColumnId1],
            [testColumnId1],
          ],
        );
        verify(() => fixture.mockBoardRemote.getColumns(testBoardId)).called(1);
      },
    );
    test(
      'OFF-03-B: Lỗi mạng sau đổi phiên không trả cache tài khoản cũ',
      () async {
        String? account = 'account-a';
        AppDatabase.instance.accountIdProvider = () => account;
        addTearDown(() => AppDatabase.instance.accountIdProvider = null);
        await fixture.cardLocalDataSource.saveCard(
          const CardModel(
            id: 'private-cache',
            boardId: testBoardId,
            columnId: testColumnId1,
            title: 'Chỉ tài khoản A được xem',
            position: 1000,
          ),
        );
        when(() => fixture.mockNetworkInfo.isConnected)
            .thenAnswer((_) async => true);
        when(() => fixture.mockCardRemote.getCards(testBoardId))
            .thenAnswer((_) async {
              account = 'account-b';
              throw Exception('Mất mạng trong phiên cũ');
            });
        await expectLater(
          fixture.cardRepository.fetchCards(testBoardId),
          throwsStateError,
        );
      },
    );
    test('OFF-03-H: Lần tải đầu lưu cột cha trước khi lưu thẻ con', () async {
      when(() => fixture.mockNetworkInfo.isConnected)
          .thenAnswer((_) async => true);
      await fixture.cardLocalDataSource.deleteColumn(testColumnId1);
      await fixture.cardLocalDataSource.deleteColumn(testColumnId2);
      when(() => fixture.mockBoardRemote.getColumns(testBoardId)).thenAnswer(
        (_) async => [
          const ColumnModel(
            id: testColumnId1,
            boardId: testBoardId,
            title: 'Cột máy chủ',
            position: 1000,
          ),
        ],
      );
      when(() => fixture.mockBoardRemote.getBoardById(testBoardId)).thenAnswer(
        (_) async => const BoardModel(
          id: testBoardId,
          title: 'Bảng máy chủ',
          ownerId: 'owner',
        ),
      );
      when(() => fixture.mockCardRemote.getCards(testBoardId)).thenAnswer(
        (_) async => [
          const CardModel(
            id: 'first-load-card',
            boardId: testBoardId,
            columnId: testColumnId1,
            title: 'Thẻ lần đầu',
            position: 1000,
          ),
        ],
      );
      final repository = CardRepositoryImpl(
        parentRepository: fixture.boardRepository,
        remoteDataSource: fixture.mockCardRemote,
        localDataSource: fixture.cardLocalDataSource,
        syncMetadata: fixture.syncMetadata,
        mutationQueue: fixture.mutationQueue,
        networkInfo: fixture.mockNetworkInfo,
      );
      expect(
        (await repository.fetchCards(testBoardId)).single.id,
        'first-load-card',
      );
    });
    test('OFF-03-H: Không có dữ liệu mới thì giữ nguyên mốc đồng bộ', () async {
      when(() => fixture.mockNetworkInfo.isConnected)
          .thenAnswer((_) async => true);
      final before = DateTime.utc(2026, 1, 1);
      await fixture.syncMetadata.setLastSyncedAt(
        'board_cards_$testBoardId',
        before,
      );
      final repository = CardRepositoryImpl(
        remoteDataSource: DeltaCardRemote([]),
        localDataSource: fixture.cardLocalDataSource,
        syncMetadata: fixture.syncMetadata,
        mutationQueue: fixture.mutationQueue,
        networkInfo: fixture.mockNetworkInfo,
      );
      expect(await repository.fetchCards(testBoardId), isEmpty);
      expect(
        await fixture.syncMetadata.getLastSyncedAt('board_cards_$testBoardId'),
        before,
      );
    });

    test(
      'OFF-03-H: Ghi delta thất bại không nâng mốc hoặc lưu dữ liệu dở dang',
      () async {
        when(() => fixture.mockNetworkInfo.isConnected)
            .thenAnswer((_) async => true);
        final before = DateTime.utc(2026, 1, 1);
        await fixture.syncMetadata.setLastSyncedAt(
          'board_cards_$testBoardId',
          before,
        );
        await fixture.cardLocalDataSource.saveCard(
          const CardModel(
            id: 'existing',
            boardId: testBoardId,
            columnId: testColumnId1,
            title: 'Cache ban đầu',
            position: 1000,
          ),
        );
        await fixture.db.execute('''
        CREATE TRIGGER reject_delta BEFORE INSERT ON local_cards
        BEGIN SELECT RAISE(ABORT, 'Từ chối delta'); END;
      ''');
        final repository = CardRepositoryImpl(
          remoteDataSource: DeltaCardRemote([
            CardModel(
              id: 'new-delta',
              boardId: testBoardId,
              columnId: testColumnId1,
              title: 'Chưa lưu được',
              position: 2000,
              updatedAt: DateTime.utc(2026, 1, 2),
            ),
          ]),
          localDataSource: fixture.cardLocalDataSource,
          syncMetadata: fixture.syncMetadata,
          mutationQueue: fixture.mutationQueue,
          networkInfo: fixture.mockNetworkInfo,
        );
        expect(
          (await repository.fetchCards(testBoardId)).single.id,
          'existing',
        );
        expect(
          await fixture.cardLocalDataSource.getCardById('new-delta'),
          isNull,
        );
        expect(
          await fixture.syncMetadata.getLastSyncedAt(
            'board_cards_$testBoardId',
          ),
          before,
        );
      },
    );
    test(
      'OFF-03-B: Đổi phiên lúc kiểm tra mạng không trả cache phiên trước',
      () async {
        String? account = 'account-a';
        AppDatabase.instance.accountIdProvider = () => account;
        addTearDown(() => AppDatabase.instance.accountIdProvider = null);
        when(() => fixture.mockNetworkInfo.isConnected).thenAnswer((_) async {
          account = 'account-b';
          return false;
        });
        await expectLater(
          fixture.cardRepository.fetchCards(testBoardId),
          throwsStateError,
        );
      },
    );
    test(
      'OFF-03-B: Phản hồi sau đổi tài khoản không hoàn tất queue phiên cũ',
      () async {
        String? account = 'account-a';
        AppDatabase.instance.accountIdProvider = () => account;
        addTearDown(() => AppDatabase.instance.accountIdProvider = null);
        when(() => fixture.mockNetworkInfo.isConnected)
            .thenAnswer((_) async => true);
        when(
          () => fixture.mockCardRemote.createCard(
            id: any(named: 'id'),
            boardId: any(named: 'boardId'),
            columnId: any(named: 'columnId'),
            title: any(named: 'title'),
            position: any(named: 'position'),
            description: any(named: 'description'),
          ),
        ).thenAnswer((invocation) async {
          account = 'account-b';
          return CardModel(
            id: invocation.namedArguments[#id] as String,
            boardId: testBoardId,
            columnId: testColumnId1,
            title: 'Phản hồi phiên cũ',
            position: 1000,
          );
        });
        await expectLater(
          fixture.cardRepository
              .createCard(
                id: 'old-session-card',
                boardId: testBoardId,
                columnId: testColumnId1,
                title: 'Dữ liệu A',
                position: 1000,
              )
              .then(
                (_) => fixture.dispatchPending(
                  'old-session-card',
                  MutationType.createCard,
                  () => fixture.mockCardRemote.createCard(
                    id: 'old-session-card',
                    boardId: testBoardId,
                    columnId: testColumnId1,
                    title: 'Dữ liệu A',
                    position: 1000,
                  ),
                  save: fixture.cardLocalDataSource.saveCard,
                ),
              ),
          throwsStateError,
        );
        expect(
          (await fixture.mutationQueue.getPendingMutations()).single.entityId,
          'old-session-card',
        );
        expect(
          (await fixture.cardLocalDataSource.getCardById('old-session-card'))!
              .title,
          'Dữ liệu A',
        );
      },
    );
    test(
      'OFF-03-G: BLoC hiển thị cache khi yêu cầu mạng còn đang chờ',
      () async {
        when(() => fixture.mockNetworkInfo.isConnected)
            .thenAnswer((_) async => true);
        const card = CardModel(
          id: 'cached-bloc',
          boardId: testBoardId,
          columnId: testColumnId1,
          title: 'Nội dung cục bộ',
          position: 1000,
        );
        await fixture.cardLocalDataSource.saveCard(card);
        final response = Completer<List<CardModel>>();
        when(() => fixture.mockCardRemote.getCards(testBoardId))
            .thenAnswer((_) => response.future);
        final bloc = CardBloc(repository: fixture.cardRepository);
        final loaded = Completer<bool>();
        final subscription = bloc.stream.listen((state) {
          if (state is CardLoaded && !loaded.isCompleted) loaded.complete(true);
        });
        bloc.add(const CardsFetchRequested(testBoardId));
        try {
          expect(
            await loaded.future.timeout(
              const Duration(seconds: 2),
              onTimeout: () => false,
            ),
            isTrue,
          );
          expect(response.isCompleted, isFalse);
        } finally {
          response.complete([card]);
          await subscription.cancel();
          await bloc.close();
        }
      },
    );
    test(
      'OFF-03-H: Repository dùng mốc cũ và chỉ lưu mốc từ dữ liệu máy chủ',
      () async {
        when(() => fixture.mockNetworkInfo.isConnected)
            .thenAnswer((_) async => true);
        final before = DateTime.utc(2026, 1, 1);
        final after = DateTime.utc(2026, 1, 2);
        await fixture.syncMetadata.setLastSyncedAt(
          'board_cards_$testBoardId',
          before,
        );
        final source = DeltaCardRemote([
          CardModel(
            id: 'delta-card',
            boardId: testBoardId,
            columnId: testColumnId1,
            title: 'Bản cập nhật',
            position: 1000,
            updatedAt: after,
          ),
        ]);
        final repository = CardRepositoryImpl(
          remoteDataSource: source,
          localDataSource: fixture.cardLocalDataSource,
          syncMetadata: fixture.syncMetadata,
          mutationQueue: fixture.mutationQueue,
          networkInfo: fixture.mockNetworkInfo,
        );
        await repository.fetchCards(testBoardId);
        expect(source.receivedStamp, before);
        expect(
          await fixture.syncMetadata.getLastSyncedAt(
            'board_cards_$testBoardId',
          ),
          after.subtract(const Duration(microseconds: 1)),
        );
      },
    );

    test('OFF-03-H: Tải máy chủ không ghi đè thẻ đang chờ gửi', () async {
      when(() => fixture.mockNetworkInfo.isConnected)
          .thenAnswer((_) async => false);
      final local = await fixture.cardRepository.createCard(
        id: 'pending-card',
        boardId: testBoardId,
        columnId: testColumnId1,
        title: 'Nội dung mới ở thiết bị',
        position: 1000,
      );
      when(() => fixture.mockNetworkInfo.isConnected)
          .thenAnswer((_) async => true);
      when(() => fixture.mockCardRemote.getCards(testBoardId)).thenAnswer(
        (_) async => [
          CardModel.fromEntity(local.copyWith(title: 'Nội dung cũ ở máy chủ')),
        ],
      );
      final cards = await fixture.cardRepository.fetchCards(testBoardId);
      expect(cards.single.title, 'Nội dung mới ở thiết bị');
    });

    test('OFF-03-G: Luồng đọc phát cache trước khi mạng hoàn tất', () async {
      when(() => fixture.mockNetworkInfo.isConnected)
          .thenAnswer((_) async => true);
      const local = CardModel(
        id: 'cached',
        boardId: testBoardId,
        columnId: testColumnId1,
        title: 'Đã lưu',
        position: 1000,
      );
      await fixture.cardLocalDataSource.saveCard(local);
      final response = Completer<List<CardModel>>();
      when(() => fixture.mockCardRemote.getCards(testBoardId))
          .thenAnswer((_) => response.future);
      final stream = fixture.cardRepository.watchCards(testBoardId);
      final first = Completer<void>();
      final results = <List<KanbanCard>>[];
      final done = stream.forEach((items) {
        results.add(items);
        if (!first.isCompleted) first.complete();
      });
      await first.future.timeout(const Duration(seconds: 2));
      expect(results.single.single.title, 'Đã lưu');
      expect(response.isCompleted, isFalse);
      response.complete([local.copyWith(title: 'Đã làm mới')]);
      await done;
      expect(results.last.single.title, 'Đã làm mới');
    });
  });
}

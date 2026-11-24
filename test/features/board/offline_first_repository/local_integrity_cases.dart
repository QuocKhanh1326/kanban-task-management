part of '../offline_first_repository_test.dart';

void _registerLocalIntegrityCases(_OfflineRepositoryFixture fixture) {
  group('OFF-03: Tính toàn vẹn dữ liệu ngoại tuyến', () {
    test(
      'Rà soát 7: Ảnh chụp không ghi đè bộ đếm đang chờ xóa bình luận',
      () async {
        when(() => fixture.mockNetworkInfo.isConnected)
            .thenAnswer((_) async => false);
        const card = CardModel(
          id: 'pending-count',
          boardId: testBoardId,
          columnId: testColumnId1,
          title: 'Chưa gửi lệnh xóa',
          position: 1,
          commentsCount: 4,
        );
        await fixture.cardLocalDataSource.saveCard(card);
        await fixture.commentLocalDataSource.saveComment(
          CommentModel(
            id: 'loaded-comment',
            cardId: card.id,
            userId: 'author',
            content: 'Đã tải',
            createdAt: DateTime.utc(2026),
          ),
        );
        await fixture.commentRepository.deleteComment('loaded-comment');
        await fixture.syncMetadata.setLastSyncedAt(
          'board_cards_$testBoardId',
          DateTime.utc(2026),
        );
        when(() => fixture.mockNetworkInfo.isConnected)
            .thenAnswer((_) async => true);
        final repository = CardRepositoryImpl(
          remoteDataSource: RelationCardRemote([card]),
          localDataSource: fixture.cardLocalDataSource,
          syncMetadata: fixture.syncMetadata,
          mutationQueue: fixture.mutationQueue,
          networkInfo: fixture.mockNetworkInfo,
        );
        expect(
          (await repository.fetchCards(testBoardId)).single.commentsCount,
          3,
        );
      },
    );

    test('Rà soát 1: Không ghi thẻ vào cột thuộc bảng khác', () async {
      when(() => fixture.mockNetworkInfo.isConnected)
          .thenAnswer((_) async => false);
      await fixture.boardLocalDataSource.saveBoard(
        const BoardModel(
          id: 'other-board',
          title: 'Bảng khác',
          ownerId: 'owner',
        ),
      );
      await fixture.cardLocalDataSource.saveColumn(
        const ColumnModel(
          id: 'other-column',
          boardId: 'other-board',
          title: 'Cột khác',
          position: 1,
        ),
      );
      await expectLater(
        fixture.cardRepository.createCard(
          boardId: testBoardId,
          columnId: 'other-column',
          title: 'Sai bảng',
          position: 1,
        ),
        throwsA(isA<DatabaseException>()),
      );
      expect(await fixture.mutationQueue.getPendingMutations(), isEmpty);
    });

    test('Rà soát 3: Xóa cột triệt tiêu cả queue con chưa gửi', () async {
      when(() => fixture.mockNetworkInfo.isConnected)
          .thenAnswer((_) async => false);
      final column = await fixture.boardRepository.createColumn(
        boardId: testBoardId,
        title: 'Cột tạm',
        position: 3,
      );
      final card = await fixture.cardRepository.createCard(
        boardId: testBoardId,
        columnId: column.id,
        title: 'Thẻ tạm',
        position: 1,
      );
      await fixture.commentRepository.addComment(card.id, 'Bình luận tạm');
      await fixture.boardRepository.deleteColumn(column.id);
      expect(await fixture.cardLocalDataSource.getCardById(card.id), isNull);
      expect(await fixture.mutationQueue.getPendingMutations(), isEmpty);
    });

    test(
      'Rà soát 3: Xóa thẻ giữ lệnh xóa cha và bỏ queue bình luận con',
      () async {
        when(() => fixture.mockNetworkInfo.isConnected)
            .thenAnswer((_) async => false);
        await fixture.cardLocalDataSource.saveCard(
          const CardModel(
            id: 'server-parent',
            boardId: testBoardId,
            columnId: testColumnId1,
            title: 'Đã có trên máy chủ',
            position: 1,
          ),
        );
        await fixture.commentRepository.addComment('server-parent', 'Chưa gửi');
        await fixture.cardRepository.deleteCard('server-parent');
        final pending = await fixture.mutationQueue.getPendingMutations();
        expect(pending, hasLength(1));
        expect(pending.single.mutationType, 'deleteCard');
      },
    );

    test('Rà soát 3: Hoãn xóa cột khi thẻ đang chờ chuyển ra ngoài', () async {
      when(() => fixture.mockNetworkInfo.isConnected)
          .thenAnswer((_) async => false);
      await fixture.cardLocalDataSource.saveCard(
        const CardModel(
          id: 'escaped-card',
          boardId: testBoardId,
          columnId: testColumnId1,
          title: 'Đang chuyển ra',
          position: 1,
        ),
      );
      await fixture.cardRepository.updateCardPosition(
        cardId: 'escaped-card',
        targetColumnId: testColumnId2,
        newPosition: 2,
      );
      when(() => fixture.mockNetworkInfo.isConnected)
          .thenAnswer((_) async => true);
      when(() => fixture.mockBoardRemote.deleteColumn(testColumnId1))
          .thenAnswer((_) async {});
      await fixture.boardRepository.deleteColumn(testColumnId1);
      expect(
        (await fixture.mutationQueue.getPendingMutations()).map(
          (m) => m.mutationType,
        ),
        containsAll(['moveCard', 'deleteColumn']),
      );
      expect(
        (await fixture.cardLocalDataSource.getCardById('escaped-card'))!
            .columnId,
        testColumnId2,
      );
    });

    test(
      'Rà soát 5: Đổi tên và di chuyển cột đồng thời không ghi đè nhau',
      () async {
        when(() => fixture.mockNetworkInfo.isConnected)
            .thenAnswer((_) async => false);
        await Future.wait([
          fixture.boardRepository.updateColumnTitle(testColumnId1, 'Tên mới'),
          fixture.boardRepository.updateColumnPosition(
            columnId: testColumnId1,
            newPosition: 9000,
          ),
        ]);
        final column = await fixture.cardLocalDataSource.getColumnById(
          testColumnId1,
        );
        expect(column.title, 'Tên mới');
        expect(column.position, 9000);
        expect(await fixture.mutationQueue.getPendingMutations(), hasLength(2));
      },
    );

    test('Rà soát 6: Nạp cột còn thiếu dù cache đã có cột khác', () async {
      when(() => fixture.mockNetworkInfo.isConnected)
          .thenAnswer((_) async => true);
      await fixture.syncMetadata.setLastSyncedAt(
        'board_columns_$testBoardId',
        DateTime.utc(2026),
      );
      when(() => fixture.mockBoardRemote.getColumns(testBoardId)).thenAnswer(
        (_) async => [
          const ColumnModel(
            id: 'missing-parent',
            boardId: testBoardId,
            title: 'Cột mới',
            position: 3000,
          ),
        ],
      );
      final repository = CardRepositoryImpl(
        parentRepository: fixture.boardRepository,
        remoteDataSource: DeltaCardRemote([
          const CardModel(
            id: 'new-child',
            boardId: testBoardId,
            columnId: 'missing-parent',
            title: 'Thẻ mới',
            position: 1,
          ),
        ]),
        localDataSource: fixture.cardLocalDataSource,
        syncMetadata: fixture.syncMetadata,
        mutationQueue: fixture.mutationQueue,
        networkInfo: fixture.mockNetworkInfo,
      );
      expect((await repository.fetchCards(testBoardId)).single.id, 'new-child');
      expect(
        (await fixture.cardLocalDataSource.getColumnById('missing-parent'))
            .boardId,
        testBoardId,
      );
    });

    test(
      'Rà soát 7: Bộ đếm giữ ảnh chụp máy chủ và thay đổi ngoại tuyến',
      () async {
        when(() => fixture.mockNetworkInfo.isConnected)
            .thenAnswer((_) async => false);
        await fixture.cardLocalDataSource.saveCard(
          const CardModel(
            id: 'counter-card',
            boardId: testBoardId,
            columnId: testColumnId1,
            title: 'Có dữ liệu con',
            position: 1,
            commentsCount: 4,
            attachmentsCount: 2,
          ),
        );
        var card = (await fixture.cardLocalDataSource.getCardById(
          'counter-card',
        ))!;
        expect(card.commentsCount, 4);
        expect(card.attachmentsCount, 2);
        final comment = await fixture.commentRepository.addComment(
          card.id,
          'Chưa gửi',
        );
        expect(
          (await fixture.cardLocalDataSource.getCardById(card.id))!
              .commentsCount,
          5,
        );
        await fixture.commentRepository.deleteComment(comment.id);
        card = (await fixture.cardLocalDataSource.getCardById(card.id))!;
        expect(card.commentsCount, 4);
        expect(card.attachmentsCount, 2);
      },
    );
  });
}

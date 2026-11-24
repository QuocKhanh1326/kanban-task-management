part of '../offline_first_repository_test.dart';

void _registerMutationIdentityCases(_OfflineRepositoryFixture fixture) {
  group('OFF-03: Tính toàn vẹn dữ liệu ngoại tuyến', () {
    test(
      'OFF-03-F: Phản hồi cũ không xóa mutation mới cùng thực thể',
      () async {
        when(() => fixture.mockNetworkInfo.isConnected)
            .thenAnswer((_) async => true);
        await fixture.cardLocalDataSource.saveCard(
          const CardModel(
            id: 'race-card',
            boardId: testBoardId,
            columnId: testColumnId1,
            title: 'Thẻ đang sửa',
            position: 1000,
          ),
        );
        when(
          () => fixture.mockCardRemote.updateCardPosition(
            cardId: 'race-card',
            targetColumnId: testColumnId2,
            newPosition: 2000,
          ),
        ).thenAnswer((_) async {
          await fixture.cardLocalDataSource.updateCardPosition(
            'race-card',
            testColumnId1,
            3000,
          );
          await fixture.mutationQueue.enqueueMutation(
            entityId: 'race-card',
            type: MutationType.moveCard,
            payload: {'column_id': testColumnId1, 'position': 3000},
          );
        });
        await fixture.cardRepository.updateCardPosition(
          cardId: 'race-card',
          targetColumnId: testColumnId2,
          newPosition: 2000,
        );
        await fixture.dispatchPending(
          'race-card',
          MutationType.moveCard,
          () => fixture.mockCardRemote.updateCardPosition(
            cardId: 'race-card',
            targetColumnId: testColumnId2,
            newPosition: 2000,
          ),
        );
        final pending = await fixture.mutationQueue.getPendingMutations();
        expect(pending.single.payloadMap['position'], 3000);
      },
    );

    test('OFF-03-C: Tạo cột trực tuyến dùng cùng UUID ở hai phía', () async {
      when(() => fixture.mockNetworkInfo.isConnected)
          .thenAnswer((_) async => true);
      final repository = BoardRepositoryImpl(
        remoteDataSource: CapturingBoardRemote(),
        localDataSource: fixture.boardLocalDataSource,
        cardLocalDataSource: fixture.cardLocalDataSource,
        syncMetadata: fixture.syncMetadata,
        mutationQueue: fixture.mutationQueue,
        networkInfo: fixture.mockNetworkInfo,
      );
      final column = await repository.createColumn(
        boardId: testBoardId,
        title: 'Cột mới',
        position: 3000,
      );
      await fixture.dispatchPending(
        column.id,
        MutationType.createColumn,
        () => repository.remoteDataSource.createColumn(
          id: column.id,
          boardId: testBoardId,
          title: column.title,
          position: column.position,
        ),
        save: fixture.cardLocalDataSource.saveColumn,
      );
      final columns = await fixture.cardLocalDataSource.getColumns(testBoardId);
      expect(columns.where((item) => item.title == 'Cột mới').length, 1);
      expect(columns.last.id, column.id);
      expect(column.id, isNot('server-column'));
    });

    test(
      'OFF-03-C: Tạo bình luận trực tuyến không giữ hai bản khác UUID',
      () async {
        when(() => fixture.mockNetworkInfo.isConnected)
            .thenAnswer((_) async => true);
        await fixture.cardLocalDataSource.saveCard(
          const CardModel(
            id: 'comment-parent',
            boardId: testBoardId,
            columnId: testColumnId1,
            title: 'Thẻ cha',
            position: 1000,
          ),
        );
        final repository = CommentRepositoryImpl(
          remoteDataSource: CapturingCommentRemote(),
          localDataSource: fixture.commentLocalDataSource,
          syncMetadata: fixture.syncMetadata,
          mutationQueue: fixture.mutationQueue,
          networkInfo: fixture.mockNetworkInfo,
        );
        final comment = await repository.addComment(
          'comment-parent',
          'Bình luận',
        );
        await fixture.dispatchPending(
          comment.id,
          MutationType.createComment,
          () => repository.remoteDataSource.addComment(
            id: comment.id,
            cardId: 'comment-parent',
            content: 'Bình luận',
          ),
          save: fixture.commentLocalDataSource.saveComment,
        );
        final comments = await fixture.commentLocalDataSource.getComments(
          'comment-parent',
        );
        expect(comments.length, 1);
        expect(comments.single.id, comment.id);
        expect(comment.id, isNot('server-comment'));
      },
    );
    test('OFF-03-A: Mức ưu tiên được giữ nguyên sau khi lưu SQLite', () async {
      const card = CardModel(
        id: 'priority-card',
        boardId: testBoardId,
        columnId: testColumnId1,
        title: 'Công việc khẩn cấp',
        position: 1000,
        priority: 'URGENT',
      );
      await fixture.cardLocalDataSource.saveCard(card);
      expect(
        (await fixture.cardLocalDataSource.getCardById(card.id))!.priority,
        'URGENT',
      );
    });

    test(
      'OFF-03-E: Đổi tên và vị trí cột ngoại tuyến được lưu cục bộ',
      () async {
        when(() => fixture.mockNetworkInfo.isConnected)
            .thenAnswer((_) async => false);
        await fixture.boardRepository.updateColumnTitle(
          testColumnId1,
          'Đang kiểm tra',
        );
        await fixture.boardRepository.updateColumnPosition(
          columnId: testColumnId1,
          newPosition: 9000,
        );
        final column = (await fixture.cardLocalDataSource.getColumns(
          testBoardId,
        )).firstWhere((column) => column.id == testColumnId1);
        expect(column.title, 'Đang kiểm tra');
        expect(column.position, 9000);
      },
    );

    test(
      'OFF-03-D: Enqueue thất bại không để lại thẻ thiếu mutation',
      () async {
        when(() => fixture.mockNetworkInfo.isConnected)
            .thenAnswer((_) async => false);
        await fixture.db.execute('''
        CREATE TRIGGER reject_mutation BEFORE INSERT ON local_pending_mutations
        BEGIN SELECT RAISE(ABORT, 'Từ chối ghi hàng đợi'); END;
      ''');
        await expectLater(
          fixture.cardRepository.createCard(
            id: 'atomic-card',
            boardId: testBoardId,
            columnId: testColumnId1,
            title: 'Không được lưu riêng lẻ',
            position: 1000,
          ),
          throwsA(isA<DatabaseException>()),
        );
        expect(
          await fixture.cardLocalDataSource.getCardById('atomic-card'),
          isNull,
        );
      },
    );

    test(
      'OFF-03-F: Hoàn tất mutation ngoài 50 dòng đầu khi đã gửi thành công',
      () async {
        when(() => fixture.mockNetworkInfo.isConnected)
            .thenAnswer((_) async => true);
        for (var index = 0; index < 55; index++) {
          await fixture.mutationQueue.enqueueMutation(
            entityId: 'waiting-$index',
            type: MutationType.moveCard,
            payload: {'position': index},
            createdAt: DateTime.utc(2020).add(Duration(seconds: index)),
          );
        }
        when(
          () => fixture.mockCardRemote.createCard(
            boardId: any(named: 'boardId'),
            columnId: any(named: 'columnId'),
            title: any(named: 'title'),
            position: any(named: 'position'),
            description: any(named: 'description'),
            id: any(named: 'id'),
          ),
        ).thenAnswer(
          (invocation) async => CardModel(
            id: invocation.namedArguments[#id] as String,
            boardId: testBoardId,
            columnId: testColumnId1,
            title: 'Đã gửi',
            position: 1000,
          ),
        );
        final card = await fixture.cardRepository.createCard(
          boardId: testBoardId,
          columnId: testColumnId1,
          title: 'Đã gửi',
          position: 1000,
        );
        await fixture.dispatchPending(
          card.id,
          MutationType.createCard,
          () => fixture.mockCardRemote.createCard(
            id: card.id,
            boardId: testBoardId,
            columnId: testColumnId1,
            title: 'Đã gửi',
            position: 1000,
          ),
          save: fixture.cardLocalDataSource.saveCard,
        );
        final remaining = await fixture.mutationQueue.getPendingMutations(
          limit: 100,
        );
        expect(
          remaining.where((mutation) => mutation.entityId == card.id),
          isEmpty,
        );
        expect(remaining.length, 55);
      },
    );
  });
}

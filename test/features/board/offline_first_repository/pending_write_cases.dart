part of '../offline_first_repository_test.dart';

void _registerPendingWriteCases(_OfflineRepositoryFixture fixture) {
  group('OFF-03: Tính toàn vẹn dữ liệu ngoại tuyến', () {
    test(
      'Xác nhận ghi: HTTP không tác động dòng nào phải giữ mutation',
      () async {
        when(() => fixture.mockNetworkInfo.isConnected)
            .thenAnswer((_) async => true);
        await fixture.cardLocalDataSource.saveCard(
          const CardModel(
            id: 'denied-delete',
            boardId: testBoardId,
            columnId: testColumnId1,
            title: 'Không được xóa',
            position: 1,
          ),
        );
        final client = sb.SupabaseClient(
          'https://example.supabase.co',
          'public-key',
          httpClient: MockClient((request) async {
            if (request.headers.entries.any(
              (entry) =>
                  entry.key.toLowerCase() == 'accept' &&
                  entry.value.contains('vnd.pgrst.object'),
            )) {
              return http.Response(
                '{"code":"PGRST116","message":"Không có dòng xác nhận."}',
                406,
                request: request,
                headers: {'content-type': 'application/json'},
              );
            }
            return http.Response('', 204, request: request);
          }),
        );
        addTearDown(client.dispose);
        final repository = CardRepositoryImpl(
          remoteDataSource: CardRemoteDataSourceImpl(client: client),
          localDataSource: fixture.cardLocalDataSource,
          syncMetadata: fixture.syncMetadata,
          mutationQueue: fixture.mutationQueue,
          networkInfo: fixture.mockNetworkInfo,
        );
        await expectLater(
          repository
              .deleteCard('denied-delete')
              .then(
                (_) => fixture.dispatchPending(
                  'denied-delete',
                  MutationType.deleteCard,
                  () => repository.remoteDataSource.deleteCard('denied-delete'),
                ),
              ),
          throwsA(
            isA<sb.PostgrestException>().having(
              (e) => e.code,
              'mã lỗi',
              'PGRST116',
            ),
          ),
        );
        final pending =
            (await fixture.mutationQueue.getPendingMutations()).single;
        expect(pending.entityId, 'denied-delete');
        expect(pending.mutationType, 'deleteCard');
        expect(pending.status, 'pending');
      },
    );

    test('Sửa lỗi 5: Ảnh chụp không xóa việc phụ đang chờ gửi', () async {
      when(() => fixture.mockNetworkInfo.isConnected)
          .thenAnswer((_) async => true);
      const card = CardModel(
        id: 'pending-child-card',
        boardId: testBoardId,
        columnId: testColumnId1,
        title: 'Thẻ có việc phụ ngoại tuyến',
        position: 1000,
      );
      await fixture.cardLocalDataSource.saveCard(
        card.copyWith(
          subtasks: [
            const SubtaskModel(
              id: 'pending-child',
              cardId: 'pending-child-card',
              title: 'Nội dung chưa gửi',
              position: 1,
            ),
          ],
        ),
      );
      await fixture.mutationQueue.enqueueMutation(
        entityId: 'pending-child',
        type: MutationType.updateSubtask,
        payload: {
          'card_id': 'pending-child-card',
          'title': 'Nội dung chưa gửi',
        },
      );
      await fixture.syncMetadata.setLastSyncedAt(
        'board_cards_$testBoardId',
        DateTime.utc(2026),
      );
      final repository = CardRepositoryImpl(
        remoteDataSource: RelationCardRemote([card]),
        localDataSource: fixture.cardLocalDataSource,
        syncMetadata: fixture.syncMetadata,
        mutationQueue: fixture.mutationQueue,
        networkInfo: fixture.mockNetworkInfo,
      );
      expect(
        (await repository.fetchCards(testBoardId)).single.subtasks.single.title,
        'Nội dung chưa gửi',
      );
    });

    test('Sửa lỗi 1: Mất phản hồi tạo không làm xóa mất yêu cầu bù', () async {
      when(() => fixture.mockNetworkInfo.isConnected)
          .thenAnswer((_) async => true);
      when(
        () => fixture.mockCardRemote.createCard(
          id: 'uncertain-create',
          boardId: testBoardId,
          columnId: testColumnId1,
          title: 'Chưa rõ kết quả',
          position: 1000,
          description: null,
        ),
      ).thenThrow(Exception('Máy chủ có thể đã nhận nhưng phản hồi bị mất'));
      await fixture.cardRepository.createCard(
        id: 'uncertain-create',
        boardId: testBoardId,
        columnId: testColumnId1,
        title: 'Chưa rõ kết quả',
        position: 1000,
      );
      when(() => fixture.mockNetworkInfo.isConnected)
          .thenAnswer((_) async => false);
      await expectLater(
        fixture.dispatchPending(
          'uncertain-create',
          MutationType.createCard,
          () => fixture.mockCardRemote.createCard(
            id: 'uncertain-create',
            boardId: testBoardId,
            columnId: testColumnId1,
            title: 'Chưa rõ kết quả',
            position: 1000,
          ),
        ),
        throwsException,
      );
      await fixture.cardRepository.deleteCard('uncertain-create');
      expect(
        (await fixture.mutationQueue.getPendingMutations()).map(
          (m) => m.mutationType,
        ),
        containsAll(['createCard', 'deleteCard']),
      );
    });

    test(
      'Sửa lỗi 3: Làm mới Remote không ghi đè ưu tiên chỉ lưu cục bộ',
      () async {
        when(() => fixture.mockNetworkInfo.isConnected)
            .thenAnswer((_) async => true);
        const local = CardModel(
          id: 'local-priority',
          boardId: testBoardId,
          columnId: testColumnId1,
          title: 'Tiêu đề cũ',
          position: 1000,
          priority: 'HIGH',
        );
        await fixture.cardLocalDataSource.saveCard(local);
        when(() => fixture.mockCardRemote.getCards(testBoardId)).thenAnswer(
          (_) async => [
            local.copyWith(title: 'Tiêu đề máy chủ', priority: 'MEDIUM'),
          ],
        );
        final result = (await fixture.cardRepository.fetchCards(testBoardId))
            .single;
        expect(result.title, 'Tiêu đề máy chủ');
        expect(result.priority, 'HIGH');
      },
    );

    test('Sửa lỗi 5: Quan hệ con đổi dù thẻ không đổi thời gian', () async {
      when(() => fixture.mockNetworkInfo.isConnected)
          .thenAnswer((_) async => true);
      const card = CardModel(
        id: 'relation-card',
        boardId: testBoardId,
        columnId: testColumnId1,
        title: 'Giữ nguyên tiêu đề',
        position: 1000,
        priority: 'HIGH',
      );
      await fixture.cardLocalDataSource.saveCard(card);
      await fixture.syncMetadata.setLastSyncedAt(
        'board_cards_$testBoardId',
        DateTime.utc(2026, 10, 25),
      );
      final repository = CardRepositoryImpl(
        remoteDataSource: RelationCardRemote([
          card.copyWith(
            subtasks: [
              const SubtaskModel(
                id: 'child-change',
                cardId: 'relation-card',
                title: 'Việc phụ mới',
                position: 1000,
              ),
            ],
          ),
        ]),
        localDataSource: fixture.cardLocalDataSource,
        syncMetadata: fixture.syncMetadata,
        mutationQueue: fixture.mutationQueue,
        networkInfo: fixture.mockNetworkInfo,
      );
      final result = (await repository.fetchCards(testBoardId)).single;
      expect(result.subtasks.single.title, 'Việc phụ mới');
      expect(result.title, 'Giữ nguyên tiêu đề');
      expect(result.priority, 'HIGH');
      final removal = CardRepositoryImpl(
        remoteDataSource: RelationCardRemote([card]),
        localDataSource: fixture.cardLocalDataSource,
        syncMetadata: fixture.syncMetadata,
        mutationQueue: fixture.mutationQueue,
        networkInfo: fixture.mockNetworkInfo,
      );
      expect((await removal.fetchCards(testBoardId)).single.subtasks, isEmpty);
    });

    test('Sửa lỗi 1: Xóa trong lúc tạo đang gửi vẫn giữ lệnh xóa', () async {
      when(() => fixture.mockNetworkInfo.isConnected)
          .thenAnswer((_) async => true);
      final started = Completer<void>();
      final response = Completer<CardModel>();
      when(
        () => fixture.mockCardRemote.createCard(
          id: 'in-flight',
          boardId: testBoardId,
          columnId: testColumnId1,
          title: 'Đang tạo',
          position: 1000,
          description: null,
        ),
      ).thenAnswer((_) {
        started.complete();
        return response.future;
      });
      when(() => fixture.mockCardRemote.deleteCard('in-flight'))
          .thenAnswer((_) async {});
      await fixture.cardRepository.createCard(
        id: 'in-flight',
        boardId: testBoardId,
        columnId: testColumnId1,
        title: 'Đang tạo',
        position: 1000,
      );
      final creating = fixture.dispatchPending(
        'in-flight',
        MutationType.createCard,
        () => fixture.mockCardRemote.createCard(
          id: 'in-flight',
          boardId: testBoardId,
          columnId: testColumnId1,
          title: 'Đang tạo',
          position: 1000,
        ),
        save: fixture.cardLocalDataSource.saveCard,
      );
      await started.future;
      expect(
        (await fixture.db.query('local_pending_mutations'))
            .single['retry_count'],
        greaterThan(0),
        reason: 'Dấu đã thử gửi phải tồn tại trước khi chờ mạng',
      );
      await fixture.cardRepository.deleteCard('in-flight');
      response.complete(
        const CardModel(
          id: 'in-flight',
          boardId: testBoardId,
          columnId: testColumnId1,
          title: 'Đang tạo',
          position: 1000,
        ),
      );
      await creating;
      final pending = await fixture.mutationQueue.getPendingMutations();
      expect(pending.map((m) => m.mutationType), contains('deleteCard'));
      expect(
        await fixture.cardLocalDataSource.getCardById('in-flight'),
        isNull,
      );
    });

    test('Sửa lỗi 4: Bảng cũ vừa được cấp quyền vẫn xuất hiện', () async {
      when(() => fixture.mockNetworkInfo.isConnected)
          .thenAnswer((_) async => true);
      final stamp = DateTime.utc(2026, 10, 25);
      await fixture.syncMetadata.setLastSyncedAt('boards', stamp);
      when(() => fixture.mockBoardRemote.getBoards()).thenAnswer(
        (_) async => [
          BoardModel(
            id: 'new-access',
            title: 'Bảng vừa được mời',
            ownerId: 'owner',
            updatedAt: DateTime.utc(2025),
          ),
        ],
      );
      expect(
        (await fixture.boardRepository.fetchBoards()).map((b) => b.id),
        contains('new-access'),
      );
    });

    test(
      'Sửa lỗi 4: Thu hồi quyền ẩn cache nhưng giữ thay đổi chưa gửi',
      () async {
        when(() => fixture.mockNetworkInfo.isConnected)
            .thenAnswer((_) async => true);
        await fixture.cardLocalDataSource.saveCard(
          const CardModel(
            id: 'revoked-card',
            boardId: testBoardId,
            columnId: testColumnId1,
            title: 'Dữ liệu bị thu hồi',
            position: 1,
          ),
        );
        await fixture.mutationQueue.enqueueMutation(
          entityId: 'retained-change',
          type: MutationType.updateCard,
          payload: {'board_id': testBoardId},
        );
        when(() => fixture.mockBoardRemote.getBoards())
            .thenAnswer((_) async => []);
        expect(await fixture.boardRepository.fetchBoards(), isEmpty);
        expect(
          await fixture.boardLocalDataSource.getBoardById(testBoardId),
          isNull,
        );
        expect(
          await fixture.cardLocalDataSource.getCards(testBoardId),
          isEmpty,
        );
        expect(
          await fixture.cardLocalDataSource.getCardById('revoked-card'),
          isNull,
        );
        expect(
          await fixture.cardLocalDataSource.getColumns(testBoardId),
          isEmpty,
        );
        expect(
          (await fixture.mutationQueue.getPendingMutations()).single.entityId,
          'retained-change',
        );
        expect(await fixture.db.query('local_boards'), isNotEmpty);
        when(() => fixture.mockBoardRemote.getBoards()).thenAnswer(
          (_) async => [
            const BoardModel(
              id: testBoardId,
              title: 'Được cấp lại quyền',
              ownerId: 'owner',
            ),
          ],
        );
        expect(
          (await fixture.boardRepository.fetchBoards()).single.id,
          testBoardId,
        );
        expect(
          (await fixture.cardLocalDataSource.getCards(testBoardId)).single.id,
          'revoked-card',
        );
      },
    );
  });
}

part of '../offline_first_repository_test.dart';

void _registerRepositoryFlowCases(_OfflineRepositoryFixture fixture) {
  test('Đổi nhóm mặc định thành danh sách có tên giữ việc cũ và chờ tạo nhóm trước khi chuyển mục', () async {
    const seed = KanbanCard(
      id: 'legacy-card',
      boardId: testBoardId,
      columnId: testColumnId1,
      title: 'Thẻ',
      position: 1,
      subtasks: [
        CardSubtask(
          id: 'legacy-item',
          cardId: 'legacy-card',
          title: 'Việc cũ',
          position: 1,
          isCompleted: true,
        ),
      ],
    );
    await fixture.cardLocalDataSource.saveCard(CardModel.fromEntity(seed));
    final edited = seed.copyWith(
      checklists: [(id: 'new-list', title: 'Danh sách đã đổi')],
      subtasks: [seed.subtasks.single.copyWith(checklistId: 'new-list')],
    );
    await fixture.cardRepository.updateCard(edited, base: seed);
    final saved = (await fixture.cardLocalDataSource.getCardById(seed.id))!;
    expect(saved.checklists.single.id, 'new-list');
    expect(saved.subtasks.single.checklistId, 'new-list');
    expect(saved.subtasks.single.id, 'legacy-item');
    expect(saved.subtasks.single.isCompleted, isTrue);
    final pending = await fixture.mutationQueue.getPendingMutations();
    final move = pending.singleWhere((row) => row.entityId == 'legacy-item');
    final create = pending.singleWhere((row) => row.entityId == 'new-list');
    expect(move.mutationType, 'updateSubtask');
    expect(move.payloadMap['checklist_id'], 'new-list');
    expect(
      await fixture.mutationQueue.dispatch(move, () async => true),
      isNull,
    );
    expect(
      await fixture.mutationQueue.dispatch(create, () async => true),
      isTrue,
    );
    expect(
      await fixture.mutationQueue.dispatch(move, () async => true),
      isTrue,
    );
  });
  test('Đổi tên danh sách đã lưu và gửi đúng lệnh cập nhật', () async {
    const old = CardModel(
      id: 'list-card',
      boardId: testBoardId,
      columnId: testColumnId1,
      title: 'Thẻ',
      position: 1000,
      checklists: [(id: 'list', title: 'Tên cũ')],
    );
    await fixture.cardLocalDataSource.saveCard(old);
    await fixture.cardRepository.updateCard(
      old.toEntity().copyWith(checklists: [(id: 'list', title: 'Tên mới')]),
      base: old.toEntity(),
    );
    expect(
      (await fixture.cardLocalDataSource.getCardById(old.id))!
          .checklists
          .single
          .title,
      'Tên mới',
    );
    final pending = await fixture.mutationQueue.getPendingMutations();
    final rename = pending.singleWhere((row) => row.entityId == 'list');
    expect(rename.mutationType, 'updateChecklist');
    expect(rename.payloadMap, {'card_id': old.id, 'title': 'Tên mới'});
  });

  for (final unsent in [false, true]) {
    test(
      'Xóa danh sách ${unsent ? 'chưa gửi' : 'đã đồng bộ'} dọn cả mục và lệnh con',
      () async {
        const old = CardModel(
          id: 'list-card',
          boardId: testBoardId,
          columnId: testColumnId1,
          title: 'Thẻ',
          position: 1000,
        );
        await fixture.cardLocalDataSource.saveCard(old);
        final grouped = old.toEntity().copyWith(
          checklists: [(id: 'list', title: 'Nhóm')],
        );
        if (unsent) {
          await fixture.cardRepository.updateCard(
            grouped,
            base: old.toEntity(),
          );
          final renamed = grouped.copyWith(
            checklists: [(id: 'list', title: 'Đã đổi')],
          );
          await fixture.cardRepository.updateCard(renamed, base: grouped);
          final queue = await fixture.mutationQueue.getPendingMutations();
          final create = queue.singleWhere((row) => row.entityId == 'list');
          expect(create.mutationType, 'createChecklist');
          expect(create.payloadMap['title'], 'Đã đổi');
        } else {
          await fixture.cardLocalDataSource.saveCard(
            CardModel.fromEntity(grouped),
          );
        }
        final withItem = grouped.appendSubtask(
          const CardSubtask(
            id: 'item',
            cardId: 'list-card',
            title: 'Mục',
            position: 1,
            checklistId: 'list',
          ),
        );
        await fixture.cardRepository.updateCard(withItem, base: grouped);
        await fixture.cardRepository.updateCard(
          withItem.copyWith(
            checklists: [],
            subtasks: [],
            subtasksCount: 0,
            completedSubtasksCount: 0,
          ),
          base: withItem,
        );
        final saved = (await fixture.cardLocalDataSource.getCardById(old.id))!;
        expect(saved.checklists, isEmpty);
        expect(saved.subtasks, isEmpty);
        expect(saved.subtasksCount, 0);
        final pending = await fixture.mutationQueue.getPendingMutations();
        expect(pending.where((row) => row.entityId == 'item'), isEmpty);
        final lists = pending.where((row) => row.entityId == 'list');
        expect(
          lists.map((row) => row.mutationType),
          unsent ? isEmpty : ['deleteChecklist'],
        );
      },
    );
  }

  test(
    'FR-09.3: Lưu danh sách rỗng và chờ danh sách đồng bộ trước mục con',
    () async {
      const checklist = (id: 'test-checklist', title: 'Kiểm thử');
      const old = CardModel(
        id: 'checklist-card',
        boardId: testBoardId,
        columnId: testColumnId1,
        title: 'Thẻ thử',
        position: 1000,
      );
      await fixture.cardLocalDataSource.saveCard(old);
      final card = old.toEntity();
      final grouped = card.copyWith(checklists: [checklist]);
      await fixture.cardRepository.updateCard(grouped, base: card);
      final saved = (await fixture.cardLocalDataSource.getCardById(old.id))!;
      expect(saved.checklists, [checklist]);
      expect(saved.subtasks, isEmpty);
      final withItem = grouped.appendSubtask(
        const CardSubtask(
          id: 'test-checklist-item',
          cardId: 'checklist-card',
          title: 'Mục thử',
          checklistId: 'test-checklist',
          position: 0,
        ),
      );
      await fixture.cardRepository.updateCard(withItem, base: grouped);
      final pending = await fixture.mutationQueue.getPendingMutations();
      final item = pending.singleWhere(
        (row) => row.type == MutationType.createSubtask,
      );
      final list = pending.singleWhere(
        (row) => row.type == MutationType.createChecklist,
      );
      expect(item.payloadMap['checklist_id'], checklist.id);
      expect(
        (await fixture.cardLocalDataSource.getCardById(old.id))!
            .subtasks
            .single
            .checklistId,
        checklist.id,
      );
      expect(
        await fixture.mutationQueue.dispatch(item, () async => 'gửi mục'),
        isNull,
      );
      expect(
        await fixture.mutationQueue.dispatch(list, () async => 'gửi nhóm'),
        'gửi nhóm',
      );
      expect(
        await fixture.mutationQueue.dispatch(item, () async => 'gửi mục'),
        'gửi mục',
      );
    },
  );

  group('Kiểm thử Luồng Đọc Offline-First (Offline-First Read Flow)', () {
    test('TC_OFFLINE_REPO_001: Khi mất mạng (isConnected = false), đọc ngay từ SQLite cục bộ trả về 0ms, không gọi Remote', () async {
      // 1. Chuẩn bị: Giả lập ngoại tuyến
      when(() => fixture.mockNetworkInfo.isConnected)
          .thenAnswer((_) async => false);

      // Lưu sẵn 2 thẻ vào SQLite cục bộ
      final localCard1 = CardModel(
        id: 'card-local-1',
        boardId: testBoardId,
        columnId: testColumnId1,
        title: 'Thẻ Lưu Cục Bộ 1',
        position: 1000.0,
        createdAt: DateTime.now().toUtc(),
      );
      final localCard2 = CardModel(
        id: 'card-local-2',
        boardId: testBoardId,
        columnId: testColumnId1,
        title: 'Thẻ Lưu Cục Bộ 2',
        position: 2000.0,
        createdAt: DateTime.now().toUtc(),
      );
      await fixture.cardLocalDataSource.saveCards(testBoardId, [
        localCard1,
        localCard2,
      ]);

      // 2. Thực thi: Gọi phương thức fetchCards và fetchBoards
      final boards = await fixture.boardRepository.fetchBoards();
      final cards = await fixture.cardRepository.fetchCards(testBoardId);

      // 3. Xác nhận: Trả về dữ liệu từ SQLite cục bộ, không hề gọi remote
      expect(boards.length, equals(1));
      expect(boards.first.id, equals(testBoardId));

      expect(cards.length, equals(2));
      expect(cards[0].id, equals('card-local-1'));
      expect(cards[1].id, equals('card-local-2'));

      verifyNever(() => fixture.mockBoardRemote.getBoards());
      verifyNever(() => fixture.mockCardRemote.getCards(any()));
    });

    test('TC_OFFLINE_REPO_002: Khi trực tuyến (isConnected = true), kéo dữ liệu từ Remote, lưu SQLite và cập nhật last_synced_at', () async {
      // 1. Chuẩn bị: Giả lập trực tuyến
      when(() => fixture.mockNetworkInfo.isConnected)
          .thenAnswer((_) async => true);

      final remoteCard = CardModel(
        id: 'card-remote-99',
        boardId: testBoardId,
        columnId: testColumnId1,
        title: 'Thẻ Kéo Từ Supabase',
        position: 1500.0,
        createdAt: DateTime.now().toUtc(),
      );
      when(() => fixture.mockCardRemote.getCards(testBoardId))
          .thenAnswer((_) async => [remoteCard]);

      // 2. Thực thi: Gọi phương thức fetchCards
      final cards = await fixture.cardRepository.fetchCards(testBoardId);

      // 3. Xác nhận:
      // a. Dữ liệu trả về chính xác từ remote
      expect(cards.length, equals(1));
      expect(cards.first.id, equals('card-remote-99'));
      expect(cards.first.title, equals('Thẻ Kéo Từ Supabase'));

      // b. Dữ liệu đã được lưu đè vào SQLite cục bộ
      final localCards = await fixture.cardLocalDataSource.getCards(
        testBoardId,
      );
      expect(localCards.length, equals(1));
      expect(localCards.first.id, equals('card-remote-99'));

      // c. Mốc thời gian last_synced_at đã được ghi nhận
      final lastSync = await fixture.syncMetadata.getLastSyncedAt(
        'board_cards_$testBoardId',
      );
      expect(lastSync, isNotNull);
      expect(
        lastSync!.difference(DateTime.now().toUtc()).inSeconds.abs(),
        lessThan(5),
      );

      verify(() => fixture.mockCardRemote.getCards(testBoardId)).called(1);
    });

    test('TC_OFFLINE_REPO_002_FALLBACK: Khi trực tuyến gặp lỗi mạng Supabase nhưng SQLite đã có dữ liệu, trả về local (Graceful Degradation)', () async {
      // 1. Chuẩn bị: Giả lập trực tuyến nhưng remote gặp ngoại lệ
      when(() => fixture.mockNetworkInfo.isConnected)
          .thenAnswer((_) async => true);

      final localCard = CardModel(
        id: 'card-fallback-1',
        boardId: testBoardId,
        columnId: testColumnId1,
        title: 'Thẻ Cứu Hộ Ngoại Tuyến',
        position: 1000.0,
        createdAt: DateTime.now().toUtc(),
      );
      await fixture.cardLocalDataSource.saveCard(localCard);

      when(() => fixture.mockCardRemote.getCards(testBoardId))
          .thenThrow(Exception('Supabase PostgREST Connection Timeout'));

      // 2. Thực thi: Gọi fetchCards
      final cards = await fixture.cardRepository.fetchCards(testBoardId);

      // 3. Xác nhận: Không crash, trả về local fallback
      expect(cards.length, equals(1));
      expect(cards.first.id, equals('card-fallback-1'));
    });
  });

  group('Kiểm thử Luồng Ghi Optimistic Write & Mutation Queue', () {
    test('TC_OFFLINE_REPO_003: Khi ngoại tuyến, createCard cấp UUID client, ghi vào SQLite và enqueue vào local_pending_mutations', () async {
      // 1. Chuẩn bị: Giả lập ngoại tuyến
      when(() => fixture.mockNetworkInfo.isConnected)
          .thenAnswer((_) async => false);

      // 2. Thực thi: Tạo thẻ mới
      final createdCard = await fixture.cardRepository.createCard(
        boardId: testBoardId,
        columnId: testColumnId1,
        title: 'Thẻ Khởi Tạo Offline',
        position: 1000.0,
        description: 'Mô tả chi tiết thẻ tạo ngoại tuyến',
      );

      // 3. Xác nhận:
      // a. Trả về ngay CardModel với id UUID client hợp lệ
      expect(createdCard.id, isNotEmpty);
      expect(createdCard.title, equals('Thẻ Khởi Tạo Offline'));

      // b. Thẻ đã được lưu tức thì trong SQLite cục bộ (0ms)
      final localCard = await fixture.cardLocalDataSource.getCardById(
        createdCard.id,
      );
      expect(localCard, isNotNull);
      expect(localCard!.title, equals('Thẻ Khởi Tạo Offline'));
      expect(
        localCard.description,
        equals('Mô tả chi tiết thẻ tạo ngoại tuyến'),
      );

      // c. Đột biến được enqueue vào hàng đợi ngoại tuyến với status = pending
      final pendingMutations = await fixture.mutationQueue
          .getPendingMutations();
      expect(pendingMutations.length, equals(1));
      expect(pendingMutations.first.entityId, equals(createdCard.id));
      expect(pendingMutations.first.mutationType, equals('createCard'));

      final payload = pendingMutations.first.payloadMap;
      expect(payload['title'], equals('Thẻ Khởi Tạo Offline'));
      expect(payload['board_id'], equals(testBoardId));

      // d. Không gọi lên mạng
      verifyNever(
        () => fixture.mockCardRemote.createCard(
          boardId: any(named: 'boardId'),
          columnId: any(named: 'columnId'),
          title: any(named: 'title'),
          position: any(named: 'position'),
          description: any(named: 'description'),
          id: any(named: 'id'),
        ),
      );
    });

    test('TC_OFFLINE_REPO_004: Ghi local trước, nhận lệnh riêng và chỉ dọn queue sau ACK', () async {
      // 1. Chuẩn bị: Giả lập trực tuyến
      when(() => fixture.mockNetworkInfo.isConnected)
          .thenAnswer((_) async => true);

      when(
        () => fixture.mockCardRemote.createCard(
          boardId: any(named: 'boardId'),
          columnId: any(named: 'columnId'),
          title: any(named: 'title'),
          position: any(named: 'position'),
          description: any(named: 'description'),
          id: any(named: 'id'),
        ),
      ).thenAnswer((invocation) async {
        final id = invocation.namedArguments[const Symbol('id')] as String;
        final title =
            invocation.namedArguments[const Symbol('title')] as String;
        final pos =
            invocation.namedArguments[const Symbol('position')] as double;
        return CardModel(
          id: id,
          boardId: testBoardId,
          columnId: testColumnId1,
          title: title,
          position: pos,
          createdAt: DateTime.now().toUtc(),
        );
      });

      // 2. Thực thi: Tạo thẻ khi online
      final createdCard = await fixture.cardRepository.createCard(
        boardId: testBoardId,
        columnId: testColumnId1,
        title: 'Thẻ Tạo Online Thành Công',
        position: 1500.0,
      );

      expect(await fixture.mutationQueue.getPendingCount(), 1);
      await fixture.dispatchPending(
        createdCard.id,
        MutationType.createCard,
        () => fixture.mockCardRemote.createCard(
          id: createdCard.id,
          boardId: testBoardId,
          columnId: testColumnId1,
          title: createdCard.title,
          position: createdCard.position,
        ),
        save: fixture.cardLocalDataSource.saveCard,
      );
      // 3. Xác nhận:
      // a. Remote được gọi với đúng UUID client
      verify(
        () => fixture.mockCardRemote.createCard(
          boardId: testBoardId,
          columnId: testColumnId1,
          title: 'Thẻ Tạo Online Thành Công',
          position: 1500.0,
          description: any(named: 'description'),
          id: createdCard.id,
        ),
      ).called(1);

      // b. Thẻ được lưu trong SQLite cục bộ
      final localCard = await fixture.cardLocalDataSource.getCardById(
        createdCard.id,
      );
      expect(localCard, isNotNull);

      // c. Hàng đợi được dọn sạch (markAsCompleted đã thực thi)
      final pendingMutations = await fixture.mutationQueue
          .getPendingMutations();
      expect(pendingMutations, isEmpty);
      expect(await fixture.mutationQueue.getPendingCount(), equals(0));
    });

    test('TC_OFFLINE_REPO_005: Khi trực tuyến nhưng remote gặp lỗi kết nối, thẻ vẫn an toàn trong SQLite và mutation được giữ trong queue', () async {
      // 1. Chuẩn bị: Giả lập trực tuyến nhưng remote ném lỗi kết nối
      when(() => fixture.mockNetworkInfo.isConnected)
          .thenAnswer((_) async => true);

      when(
        () => fixture.mockCardRemote.createCard(
          boardId: any(named: 'boardId'),
          columnId: any(named: 'columnId'),
          title: any(named: 'title'),
          position: any(named: 'position'),
          description: any(named: 'description'),
          id: any(named: 'id'),
        ),
      ).thenThrow(Exception('Network Error: Socket Closed'));

      // 2. Thực thi: Tạo thẻ
      final createdCard = await fixture.cardRepository.createCard(
        boardId: testBoardId,
        columnId: testColumnId1,
        title: 'Thẻ Tạo Bị Lỗi Mạng Đột Ngột',
        position: 1200.0,
      );

      await expectLater(
        fixture.dispatchPending(
          createdCard.id,
          MutationType.createCard,
          () => fixture.mockCardRemote.createCard(
            id: createdCard.id,
            boardId: testBoardId,
            columnId: testColumnId1,
            title: createdCard.title,
            position: createdCard.position,
          ),
        ),
        throwsException,
      );
      // 3. Xác nhận:
      // a. Trả về thẻ tạo optimistic
      expect(createdCard.title, equals('Thẻ Tạo Bị Lỗi Mạng Đột Ngột'));

      // b. Thẻ vẫn lưu tốt trong SQLite
      final localCard = await fixture.cardLocalDataSource.getCardById(
        createdCard.id,
      );
      expect(localCard, isNotNull);

      // c. Mutation vẫn nằm an toàn trong queue cho tiến trình đồng bộ bù
      final pendingMutations = await fixture.mutationQueue
          .getPendingMutations();
      expect(pendingMutations.length, equals(1));
      expect(pendingMutations.first.entityId, equals(createdCard.id));
    });

    test('TC_OFFLINE_REPO_006: Khi ngoại tuyến, updateCardPosition cập nhật vị trí ngay trong SQLite và enqueue mutation moveCard', () async {
      // 1. Chuẩn bị: Tạo sẵn 1 thẻ trong SQLite tại cột 1, vị trí 1000
      const cardId = 'card-move-offline-test';
      final initialCard = CardModel(
        id: cardId,
        boardId: testBoardId,
        columnId: testColumnId1,
        title: 'Thẻ Di Chuyển',
        position: 1000.0,
        createdAt: DateTime.now().toUtc(),
      );
      await fixture.cardLocalDataSource.saveCard(initialCard);

      when(() => fixture.mockNetworkInfo.isConnected)
          .thenAnswer((_) async => false);

      // 2. Thực thi: Kéo thẻ sang cột 2 với vị trí mới 3500.0 khi mất mạng
      await fixture.cardRepository.updateCardPosition(
        cardId: cardId,
        targetColumnId: testColumnId2,
        newPosition: 3500.0,
      );

      // 3. Xác nhận:
      // a. SQLite cục bộ được cập nhật ngay lập tức 0ms
      final updatedLocalCard = await fixture.cardLocalDataSource.getCardById(
        cardId,
      );
      expect(updatedLocalCard, isNotNull);
      expect(updatedLocalCard!.columnId, equals(testColumnId2));
      expect(updatedLocalCard.position, equals(3500.0));

      // b. Hàng đợi đã enqueue một mutation moveCard
      final pending = await fixture.mutationQueue.getPendingMutations();
      expect(pending.length, equals(1));
      expect(pending.first.entityId, equals(cardId));
      expect(pending.first.mutationType, equals('moveCard'));

      final payload = pending.first.payloadMap;
      expect(payload['column_id'], equals(testColumnId2));
      expect(payload['position'], equals(3500.0));

      verifyNever(
        () => fixture.mockCardRemote.updateCardPosition(
          cardId: any(named: 'cardId'),
          targetColumnId: any(named: 'targetColumnId'),
          newPosition: any(named: 'newPosition'),
        ),
      );
    });

    test('TC_OFFLINE_REPO_007: Xóa local trước và dọn queue sau khi giao thức gửi xác nhận', () async {
      // 1. Chuẩn bị: Tạo thẻ sẵn trong SQLite
      const cardId = 'card-delete-online-test';
      final initialCard = CardModel(
        id: cardId,
        boardId: testBoardId,
        columnId: testColumnId1,
        title: 'Thẻ Sắp Bị Xóa',
        position: 1000.0,
        createdAt: DateTime.now().toUtc(),
      );
      await fixture.cardLocalDataSource.saveCard(initialCard);

      when(() => fixture.mockNetworkInfo.isConnected)
          .thenAnswer((_) async => true);
      when(() => fixture.mockCardRemote.deleteCard(cardId))
          .thenAnswer((_) async {});

      // 2. Thực thi: Xóa thẻ khi online
      await fixture.cardRepository.deleteCard(cardId);

      // 3. Xác nhận:
      // a. Thẻ bị xóa khỏi SQLite cục bộ
      final localCard = await fixture.cardLocalDataSource.getCardById(cardId);
      expect(localCard, isNull);

      await fixture.dispatchPending(
        cardId,
        MutationType.deleteCard,
        () => fixture.mockCardRemote.deleteCard(cardId),
      );
      // b. Remote đã nhận lệnh xóa
      verify(() => fixture.mockCardRemote.deleteCard(cardId)).called(1);

      // c. Hàng đợi không tồn đọng mutation
      final pending = await fixture.mutationQueue.getPendingMutations();
      expect(pending, isEmpty);
    });
  });

  group('Kiểm thử Luồng Quản Lý Cột & Bình Luận Offline-First', () {
    test('TC_OFFLINE_REPO_008: fetchColumns đọc local khi offline, kéo delta sync và cập nhật board_columns timestamp khi online', () async {
      // a. Kiểm thử khi offline: đọc cột sẵn có trong SQLite
      when(() => fixture.mockNetworkInfo.isConnected)
          .thenAnswer((_) async => false);
      final offlineCols = await fixture.boardRepository.fetchColumns(
        testBoardId,
      );
      expect(offlineCols.length, equals(2));
      expect(offlineCols[0].id, equals(testColumnId1));
      expect(offlineCols[1].id, equals(testColumnId2));
      verifyNever(() => fixture.mockBoardRemote.getColumns(any()));

      // b. Kiểm thử khi online: kéo remote, cập nhật SQLite và ghi timestamp
      when(() => fixture.mockNetworkInfo.isConnected)
          .thenAnswer((_) async => true);
      final remoteCols = [
        ColumnModel(
          id: 'col-new-from-server',
          boardId: testBoardId,
          title: 'Cột Mới Từ Máy Chủ',
          position: 500.0,
          updatedAt: DateTime.utc(2026, 10, 25),
        ),
      ];
      when(() => fixture.mockBoardRemote.getColumns(testBoardId))
          .thenAnswer((_) async => remoteCols);

      final onlineCols = await fixture.boardRepository.fetchColumns(
        testBoardId,
      );
      expect(onlineCols.length, equals(3));
      expect(onlineCols.any((c) => c.id == 'col-new-from-server'), isTrue);

      final lastSync = await fixture.syncMetadata.getLastSyncedAt(
        'board_columns_$testBoardId',
      );
      expect(lastSync, isNotNull);
    });

    test('TC_OFFLINE_REPO_009: createColumn khi offline lưu SQLite, cấp UUID client và enqueue mutation createColumn', () async {
      when(() => fixture.mockNetworkInfo.isConnected)
          .thenAnswer((_) async => false);

      final newCol = await fixture.boardRepository.createColumn(
        boardId: testBoardId,
        title: 'Cột Kiểm Thử Ngoại Tuyến',
        position: 3000.0,
      );

      expect(newCol.id, isNotEmpty);
      expect(newCol.title, equals('Cột Kiểm Thử Ngoại Tuyến'));

      // Kiểm tra SQLite
      final cols = await fixture.cardLocalDataSource.getColumns(testBoardId);
      expect(cols.any((c) => c.id == newCol.id), isTrue);

      // Kiểm tra mutation
      final pending = await fixture.mutationQueue.getPendingMutations();
      expect(
        pending.any(
          (m) => m.entityId == newCol.id && m.mutationType == 'createColumn',
        ),
        isTrue,
      );
    });

    test('TC_OFFLINE_REPO_010: addComment khi offline lưu SQLite, enqueue mutation và getComments đọc ra 0ms', () async {
      // 1. Chuẩn bị: Tạo sẵn thẻ cho bình luận
      const cardId = 'card-comment-offline-test';
      await fixture.cardLocalDataSource.saveCard(
        CardModel(
          id: cardId,
          boardId: testBoardId,
          columnId: testColumnId1,
          title: 'Thẻ Thảo Luận',
          position: 1000.0,
          createdAt: DateTime.now().toUtc(),
        ),
      );

      when(() => fixture.mockNetworkInfo.isConnected)
          .thenAnswer((_) async => false);

      // 2. Thực thi: Gửi bình luận khi offline
      final comment = await fixture.commentRepository.addComment(
        cardId,
        'Bình luận được viết khi đang ở trên máy bay mất mạng',
      );

      // 3. Xác nhận:
      expect(comment.id, isNotEmpty);
      expect(
        comment.content,
        equals('Bình luận được viết khi đang ở trên máy bay mất mạng'),
      );

      // Đọc lại danh sách bình luận khi offline
      final comments = await fixture.commentRepository.getComments(cardId);
      expect(comments.length, equals(1));
      expect(comments.first.id, equals(comment.id));

      // Kiểm tra hàng đợi mutation
      final pending = await fixture.mutationQueue.getPendingMutations();
      expect(
        pending.any(
          (m) => m.entityId == comment.id && m.mutationType == 'createComment',
        ),
        isTrue,
      );
    });
  });
}

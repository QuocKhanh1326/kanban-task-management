part of '../offline_first_repository_test.dart';

void _registerReconciliationCases(_OfflineRepositoryFixture fixture) {
  test(
    'U13: Đọc máy chủ thành công sau cấp lại quyền bỏ dấu thu hồi cũ',
    () async {
      final original = (await fixture.boardLocalDataSource.getBoardById(
        testBoardId,
      ))!;
      await fixture.boardLocalDataSource.reconcileBoards([]);
      when(() => fixture.mockNetworkInfo.isConnected)
          .thenAnswer((_) async => true);
      when(() => fixture.mockBoardRemote.getBoardById(testBoardId))
          .thenAnswer((_) async => original);
      expect(
        (await fixture.boardRepository.getBoardById(testBoardId)).id,
        testBoardId,
      );
      expect(
        await fixture.syncMetadata.getLastSyncedAt(
          'revoked_board:$testBoardId',
        ),
        isNull,
      );
    },
  );
  for (final code in ['PGRST116', '42501']) {
    test(
      'U13: Mở bảng bị từ chối $code không trả cache hoặc lỗi kỹ thuật',
      () async {
        when(() => fixture.mockNetworkInfo.isConnected)
            .thenAnswer((_) async => true);
        when(() => fixture.mockBoardRemote.getBoardById(testBoardId)).thenThrow(
          sb.PostgrestException(
            message: 'Cannot coerce the result to a single JSON object',
            code: code,
          ),
        );
        await expectLater(
          fixture.boardRepository.getBoardById(testBoardId),
          throwsA(
            isA<PermissionFailure>().having(
              (failure) => failure.message,
              'lý do',
              'Bạn không còn quyền truy cập bảng hoặc bảng đã được xóa.',
            ),
          ),
        );
        expect(
          await fixture.boardLocalDataSource.getBoardById(testBoardId),
          isNull,
        );
      },
    );
  }
  test('U13: Lỗi mạng tạm thời vẫn đọc bảng đã cache', () async {
    when(() => fixture.mockNetworkInfo.isConnected)
        .thenAnswer((_) async => true);
    when(() => fixture.mockBoardRemote.getBoardById(testBoardId)).thenThrow(
      const sb.PostgrestException(
        message: 'Mạng tạm thời không khả dụng',
        code: '503',
      ),
    );
    expect(
      (await fixture.boardRepository.getBoardById(testBoardId)).id,
      testBoardId,
    );
  });

  test('U12: Luồng cột báo mất quyền thay vì danh sách rỗng', () async {
    await fixture.boardLocalDataSource.reconcileBoards([]);
    await expectLater(
      fixture.boardRepository.watchColumns(testBoardId),
      emitsError(isA<PermissionFailure>()),
    );
  });

  test(
    'U12: Hộp tạo cột cũ không ghi local hoặc queue sau mất quyền',
    () async {
      await fixture.boardLocalDataSource.reconcileBoards([]);
      final before = await fixture.mutationQueue.getPendingMutations();
      await expectLater(
        fixture.boardRepository.createColumn(
          boardId: testBoardId,
          title: 'Không được tạo',
        ),
        throwsA(isA<PermissionFailure>()),
      );
      expect(
        await fixture.mutationQueue.getPendingMutations(),
        hasLength(before.length),
      );
      expect(
        await fixture.cardLocalDataSource.getColumns(testBoardId),
        isEmpty,
      );
    },
  );

  test(
    'OFF-04: Gán và gỡ nhãn ngoại tuyến cập nhật cache và giữ ý định cuối',
    () async {
      const card = CardModel(
        id: 'label-card',
        boardId: testBoardId,
        columnId: testColumnId1,
        title: 'Thẻ',
        position: 1,
      );
      await fixture.cardLocalDataSource.saveCard(card);
      await fixture.boardLocalDataSource.saveLabels(testBoardId, [
        const LabelModel(
          id: 'label-1',
          boardId: testBoardId,
          name: 'Ưu tiên',
          colorHex: '#6366F1',
        ),
      ]);
      MutationQueueLocalDataSource.registerWorker('test', () => 'active');
      addTearDown(() {
        MutationQueueLocalDataSource.unregisterWorker('test');
      });
      final labels = LabelRepositoryImpl(
        remoteDataSource: MockLabelRemote(),
        localDataSource: fixture.boardLocalDataSource,
        cardLocalDataSource: fixture.cardLocalDataSource,
        mutationQueue: fixture.mutationQueue,
        networkInfo: fixture.mockNetworkInfo,
      );
      await labels.assignLabelToCard(cardId: card.id, labelId: 'label-1');
      expect(
        (await fixture.cardLocalDataSource.getCardById(card.id))!
            .labels
            .single
            .id,
        'label-1',
      );
      await labels.removeLabelFromCard(cardId: card.id, labelId: 'label-1');
      expect(
        (await fixture.cardLocalDataSource.getCardById(card.id))!.labels,
        isEmpty,
      );
      expect(
        (await fixture.mutationQueue.getPendingMutations()).single.type,
        MutationType.removeLabel,
      );
    },
  );

  test(
    'OFF-04: Xóa bình luận Realtime được lưu vào SQLite trước khi phát UI',
    () async {
      const card = CardModel(
        id: 'rt-parent',
        boardId: testBoardId,
        columnId: testColumnId1,
        title: 'Thẻ',
        position: 1,
      );
      await fixture.cardLocalDataSource.saveCard(card);
      await fixture.commentLocalDataSource.saveComment(
        CommentModel(
          id: 'rt-comment',
          cardId: card.id,
          userId: 'user',
          content: 'Bình luận',
          createdAt: DateTime.utc(2026),
        ),
      );
      void Function(String)? receiveDelete;
      final client = sb.SupabaseClient('https://example.supabase.co', 'anon');
      when(
        () => fixture.mockCommentRemote.subscribeCardRealtime(
          cardId: card.id,
          onCommentInserted: any(named: 'onCommentInserted'),
          onCommentDeleted: any(named: 'onCommentDeleted'),
          onActivityLogInserted: any(named: 'onActivityLogInserted'),
        ),
      ).thenAnswer((invocation) {
        receiveDelete =
            invocation.namedArguments[#onCommentDeleted]
                as void Function(String);
        return client.channel('test');
      });
      final delivered = Completer<void>();
      fixture.commentRepository.subscribeCardRealtime(
        cardId: card.id,
        onCommentInserted: (_) {},
        onCommentDeleted: (_) {
          delivered.complete();
        },
        onActivityLogInserted: (_) {},
      );
      receiveDelete!('rt-comment');
      await delivered.future.timeout(const Duration(seconds: 2));
      expect(
        await fixture.commentLocalDataSource.getComments(card.id),
        isEmpty,
      );
      await client.dispose();
    },
  );

  test(
    'OFF-04: Bảng mất quyền không trả nhãn hoặc thành viên từ cache',
    () async {
      await fixture.boardLocalDataSource.saveLabels(testBoardId, [
        const LabelModel(
          id: 'revoked-label',
          boardId: testBoardId,
          name: 'Nhãn riêng',
          colorHex: '#6366F1',
        ),
      ]);
      await fixture.db.insert(AppDatabase.tableProfiles, {
        'id': 'member-private',
        'email': 'member@example.com',
      });
      await fixture.db.insert(AppDatabase.tableBoardMembers, {
        'id': 'member-row',
        'board_id': testBoardId,
        'user_id': 'member-private',
        'role': 'MEMBER',
      });
      await fixture.boardLocalDataSource.reconcileBoards([]);
      expect(
        await fixture.boardLocalDataSource.getLabels(testBoardId),
        isEmpty,
      );
      expect(
        await fixture.boardLocalDataSource.getMembers(testBoardId),
        isEmpty,
      );
    },
  );

  test(
    'OFF-04: Lệnh xóa thẻ giữ bảng cha để đối soát khi mất phản hồi',
    () async {
      when(() => fixture.mockNetworkInfo.isConnected)
          .thenAnswer((_) async => false);
      await fixture.cardLocalDataSource.saveCard(
        const CardModel(
          id: 'delete-proof',
          boardId: testBoardId,
          columnId: testColumnId1,
          title: 'Thẻ',
          position: 1,
        ),
      );
      await fixture.cardRepository.deleteCard('delete-proof');
      expect(
        (await fixture.mutationQueue.getPendingMutations())
            .single
            .payloadMap['board_id'],
        testBoardId,
      );
    },
  );

  test('OFF-04: Vị trí trùng có thứ tự ổn định theo định danh', () async {
    for (final id in ['z-card', 'a-card']) {
      await fixture.cardLocalDataSource.saveCard(
        CardModel(
          id: id,
          boardId: testBoardId,
          columnId: testColumnId1,
          title: id,
          position: 1,
        ),
      );
    }
    expect(
      (await fixture.cardLocalDataSource.getCards(testBoardId))
          .map((c) => c.id),
      ['a-card', 'z-card'],
    );
  });

  test('OFF-04: Đối soát xóa cache vắng mặt nhưng giữ thẻ còn queue', () async {
    await fixture.boardLocalDataSource.saveLabels(testBoardId, [
      const LabelModel(
        id: 'deleted-label',
        boardId: testBoardId,
        name: 'Đã xóa trên máy chủ',
        colorHex: '#EF4444',
      ),
    ]);
    for (final id in ['gone', 'protected', 'updated']) {
      await fixture.cardLocalDataSource.saveCard(
        CardModel(
          id: id,
          boardId: testBoardId,
          columnId: testColumnId1,
          title: 'Cũ',
          position: 1,
        ),
      );
    }
    await fixture.mutationQueue.enqueueMutation(
      entityId: 'protected',
      type: MutationType.updateCard,
      payload: {'title': 'Chờ gửi', 'column_id': testColumnId1},
    );
    final client = sb.SupabaseClient(
      'https://example.supabase.co',
      'anon',
      httpClient: MockClient((request) async {
        final table = request.url.pathSegments.last;
        final cursor = request.url.queryParameters['id'];
        final rows = cursor == null
            ? switch (table) {
                'boards' => [
                  {'id': testBoardId, 'title': 'Bảng', 'owner_id': 'owner'},
                ],
                'columns' => [
                  {
                    'id': testColumnId1,
                    'board_id': testBoardId,
                    'title': 'Cột',
                    'position': 1,
                  },
                ],
                'cards' => [
                  {
                    'id': 'updated',
                    'board_id': testBoardId,
                    'column_id': testColumnId1,
                    'title': 'Máy chủ',
                    'position': 1,
                  },
                ],
                _ => <Map<String, dynamic>>[],
              }
            : <Map<String, dynamic>>[];
        return http.Response(
          jsonEncode(rows),
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }),
    );
    try {
      await OfflineCacheReconciler(client, database: fixture.db).reconcile();
      expect(
        await fixture.boardLocalDataSource.getLabels(testBoardId),
        isEmpty,
      );
      expect(await fixture.cardLocalDataSource.getCardById('gone'), isNull);
      expect(
        (await fixture.cardLocalDataSource.getCardById('updated'))!.title,
        'Máy chủ',
      );
      expect(
        (await fixture.cardLocalDataSource.getCardById('protected'))!.title,
        'Cũ',
      );
      expect(await fixture.mutationQueue.getPendingCount(), 1);
    } finally {
      await client.dispose();
    }
  });

  test(
    'OFF-04: Refresh khởi động trước ghi không được ghi đè sau ACK',
    () async {
      const card = CardModel(
        id: 'stale-refresh',
        boardId: testBoardId,
        columnId: testColumnId1,
        title: 'Cũ',
        position: 1,
      );
      await fixture.cardLocalDataSource.saveCard(card);
      final started = Completer<void>();
      final response = Completer<List<CardModel>>();
      when(() => fixture.mockNetworkInfo.isConnected)
          .thenAnswer((_) async => true);
      when(() => fixture.mockCardRemote.getCards(testBoardId)).thenAnswer((_) {
        started.complete();
        return response.future;
      });
      final refreshing = fixture.cardRepository.fetchCards(testBoardId);
      await started.future;
      when(() => fixture.mockNetworkInfo.isConnected)
          .thenAnswer((_) async => false);
      await fixture.cardRepository.updateCard(
        card.copyWith(title: 'Mới').toEntity(),
      );
      final mutation =
          (await fixture.mutationQueue.getPendingMutations()).single;
      await fixture.mutationQueue.dispatch(mutation, () async => true);
      response.complete([card]);
      await refreshing;
      expect(
        (await fixture.cardLocalDataSource.getCardById(card.id))!.title,
        'Mới',
      );
    },
  );

  test(
    'OFF-04: Sửa tiêu đề không đưa trường không thay đổi vào bản vá',
    () async {
      when(() => fixture.mockNetworkInfo.isConnected)
          .thenAnswer((_) async => false);
      const card = CardModel(
        id: 'patch-card',
        boardId: testBoardId,
        columnId: testColumnId1,
        title: 'Cũ',
        description: 'Giữ nguyên',
        position: 1,
      );
      await fixture.cardLocalDataSource.saveCard(card);
      await fixture.cardRepository.updateCard(
        card.copyWith(title: 'Mới').toEntity(),
      );
      final payload =
          (await fixture.mutationQueue.getPendingMutations()).single.payloadMap;
      expect(payload['title'], 'Mới');
      expect(payload.containsKey('description'), isFalse);
      expect(payload.containsKey('is_completed'), isFalse);
    },
  );

  test(
    'OFF-04: Thay đổi việc phụ qua Repository sinh lệnh con nguyên tử',
    () async {
      when(() => fixture.mockNetworkInfo.isConnected)
          .thenAnswer((_) async => false);
      const card = CardModel(
        id: 'parent-card',
        boardId: testBoardId,
        columnId: testColumnId1,
        title: 'Cha',
        position: 1,
      );
      await fixture.cardLocalDataSource.saveCard(card);
      const subtask = SubtaskModel(
        id: 'child-task',
        cardId: 'parent-card',
        title: 'Việc phụ',
        position: 1,
      );
      await fixture.cardRepository.updateCard(
        card.copyWith(subtasks: [subtask]).toEntity(),
      );
      final types = (await fixture.mutationQueue.getPendingMutations()).map(
        (m) => m.mutationType,
      );
      expect(types, contains('createSubtask'));
      await fixture.cardRepository.updateCard(card.toEntity());
      expect(
        (await fixture.mutationQueue.getPendingMutations()).any(
          (m) => m.entityId == 'child-task',
        ),
        isFalse,
      );
      expect(
        (await fixture.cardLocalDataSource.getCardById(card.id))!.subtasks,
        isEmpty,
      );
    },
  );
}

part of '../offline_first_repository_test.dart';

void _registerWorkerCases(_OfflineRepositoryFixture fixture) {
  test(
    'RA07 offline: bình luận mới lấy tác giả từ hồ sơ local ngay khi gửi',
    () async {
      AppDatabase.instance.accountIdProvider = () => 'offline-author';
      addTearDown(() => AppDatabase.instance.accountIdProvider = null);
      await fixture.db.insert('local_profiles', {
        'id': 'offline-author',
        'email': '',
      });
      await fixture.boardLocalDataSource.saveMembers(testBoardId, [
        const BoardMemberModel(
          id: 'offline-author-member',
          boardId: testBoardId,
          userId: 'offline-author',
          email: 'author@example.test',
          fullName: 'Nguyễn Văn An',
          avatarUrl: 'https://example.test/avatar.png',
        ),
      ]);
      await fixture.cardLocalDataSource.saveCard(
        const CardModel(
          id: 'author-card',
          boardId: testBoardId,
          columnId: testColumnId1,
          title: 'Thẻ',
          position: 1,
        ),
      );
      final comment = await fixture.commentRepository.addComment(
        'author-card',
        'Bình luận ngoại tuyến',
      );
      expect(comment.userId, 'offline-author');
      expect(comment.userName, 'Nguyễn Văn An');
      expect(comment.userAvatar, 'https://example.test/avatar.png');
      final restored = (await fixture.commentLocalDataSource.getComments(
        'author-card',
      )).single;
      expect(restored.userName, comment.userName);
      expect(restored.userAvatar, comment.userAvatar);
    },
  );

  test('Hai thiết bị: snapshot xóa thẻ vắng mặt dù lệnh sửa đã failed, giữ lệnh và bảo vệ pending', () async {
    for (final id in ['deleted-remote', 'pending-local']) {
      await fixture.cardLocalDataSource.saveCard(
        CardModel(
          id: id,
          boardId: testBoardId,
          columnId: testColumnId1,
          title: id,
          position: 1,
        ),
      );
      await fixture.mutationQueue.enqueueMutation(
        entityId: id,
        type: MutationType.updateCard,
        payload: {'title': 'Ý định cần giữ', 'column_id': testColumnId1},
      );
    }
    final failed = (await fixture.mutationQueue.getPendingMutations())
        .firstWhere((m) => m.entityId == 'deleted-remote');
    await fixture.mutationQueue.failIfUnchanged(failed, 'Dữ liệu đã bị xóa.');
    await fixture.cardLocalDataSource.saveCard(
      const CardModel(
        id: 'failed-create',
        boardId: testBoardId,
        columnId: testColumnId1,
        title: 'Chưa tạo được',
        position: 2,
      ),
    );
    await fixture.mutationQueue.enqueueMutation(
      entityId: 'failed-create',
      type: MutationType.createCard,
      payload: {
        'title': 'Chưa tạo được',
        'column_id': testColumnId1,
        'board_id': testBoardId,
      },
    );
    final create = await fixture.mutationQueue.findPending(
      'failed-create',
      MutationType.createCard,
    );
    await fixture.mutationQueue.failIfUnchanged(create!, 'Chờ xử lý lỗi tạo.');
    final client = sb.SupabaseClient(
      'https://example.supabase.co',
      'anon',
      httpClient: MockClient((request) async {
        final rows =
            request.url.pathSegments.last == 'boards' &&
                !request.url.queryParameters.containsKey('id')
            ? [
                {'id': testBoardId, 'title': 'Bảng', 'owner_id': 'owner'},
              ]
            : [];
        return http.Response(
          jsonEncode(rows),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(client.dispose);
    await OfflineCacheReconciler(client, database: fixture.db).reconcile();
    expect(
      await fixture.cardLocalDataSource.getCardById('deleted-remote'),
      isNull,
    );
    expect(
      await fixture.cardLocalDataSource.getCardById('pending-local'),
      isNotNull,
    );
    expect(
      await fixture.cardLocalDataSource.getCardById('failed-create'),
      isNotNull,
    );
    expect(
      (await fixture.mutationQueue.getFailures()).keys,
      contains('deleted-remote'),
    );
    expect((await fixture.db.query('local_pending_mutations')), hasLength(3));
  });

  test('RA08: Repository qua worker và bộ gửi SDK dùng cùng UUID, đúng thứ tự cha con', () async {
    AppDatabase.instance.accountIdProvider = () => 'worker-account';
    addTearDown(() => AppDatabase.instance.accountIdProvider = null);
    final sent = <(String, Map<String, dynamic>)>[];
    final client = sb.SupabaseClient(
      'https://example.supabase.co',
      'anon',
      httpClient: MockClient((request) async {
        final data = jsonDecode(request.body) as Map<String, dynamic>;
        sent.add((request.url.pathSegments.last, data));
        return http.Response(
          jsonEncode({'id': data['id']}),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    final column = await fixture.boardRepository.createColumn(
      boardId: testBoardId,
      title: 'Cột mới',
      position: 10,
    );
    final card = await fixture.cardRepository.createCard(
      boardId: testBoardId,
      columnId: column.id,
      title: 'Thẻ',
      position: 20,
    );
    await fixture.cardRepository.updateCard(
      card.copyWith(title: 'Đã gộp'),
      base: card,
    );
    final comment = await fixture.commentRepository.addComment(
      card.id,
      'Bình luận',
    );
    expect(sent, isEmpty);
    final worker = OfflineSyncWorker(
      queue: fixture.mutationQueue,
      accountId: () => AppDatabase.instance.accountId,
      isConnected: () async => true,
      send: OfflineMutationRemoteDataSource(client).send,
    );
    try {
      await worker.sync();
      expect(sent.map((e) => e.$1), ['columns', 'cards', 'comments']);
      expect(sent.map((e) => e.$2['id']), [column.id, card.id, comment.id]);
      expect(sent[1].$2['title'], 'Đã gộp');
      expect(sent[1].$2.containsKey('priority'), isFalse);
      expect(sent[1].$2['column_id'], column.id);
      expect(sent[2].$2['card_id'], card.id);
      expect(await fixture.mutationQueue.getPendingCount(), 0);
    } finally {
      await worker.dispose();
      await client.dispose();
    }
  });

  test(
    'RA08: Ghi local không kiểm tra mạng hoặc gửi riêng ngoài worker',
    () async {
      when(() => fixture.mockNetworkInfo.isConnected)
          .thenThrow(StateError('Đường ghi không được chờ mạng.'));
      final card = await fixture.cardRepository.createCard(
        boardId: testBoardId,
        columnId: testColumnId1,
        title: 'Thẻ',
        position: 42,
      );
      await fixture.cardRepository.updateCard(card.copyWith(title: 'Đã sửa'));
      await fixture.cardRepository.updateCardPosition(
        cardId: card.id,
        targetColumnId: testColumnId2,
        newPosition: 84,
      );
      final column = await fixture.boardRepository.createColumn(
        boardId: testBoardId,
        title: 'Cột',
        position: 120,
      );
      await fixture.boardRepository.updateColumnTitle(column.id, 'Cột đã sửa');
      await fixture.boardRepository.updateColumnPosition(
        columnId: column.id,
        newPosition: 140,
      );
      final comment = await fixture.commentRepository.addComment(
        card.id,
        'Bình luận',
      );
      await fixture.commentRepository.deleteComment(comment.id);
      await fixture.cardRepository.deleteCard(card.id);
      await fixture.boardRepository.deleteColumn(column.id);
      verifyNever(() => fixture.mockNetworkInfo.isConnected);
      verifyZeroInteractions(fixture.mockCardRemote);
      verifyZeroInteractions(fixture.mockBoardRemote);
      verifyZeroInteractions(fixture.mockCommentRemote);
    },
  );
}

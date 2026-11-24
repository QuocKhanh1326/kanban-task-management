part of '../offline_first_repository_test.dart';

void _registerMergeCases(_OfflineRepositoryFixture fixture) {
  test('OFF-05-R03: Bảng đã thu hồi quyền báo mất quyền dù mạng lỗi', () async {
    await fixture.boardLocalDataSource.reconcileBoards([]);
    when(() => fixture.mockNetworkInfo.isConnected)
        .thenAnswer((_) async => true);
    when(() => fixture.mockCardRemote.getCards(testBoardId)).thenThrow(
      const sb.PostgrestException(message: 'Không còn quyền', code: '42501'),
    );
    await expectLater(
      fixture.cardRepository.watchCards(testBoardId),
      emitsError(isA<PermissionFailure>()),
    );
    verifyNever(() => fixture.mockCardRemote.getCards(testBoardId));
  });

  test(
    'OFF-05-R02: Xóa mô tả giữ null trong SQLite và payload hàng đợi',
    () async {
      when(() => fixture.mockNetworkInfo.isConnected)
          .thenAnswer((_) async => false);
      const original = CardModel(
        id: 'clear-description',
        boardId: testBoardId,
        columnId: testColumnId1,
        title: 'Giữ tiêu đề',
        description: 'Nội dung cũ',
        position: 1,
      );
      await fixture.cardLocalDataSource.saveCard(original);
      await fixture.cardRepository.updateCard(
        original.copyWith(clearDescription: true).toEntity(),
        base: original.toEntity(),
      );
      final saved = (await fixture.cardLocalDataSource.getCardById(
        original.id,
      ))!;
      expect(saved.description, isNull);
      expect(saved.title, 'Giữ tiêu đề');
      final payload =
          (await fixture.mutationQueue.getPendingMutations()).single.payloadMap;
      expect(payload.containsKey('description'), isTrue);
      expect(payload['description'], isNull);
      expect(payload.containsKey('title'), isFalse);
    },
  );

  test(
    'OFF-05-R03: Mất quyền trong lúc tải không trả bản cache chụp trước đó',
    () async {
      await fixture.cardLocalDataSource.saveCard(
        const CardModel(
          id: 'revoke-in-flight',
          boardId: testBoardId,
          columnId: testColumnId1,
          title: 'Dữ liệu cũ',
          position: 1,
        ),
      );
      when(() => fixture.mockNetworkInfo.isConnected)
          .thenAnswer((_) async => true);
      final started = Completer<void>();
      final response = Completer<List<CardModel>>();
      when(() => fixture.mockCardRemote.getCards(testBoardId)).thenAnswer((_) {
        started.complete();
        return response.future;
      });
      final loading = fixture.cardRepository.fetchCards(testBoardId);
      await started.future;
      await fixture.boardLocalDataSource.reconcileBoards([]);
      response.completeError(
        const sb.PostgrestException(message: 'Không còn quyền', code: '42501'),
      );
      expect(await loading, isEmpty);
    },
  );

  test(
    'OFF-05: Sửa tiêu đề từ bản thẻ cũ giữ các trường và quan hệ mới',
    () async {
      when(() => fixture.mockNetworkInfo.isConnected)
          .thenAnswer((_) async => false);
      const opened = CardModel(
        id: 'editing',
        boardId: testBoardId,
        columnId: testColumnId1,
        title: 'Cũ',
        description: 'Mô tả cũ',
        position: 1,
      );
      await fixture.cardLocalDataSource.saveCard(opened);
      await fixture.cardLocalDataSource.saveCard(
        opened.copyWith(
          description: 'Mô tả từ thiết bị khác',
          columnId: testColumnId2,
          position: 8,
          subtasks: const [
            SubtaskModel(
              id: 'remote-task',
              cardId: 'editing',
              title: 'Việc mới',
              position: 1,
            ),
          ],
        ),
      );

      await fixture.cardRepository.updateCard(
        opened.copyWith(title: 'Tiêu đề mới').toEntity(),
        base: opened.toEntity(),
      );

      final saved = (await fixture.cardLocalDataSource.getCardById('editing'))!;
      expect(saved.title, 'Tiêu đề mới');
      expect(saved.description, 'Mô tả từ thiết bị khác');
      expect(saved.columnId, testColumnId2);
      expect(saved.position, 8);
      expect(saved.subtasks.map((t) => t.id), ['remote-task']);
      final mutations = await fixture.mutationQueue.getPendingMutations();
      expect(mutations, hasLength(1));
      final payload =
          jsonDecode(mutations.single.payload) as Map<String, dynamic>;
      expect(payload['title'], 'Tiêu đề mới');
      expect(payload.containsKey('description'), isFalse);
    },
  );

  test(
    'OFF-05: Sửa liên tiếp và việc phụ giữ các trường khác từ thiết bị khác',
    () async {
      when(() => fixture.mockNetworkInfo.isConnected)
          .thenAnswer((_) async => false);
      const task = SubtaskModel(
        id: 'shared-task',
        cardId: 'shared',
        title: 'Tên cũ',
        position: 1,
      );
      const opened = CardModel(
        id: 'shared',
        boardId: testBoardId,
        columnId: testColumnId1,
        title: 'Cũ',
        description: 'Cũ',
        position: 1,
        subtasks: [task],
      );
      await fixture.cardLocalDataSource.saveCard(
        opened.copyWith(
          title: 'Tiêu đề máy chủ',
          description: 'Mô tả máy chủ',
          subtasks: [task.copyWith(title: 'Tên máy chủ')],
          assignees: const [
            {'id': 'remote-user', 'name': 'Thành viên mới'},
          ],
        ),
      );
      final edited = opened.copyWith(
        title: 'Tiêu đề của tôi',
        subtasks: [task.copyWith(isCompleted: true)],
      );
      await fixture.cardRepository.updateCard(
        edited.toEntity(),
        base: opened.toEntity(),
      );
      await fixture.cardRepository.updateCard(
        edited.copyWith(isCompleted: true).toEntity(),
        base: edited.toEntity(),
      );
      final saved = (await fixture.cardLocalDataSource.getCardById('shared'))!;
      expect(saved.title, 'Tiêu đề của tôi');
      expect(saved.description, 'Mô tả máy chủ');
      expect(saved.isCompleted, isTrue);
      expect(saved.subtasks.single.title, 'Tên máy chủ');
      expect(saved.subtasks.single.isCompleted, isTrue);
      expect(saved.assignees.single['id'], 'remote-user');
      final pending = await fixture.mutationQueue.getPendingMutations();
      expect(
        pending.where((m) => m.type == MutationType.updateCard),
        hasLength(1),
      );
      expect(
        pending.where((m) => m.type == MutationType.updateSubtask),
        hasLength(1),
      );
      final patch = jsonDecode(
        pending.firstWhere((m) => m.type == MutationType.updateSubtask).payload,
      ) as Map<String, dynamic>;
      expect(patch['is_completed'], 1);
      expect(patch.containsKey('title'), isFalse);
    },
  );

  test('OFF-05: Giao thức nhận/ACK chỉ gửi trường người dùng sửa', () async {
    when(() => fixture.mockNetworkInfo.isConnected)
        .thenAnswer((_) async => true);
    Map<String, dynamic>? sent;
    final client = sb.SupabaseClient(
      'https://example.supabase.co',
      'anon',
      httpClient: MockClient((request) async {
        if (request.method == 'PATCH') {
          sent = jsonDecode(request.body) as Map<String, dynamic>;
        }
        return http.Response(
          jsonEncode({'id': 'direct-edit'}),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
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
    const opened = CardModel(
      id: 'direct-edit',
      boardId: testBoardId,
      columnId: testColumnId1,
      title: 'Cũ',
      description: 'Cũ',
      position: 1,
    );
    await fixture.cardLocalDataSource.saveCard(opened);
    await repository.updateCard(
      opened.copyWith(title: 'Tiêu đề mới').toEntity(),
      base: opened.toEntity(),
    );
    expect(sent, isNull);
    await fixture.dispatchPending(
      'direct-edit',
      MutationType.updateCard,
      () => repository.remoteDataSource.updateCard(
        opened.copyWith(title: 'Tiêu đề mới'),
        fields: {'title'},
      ),
    );
    expect(sent, {'title': 'Tiêu đề mới'});
    expect(await fixture.mutationQueue.getPendingCount(), 0);
  });

  test('OFF-05: Danh mục nhãn rỗng dọn liên kết nhưng giữ bảng khác', () async {
    const label = LabelModel(
      id: 'removed',
      boardId: testBoardId,
      name: 'Nhãn cũ',
      colorHex: '#EF4444',
    );
    await fixture.cardLocalDataSource.saveCard(
      const CardModel(
        id: 'label-parent',
        boardId: testBoardId,
        columnId: testColumnId1,
        title: 'Thẻ',
        position: 1,
        labels: [label],
      ),
    );
    await fixture.boardLocalDataSource.saveBoard(
      const BoardModel(id: 'other-board', title: 'Bảng khác', ownerId: 'owner'),
    );
    await fixture.boardLocalDataSource.saveLabels('other-board', [
      const LabelModel(
        id: 'kept',
        boardId: 'other-board',
        name: 'Giữ lại',
        colorHex: '#10B981',
      ),
    ]);
    await fixture.boardLocalDataSource.reconcileLabels(testBoardId, []);
    expect(
      (await fixture.cardLocalDataSource.getCardById('label-parent'))!.labels,
      isEmpty,
    );
    expect(
      (await fixture.boardLocalDataSource.getLabels('other-board')).single.id,
      'kept',
    );
  });

  test('OFF-05: Phản hồi danh mục cũ không khôi phục nhãn vừa xóa', () async {
    MutationQueueLocalDataSource.registerWorker('test', () => 'active');
    addTearDown(() => MutationQueueLocalDataSource.unregisterWorker('test'));
    when(() => fixture.mockNetworkInfo.isConnected)
        .thenAnswer((_) async => true);
    final remote = MockLabelRemote();
    final labels = LabelRepositoryImpl(
      remoteDataSource: remote,
      localDataSource: fixture.boardLocalDataSource,
      mutationQueue: fixture.mutationQueue,
      networkInfo: fixture.mockNetworkInfo,
    );
    final snapshot = [
      for (var i = 0; i < LabelRepositoryImpl.defaultBoardColors.length; i++)
        LabelModel(
          id: 'catalog-$i',
          boardId: testBoardId,
          name: 'Nhãn',
          colorHex: LabelRepositoryImpl.defaultBoardColors[i],
        ),
    ];
    await fixture.boardLocalDataSource.saveLabels(testBoardId, snapshot);
    final started = Completer<void>();
    final response = Completer<List<LabelModel>>();
    when(() => remote.getBoardLabels(testBoardId)).thenAnswer((_) {
      started.complete();
      return response.future;
    });
    when(() => remote.deleteLabel('catalog-0')).thenAnswer((_) async {});
    final loading = labels.fetchBoardLabels(testBoardId);
    await started.future;
    await labels.deleteLabel('catalog-0');
    expect(
      (await fixture.boardLocalDataSource.getLabels(testBoardId))
          .any((label) => label.id == 'catalog-0'),
      isFalse,
    );
    response.complete(snapshot);
    expect((await loading).any((label) => label.id == 'catalog-0'), isFalse);
    expect(
      (await fixture.boardLocalDataSource.getLabels(testBoardId))
          .any((label) => label.id == 'catalog-0'),
      isFalse,
    );
  });
}

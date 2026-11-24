part of '../offline_first_repository_test.dart';

void _registerLabelCatalogCases(_OfflineRepositoryFixture fixture) {
  test(
    'Nhãn offline: bảng mới có sáu màu bền vững ngay trong giao dịch tạo',
    () async {
      AppDatabase.instance.accountIdProvider = () => 'offline-owner';
      addTearDown(() => AppDatabase.instance.accountIdProvider = null);
      final board = await fixture.boardRepository.createBoard(
        title: 'Bảng có màu',
      );
      final labels = await fixture.boardLocalDataSource.getLabels(board.id);
      expect(
        labels.map((l) => l.colorHex).toSet(),
        LabelRepositoryImpl.defaultBoardColors.toSet(),
      );
      expect(labels.map((l) => l.id).toSet(), hasLength(6));
      final pending = await fixture.mutationQueue.getPendingMutations();
      expect(
        pending.where((m) => m.mutationType == 'createLabel'),
        hasLength(6),
      );
      expect(pending.first.mutationType, 'createBoard');
      await fixture.boardLocalDataSource.reconcileLabels(board.id, []);
      expect(
        await fixture.boardLocalDataSource.getLabels(board.id),
        hasLength(6),
      );
    },
  );

  test('Nhãn offline: tạo nhãn không gọi mạng, snapshot không làm mất nhãn đang chờ', () async {
    final remote = MockLabelRemote();
    final repo = LabelRepositoryImpl(
      remoteDataSource: remote,
      localDataSource: fixture.boardLocalDataSource,
      mutationQueue: fixture.mutationQueue,
      networkInfo: fixture.mockNetworkInfo,
    );
    final created = await repo.createLabel(
      boardId: testBoardId,
      name: '  Nhãn ngoại tuyến  ',
      colorHex: '#10B981',
    );
    expect(created.name, 'Nhãn ngoại tuyến');
    expect(created.id, matches(RegExp(r'^[0-9a-f-]{36}$')));
    final pending = (await fixture.mutationQueue.getPendingMutations()).single;
    expect(pending.mutationType, 'createLabel');
    expect(pending.entityId, created.id);
    await fixture.boardLocalDataSource.reconcileLabels(testBoardId, []);
    expect(
      (await fixture.boardLocalDataSource.getLabels(testBoardId)).single.id,
      created.id,
    );
    expect(await repo.readCachedBoardLabels(testBoardId), [created]);
    verifyZeroInteractions(remote);
    final owner = Object();
    MutationQueueLocalDataSource.registerWorker(owner, () => 'offline-owner');
    addTearDown(() => MutationQueueLocalDataSource.unregisterWorker(owner));
    when(() => fixture.mockNetworkInfo.isConnected)
        .thenAnswer((_) async => true);
    when(() => remote.getBoardLabels(testBoardId)).thenAnswer((_) async => []);
    expect((await repo.fetchBoardLabels(testBoardId)).single.id, created.id);
  });

  test(
    'Nhãn offline: tải đồng thời không nhân đôi màu hoặc mất nhãn pending',
    () async {
      AppDatabase.instance.accountIdProvider = () => 'offline-owner';
      final owner = Object();
      MutationQueueLocalDataSource.registerWorker(owner, () => 'offline-owner');
      addTearDown(() {
        MutationQueueLocalDataSource.unregisterWorker(owner);
        AppDatabase.instance.accountIdProvider = null;
      });
      final remote = MockLabelRemote();
      when(() => fixture.mockNetworkInfo.isConnected)
          .thenAnswer((_) async => true);
      final board = await fixture.boardRepository.createBoard(
        title: 'Bảng màu',
      );
      when(() => remote.getBoardLabels(board.id)).thenAnswer((_) async => []);
      final repo = LabelRepositoryImpl(
        remoteDataSource: remote,
        localDataSource: fixture.boardLocalDataSource,
        mutationQueue: fixture.mutationQueue,
        networkInfo: fixture.mockNetworkInfo,
      );
      final custom = await repo.createLabel(
        boardId: board.id,
        name: 'Backend',
        colorHex: '#3B82F6',
      );
      final results = await Future.wait([
        for (var i = 0; i < 5; i++) repo.fetchBoardLabels(board.id),
      ]);
      for (final rows in results) {
        expect(rows, hasLength(7));
        expect(rows.any((l) => l.id == custom.id), isTrue);
      }
      expect(await fixture.mutationQueue.getPendingCount(), 8);
      await expectLater(
        repo.deleteLabel(custom.id),
        throwsA(isA<ValidationFailure>()),
      );
      await expectLater(
        repo.updateLabel(
          labelId: custom.id,
          name: 'Đổi tên',
          colorHex: '#3B82F6',
        ),
        throwsA(isA<ValidationFailure>()),
      );
      verifyNever(
        () => remote.createLabel(
          boardId: any(named: 'boardId'),
          name: any(named: 'name'),
          colorHex: any(named: 'colorHex'),
        ),
      );
    },
  );

  test(
    'Nhãn offline: giữ màu, nhãn và lệnh tạo sau đóng/mở tệp SQLite',
    () async {
      await AppDatabase.instance.close();
      final temp = await Directory.systemTemp.createTemp(
        'kanban-label-offline-',
      );
      final path = '${temp.path}/labels.db';
      final account = 'offline-file-${DateTime.now().microsecondsSinceEpoch}';
      AppDatabase.instance.accountIdProvider = () => account;
      final store = AppDatabase.instance.forAccount(account);
      addTearDown(() async {
        await AppDatabase.instance.close();
        AppDatabase.instance.accountIdProvider = null;
        await temp.delete(recursive: true);
      });
      final fileDb = await store.openAppDatabase(
        path: path,
        factory: databaseFactoryFfi,
      );
      final local = BoardLocalDataSource(database: fileDb, appDatabase: store);
      final queue = MutationQueueLocalDataSource(
        database: fileDb,
        appDatabase: store,
      );
      final boards = BoardRepositoryImpl(
        remoteDataSource: fixture.mockBoardRemote,
        localDataSource: local,
        mutationQueue: queue,
      );
      final labels = LabelRepositoryImpl(
        remoteDataSource: MockLabelRemote(),
        localDataSource: local,
        mutationQueue: queue,
      );
      final board = await boards.createBoard(title: 'Bảng lưu trên đĩa');
      final custom = await labels.createLabel(
        boardId: board.id,
        name: 'Nhãn lưu trên đĩa',
        colorHex: '#10B981',
      );
      await store.close();
      final reopened = await store.openAppDatabase(
        path: path,
        factory: databaseFactoryFfi,
      );
      final restored = await BoardLocalDataSource(
        database: reopened,
        appDatabase: store,
      ).getLabels(board.id);
      expect(restored, hasLength(7));
      expect(
        restored.any((l) => l.id == custom.id && l.name == custom.name),
        isTrue,
      );
      expect(
        (await MutationQueueLocalDataSource(
          database: reopened,
          appDatabase: store,
        ).getPendingMutations()).where((m) => m.mutationType == 'createLabel'),
        hasLength(7),
      );
    },
  );

  test('Nhãn offline: gán nhãn phải chờ lệnh tạo nhãn kể cả đã lỗi', () async {
    final label = LabelModel(
      id: 'label-parent',
      boardId: testBoardId,
      name: 'Nhãn',
      colorHex: '#10B981',
    );
    final repo = LabelRepositoryImpl(
      remoteDataSource: MockLabelRemote(),
      localDataSource: fixture.boardLocalDataSource,
      mutationQueue: fixture.mutationQueue,
    );
    final created = await repo.createLabel(
      boardId: testBoardId,
      name: label.name,
      colorHex: label.colorHex,
    );
    await fixture.mutationQueue.enqueueMutation(
      entityId: 'relation',
      type: MutationType.addLabel,
      payload: {'card_id': 'card', 'label_id': created.id},
    );
    final pending = await fixture.mutationQueue.getPendingMutations();
    final relation = pending.firstWhere((m) => m.entityId == 'relation');
    var sent = false;
    await fixture.mutationQueue.dispatch(relation, () async {
      sent = true;
    });
    expect(sent, isFalse);
    final parent = pending.firstWhere((m) => m.entityId == created.id);
    await fixture.mutationQueue.failIfUnchanged(
      parent,
      'Chưa có quyền tạo nhãn.',
    );
    await fixture.mutationQueue.dispatch(relation, () async {
      sent = true;
    });
    expect(sent, isFalse);
    await fixture.mutationQueue.markAsCompleted(parent.id);
    await fixture.mutationQueue.dispatch(relation, () async {
      sent = true;
    });
    expect(sent, isTrue);
  });
}

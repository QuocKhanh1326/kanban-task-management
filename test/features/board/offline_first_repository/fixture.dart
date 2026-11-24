part of '../offline_first_repository_test.dart';

class MockLabelRemote extends Mock implements LabelRemoteDataSource {}

class MockNetworkInfoService extends Mock implements NetworkInfoService {}

class MockBoardRemoteDataSource extends Mock implements BoardRemoteDataSource {}

class MockCardRemoteDataSource extends Mock implements CardRemoteDataSource {}

class MockCommentRemoteDataSource extends Mock
    implements CommentRemoteDataSource {}

class CapturingBoardRemote extends Fake implements BoardRemoteDataSource {
  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #createColumn) {
      return Future.value(
        ColumnModel(
          id: invocation.namedArguments[#id] as String? ?? 'server-column',
          boardId: invocation.namedArguments[#boardId] as String,
          title: invocation.namedArguments[#title] as String,
          position: invocation.namedArguments[#position] as double,
        ),
      );
    }
    return super.noSuchMethod(invocation);
  }
}

class CapturingCommentRemote extends Fake implements CommentRemoteDataSource {
  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #addComment) {
      return Future.value(
        CommentModel(
          id: invocation.namedArguments[#id] as String? ?? 'server-comment',
          cardId: invocation.namedArguments[#cardId] as String,
          userId: 'user-owner-001',
          content: invocation.namedArguments[#content] as String,
          createdAt: DateTime.utc(2026),
        ),
      );
    }
    return super.noSuchMethod(invocation);
  }
}

class DeltaCardRemote extends Fake implements CardRemoteDataSource {
  DateTime? receivedStamp;
  final List<CardModel> rows;
  DeltaCardRemote(this.rows);
  @override
  Future<List<CardModel>> getCardRelations(String boardId) async => [];
  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #getCards) {
      receivedStamp = invocation.namedArguments[#lastSyncedAt] as DateTime?;
      return Future.value(rows);
    }
    return super.noSuchMethod(invocation);
  }
}

class RelationCardRemote extends DeltaCardRemote {
  final List<CardModel> relations;
  RelationCardRemote(this.relations) : super([]);
  @override
  Future<List<CardModel>> getCardRelations(String boardId) async => relations;
}

const testBoardId = 'board-offline-101';
const testColumnId1 = 'col-offline-101';
const testColumnId2 = 'col-offline-102';

class _OfflineRepositoryFixture {
  late Database db;
  late BoardLocalDataSource boardLocalDataSource;
  late CardLocalDataSource cardLocalDataSource;
  late CommentLocalDataSource commentLocalDataSource;
  late SyncMetadataLocalDataSource syncMetadata;
  late MutationQueueLocalDataSource mutationQueue;

  late MockNetworkInfoService mockNetworkInfo;
  late MockBoardRemoteDataSource mockBoardRemote;
  late MockCardRemoteDataSource mockCardRemote;
  late MockCommentRemoteDataSource mockCommentRemote;

  late BoardRepositoryImpl boardRepository;
  late CardRepositoryImpl cardRepository;
  late CommentRepositoryImpl commentRepository;

  Future<void> setUp() async {
    // Mở cơ sở dữ liệu in-memory độc lập cho từng ca kiểm thử
    db = await AppDatabase.instance.openAppDatabase(path: inMemoryDatabasePath);

    boardLocalDataSource = BoardLocalDataSource(database: db);
    cardLocalDataSource = CardLocalDataSource(database: db);
    commentLocalDataSource = CommentLocalDataSource(database: db);
    syncMetadata = SyncMetadataLocalDataSource(database: db);
    mutationQueue = MutationQueueLocalDataSource(database: db);

    mockNetworkInfo = MockNetworkInfoService();
    mockBoardRemote = MockBoardRemoteDataSource();
    mockCardRemote = MockCardRemoteDataSource();
    mockCommentRemote = MockCommentRemoteDataSource();
    when(() => mockCardRemote.getCardRelations(any()))
        .thenAnswer((_) async => []);

    boardRepository = BoardRepositoryImpl(
      remoteDataSource: mockBoardRemote,
      localDataSource: boardLocalDataSource,
      cardLocalDataSource: cardLocalDataSource,
      syncMetadata: syncMetadata,
      mutationQueue: mutationQueue,
      networkInfo: mockNetworkInfo,
    );

    cardRepository = CardRepositoryImpl(
      remoteDataSource: mockCardRemote,
      localDataSource: cardLocalDataSource,
      syncMetadata: syncMetadata,
      mutationQueue: mutationQueue,
      networkInfo: mockNetworkInfo,
    );

    commentRepository = CommentRepositoryImpl(
      remoteDataSource: mockCommentRemote,
      localDataSource: commentLocalDataSource,
      syncMetadata: syncMetadata,
      mutationQueue: mutationQueue,
      networkInfo: mockNetworkInfo,
    );

    // Chuẩn bị sẵn Bảng cha và Cột cha trong SQLite để thỏa mãn ràng buộc khóa ngoại
    await boardLocalDataSource.saveBoard(
      const BoardModel(
        id: testBoardId,
        title: 'Bảng Thử Nghiệm Offline',
        ownerId: 'user-owner-001',
      ),
    );

    await cardLocalDataSource.saveColumns(testBoardId, [
      const ColumnModel(
        id: testColumnId1,
        boardId: testBoardId,
        title: 'Cần Làm',
        position: 1000.0,
      ),
      const ColumnModel(
        id: testColumnId2,
        boardId: testBoardId,
        title: 'Đang Làm',
        position: 2000.0,
      ),
    ]);
  }

  Future<void> tearDown() async {
    await AppDatabase.instance.close();
  }

  Future<T?> dispatchPending<T>(
    String entityId,
    MutationType type,
    Future<T> Function() send, {
    Future<void> Function(T)? save,
  }) async {
    final mutation = await mutationQueue.findPending(entityId, type);
    expect(mutation, isNotNull);
    return mutationQueue.dispatch(
      mutation!,
      send,
      save: save,
      fromWorker: true,
    );
  }
}

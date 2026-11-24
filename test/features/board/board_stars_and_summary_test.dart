import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:taks_management_kanban/core/database/app_database.dart';
import 'package:taks_management_kanban/core/services/network_info_service.dart';
import 'package:taks_management_kanban/features/board/data/datasources/board_local_data_source.dart';
import 'package:taks_management_kanban/features/board/data/datasources/board_remote_data_source.dart';
import 'package:taks_management_kanban/features/board/data/datasources/card_local_data_source.dart';
import 'package:taks_management_kanban/features/board/data/models/board_model.dart';
import 'package:taks_management_kanban/features/board/data/models/card_model.dart';
import 'package:taks_management_kanban/features/board/data/models/column_model.dart';
import 'package:taks_management_kanban/features/board/data/repositories/board_repository_impl.dart';
import 'package:taks_management_kanban/features/board/data/sync/mutation_queue_local_data_source.dart';
import 'package:taks_management_kanban/core/database/sync_metadata_local_data_source.dart';

class _MockBoardRemote extends Mock implements BoardRemoteDataSource {}

class _MockNetwork extends Mock implements NetworkInfoService {}

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Database db;
  late BoardLocalDataSourceImpl local;
  late CardLocalDataSourceImpl cardLocal;
  late SyncMetadataLocalDataSource syncMeta;
  late MutationQueueLocalDataSource queue;
  late _MockBoardRemote remote;
  late _MockNetwork network;
  late BoardRepositoryImpl repository;

  setUp(() async {
    db = await openDatabase(
      inMemoryDatabasePath,
      version: AppDatabase.databaseVersion,
      onConfigure: AppDatabase.onConfigure,
      onCreate: AppDatabase.onCreate,
      onUpgrade: AppDatabase.onUpgrade,
    );
    local = BoardLocalDataSourceImpl(database: db);
    cardLocal = CardLocalDataSourceImpl(database: db);
    syncMeta = SyncMetadataLocalDataSource(database: db);
    queue = MutationQueueLocalDataSource(database: db);
    remote = _MockBoardRemote();
    network = _MockNetwork();
    when(() => network.isConnected).thenAnswer((_) async => true);
    repository = BoardRepositoryImpl(
      remoteDataSource: remote,
      localDataSource: local,
      cardLocalDataSource: cardLocal,
      syncMetadata: syncMeta,
      mutationQueue: queue,
      networkInfo: network,
    );
  });

  tearDown(() async {
    await db.close();
  });

  test(
    'Cài lại app (SQLite trống): Dashboard hiển thị ngay 1/500 việc, 3 thành viên và dấu sao ghim từ tóm tắt máy chủ',
    () async {
      when(() => remote.getBoards()).thenAnswer(
        (_) async => [
          BoardModel(
            id: 'b-mobile',
            title: 'Mobile App',
            ownerId: 'u-1',
            totalTasks: 500,
            doneTasks: 1,
            membersCount: 3,
            memberPreviews: const [
              (name: 'Nguyễn Quốc Khanh', avatarUrl: 'avatars/u1/a.jpg'),
              (name: 'Trần Minh', avatarUrl: null),
              (name: 'Nguyễn Văn A', avatarUrl: 'https://example.com/a.png'),
            ],
            isStarred: true,
            taskCountsKnown: true,
            hasServerSummary: true,
            createdAt: DateTime.utc(2026, 11, 1),
          ),
        ],
      );

      final boards = await repository.fetchBoards();

      expect(boards, hasLength(1));
      final mobile = boards.single;
      expect(mobile.isStarred, isTrue);
      expect(mobile.totalTasks, 500);
      expect(mobile.doneTasks, 1);
      expect(mobile.taskCountsKnown, isTrue);
      expect(mobile.membersCount, 3);
      expect(mobile.memberPreviews, hasLength(3));
      expect(mobile.memberPreviews.first.name, 'Nguyễn Quốc Khanh');
      expect(mobile.memberPreviews.first.avatarUrl, 'avatars/u1/a.jpg');
      expect(mobile.memberPreviews[1].avatarUrl, isNull);
      expect(mobile.memberPreviews[2].avatarUrl, 'https://example.com/a.png');
    },
  );

  test(
    'Khi bảng đã tải snapshot thẻ local, ưu tiên đếm từ thẻ local thay vì bộ đếm server cũ',
    () async {
      when(() => remote.getBoards()).thenAnswer(
        (_) async => [
          BoardModel(
            id: 'b-1',
            title: 'Bảng cục bộ',
            ownerId: 'u-1',
            totalTasks: 500,
            doneTasks: 1,
            membersCount: 3,
            isStarred: false,
            taskCountsKnown: true,
            hasServerSummary: true,
            createdAt: DateTime.utc(2026, 11, 1),
          ),
        ],
      );
      await repository.fetchBoards();

      await cardLocal.saveColumns('b-1', [
        const ColumnModel(id: 'col-1', boardId: 'b-1', title: 'Todo', position: 1),
      ]);
      await cardLocal.saveCards('b-1', [
        const CardModel(
          id: 'c-1',
          boardId: 'b-1',
          columnId: 'col-1',
          title: 'Việc 1',
          position: 1,
          isCompleted: true,
        ),
        const CardModel(
          id: 'c-2',
          boardId: 'b-1',
          columnId: 'col-1',
          title: 'Việc 2',
          position: 2,
          isCompleted: false,
        ),
      ]);
      await syncMeta.advanceFromRemote('board_cards_b-1', [
        DateTime.utc(2026, 11, 22),
      ]);

      final cached = await repository.readCachedBoards();
      expect(cached.single.totalTasks, 2);
      expect(cached.single.doneTasks, 1);
      expect(cached.single.taskCountsKnown, isTrue);
    },
  );

  test('setStarred cập nhật cục bộ và đồng bộ lên Supabase khi có mạng', () async {
    await local.saveBoard(
      BoardModel(
        id: 'b-star',
        title: 'Bảng ghim',
        ownerId: 'u-1',
        createdAt: DateTime.utc(2026, 11, 1),
      ),
    );
    when(() => remote.setStarred('b-star', true)).thenAnswer((_) async {});
    when(() => remote.setStarred('b-star', false)).thenAnswer((_) async {});

    await repository.setStarred('b-star', true);
    expect((await local.getBoardById('b-star'))?.isStarred, isTrue);
    verify(() => remote.setStarred('b-star', true)).called(1);

    await repository.setStarred('b-star', false);
    expect((await local.getBoardById('b-star'))?.isStarred, isFalse);
    verify(() => remote.setStarred('b-star', false)).called(1);
  });
}

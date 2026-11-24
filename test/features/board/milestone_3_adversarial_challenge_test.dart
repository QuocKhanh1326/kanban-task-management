import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:taks_management_kanban/core/database/app_database.dart';
import 'package:taks_management_kanban/features/board/data/sync/mutation_queue_local_data_source.dart';
import 'package:taks_management_kanban/core/database/sync_metadata_local_data_source.dart';
import 'package:taks_management_kanban/features/board/data/sync/offline_sync_worker.dart';
import 'package:taks_management_kanban/core/services/network_info_service.dart';
import 'package:taks_management_kanban/features/board/data/datasources/board_local_data_source.dart';
import 'package:taks_management_kanban/features/board/data/datasources/board_remote_data_source.dart';
import 'package:taks_management_kanban/features/board/data/datasources/card_local_data_source.dart';
import 'package:taks_management_kanban/features/board/data/datasources/card_remote_data_source.dart';
import 'package:taks_management_kanban/features/board/data/models/board_model.dart';
import 'package:taks_management_kanban/features/board/data/models/card_model.dart';
import 'package:taks_management_kanban/features/board/data/models/column_model.dart';
import 'package:taks_management_kanban/features/board/data/repositories/board_repository_impl.dart';
import 'package:taks_management_kanban/features/board/data/repositories/card_repository_impl.dart';
import 'package:taks_management_kanban/features/comment/data/datasources/comment_local_data_source.dart';
import 'package:taks_management_kanban/features/comment/data/datasources/comment_remote_data_source.dart';
import 'package:taks_management_kanban/features/comment/data/repositories/comment_repository.dart';

class MockNetworkInfoService extends Mock implements NetworkInfoService {}

class MockBoardRemoteDataSource extends Mock implements BoardRemoteDataSource {}

class MockCardRemoteDataSource extends Mock implements CardRemoteDataSource {}

class MockCommentRemoteDataSource extends Mock
    implements CommentRemoteDataSource {}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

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

  const testBoardId = 'board-adv-101';
  const testColumnId1 = 'col-adv-101';
  const testColumnId2 = 'col-adv-102';

  setUp(() async {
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

    await boardLocalDataSource.saveBoard(
      const BoardModel(
        id: testBoardId,
        title: 'Bảng Đối Kháng M3',
        ownerId: 'user-adv-001',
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
  });

  tearDown(() async {
    await AppDatabase.instance.close();
  });

  group('Kịch Bản 1: Mạng Chập Chờn & Rớt Mạng Đột Ngột Giữa Chừng', () {
    test('TC_ADV_M3_001_A: Đang gọi remote createCard thì mạng rớt SocketException -> thẻ lưu an toàn SQLite, mutation nằm trong queue, không crash', () async {
      when(() => mockNetworkInfo.isConnected).thenAnswer((_) async => true);
      when(
        () => mockCardRemote.createCard(
          boardId: any(named: 'boardId'),
          columnId: any(named: 'columnId'),
          title: any(named: 'title'),
          position: any(named: 'position'),
          description: any(named: 'description'),
          id: any(named: 'id'),
        ),
      ).thenThrow(const SocketException('Connection reset by peer mid-flight'));

      final card = await cardRepository.createCard(
        boardId: testBoardId,
        columnId: testColumnId1,
        title: 'Thẻ Rớt Mạng Giữa Chừng',
        position: 1000.0,
      );

      expect(card.title, equals('Thẻ Rớt Mạng Giữa Chừng'));

      final localCard = await cardLocalDataSource.getCardById(card.id);
      expect(localCard, isNotNull);
      expect(localCard!.title, equals('Thẻ Rớt Mạng Giữa Chừng'));

      final pending = await mutationQueue.getPendingMutations();
      expect(pending.length, equals(1));
      expect(pending.first.entityId, equals(card.id));
      expect(pending.first.mutationType, equals('createCard'));
      expect(pending.first.status, equals('pending'));
    });

    test('TC_ADV_M3_001_B: Đang gọi remote updateCardPosition thì mạng rớt SocketException -> vị trí mới lưu SQLite, mutation moveCard nằm trong queue', () async {
      const cardId = 'card-flapping-move';
      final initialCard = CardModel(
        id: cardId,
        boardId: testBoardId,
        columnId: testColumnId1,
        title: 'Thẻ Kéo Rớt Mạng',
        position: 1000.0,
        createdAt: DateTime.now().toUtc(),
      );
      await cardLocalDataSource.saveCard(initialCard);

      when(() => mockNetworkInfo.isConnected).thenAnswer((_) async => true);
      when(
        () => mockCardRemote.updateCardPosition(
          cardId: any(named: 'cardId'),
          targetColumnId: any(named: 'targetColumnId'),
          newPosition: any(named: 'newPosition'),
        ),
      ).thenThrow(const SocketException('Broken pipe'));

      await cardRepository.updateCardPosition(
        cardId: cardId,
        targetColumnId: testColumnId2,
        newPosition: 5000.0,
      );

      final localCard = await cardLocalDataSource.getCardById(cardId);
      expect(localCard, isNotNull);
      expect(localCard!.columnId, equals(testColumnId2));
      expect(localCard.position, equals(5000.0));

      final pending = await mutationQueue.getPendingMutations();
      expect(pending.length, equals(1));
      expect(pending.first.entityId, equals(cardId));
      expect(pending.first.mutationType, equals('moveCard'));
    });

    test('TC_ADV_M3_001_C: Đang gọi remote deleteCard thì mạng rớt -> thẻ đã xóa local, mutation deleteCard nằm trong queue', () async {
      const cardId = 'card-flapping-delete';
      final initialCard = CardModel(
        id: cardId,
        boardId: testBoardId,
        columnId: testColumnId1,
        title: 'Thẻ Xóa Rớt Mạng',
        position: 1000.0,
        createdAt: DateTime.now().toUtc(),
      );
      await cardLocalDataSource.saveCard(initialCard);

      when(() => mockNetworkInfo.isConnected).thenAnswer((_) async => true);
      when(() => mockCardRemote.deleteCard(cardId))
          .thenThrow(const SocketException('Network is unreachable'));

      await cardRepository.deleteCard(cardId);

      final localCard = await cardLocalDataSource.getCardById(cardId);
      expect(localCard, isNull);

      final pending = await mutationQueue.getPendingMutations();
      expect(pending.length, equals(1));
      expect(pending.first.entityId, equals(cardId));
      expect(pending.first.mutationType, equals('deleteCard'));
    });
  });

  group('Kịch Bản 2: Ngoại Tuyến Hoàn Toàn & Liên Hoàn Tạo - Kéo - Sửa - Xóa Thẻ', () {
    test('TC_ADV_M3_002: Liên hoàn Tạo -> Kéo sang cột 2 -> Sửa tiêu đề -> Xóa thẻ khi offline 100%', () async {
      when(() => mockNetworkInfo.isConnected).thenAnswer((_) async => false);

      // 1. Tạo thẻ khi offline
      final createdCard = await cardRepository.createCard(
        boardId: testBoardId,
        columnId: testColumnId1,
        title: 'Thẻ Liên Hoàn Offline',
        position: 1000.0,
        description: 'Mô tả ban đầu',
      );

      expect(createdCard.id, isNotEmpty);
      var localCard = await cardLocalDataSource.getCardById(createdCard.id);
      expect(localCard, isNotNull);
      expect(localCard!.columnId, equals(testColumnId1));

      var pending = await mutationQueue.getPendingMutations();
      expect(pending.length, equals(1));
      expect(pending.first.mutationType, equals('createCard'));

      // 2. Kéo thẻ sang cột 2 với vị trí 2500.0
      await cardRepository.updateCardPosition(
        cardId: createdCard.id,
        targetColumnId: testColumnId2,
        newPosition: 2500.0,
      );

      localCard = await cardLocalDataSource.getCardById(createdCard.id);
      expect(localCard!.columnId, equals(testColumnId2));
      expect(localCard.position, equals(2500.0));

      // Kiểm tra Smart Compaction: gộp vị trí mới vào chính mutation createCard
      pending = await mutationQueue.getPendingMutations();
      expect(pending.length, equals(1));
      expect(pending.first.mutationType, equals('createCard'));
      var payload = pending.first.payloadMap;
      expect(payload['column_id'], equals(testColumnId2));
      expect(payload['position'], equals(2500.0));

      // 3. Sửa tiêu đề và mô tả
      final updatedCard = localCard.copyWith(
        title: 'Tiêu Đề Đã Sửa Khi Offline',
        description: 'Mô tả mới nhất',
      );
      await cardRepository.updateCard(updatedCard.toEntity());

      localCard = await cardLocalDataSource.getCardById(createdCard.id);
      expect(localCard!.title, equals('Tiêu Đề Đã Sửa Khi Offline'));

      // Kiểm tra Smart Compaction: gộp tiêu đề vào chính mutation createCard
      pending = await mutationQueue.getPendingMutations();
      expect(pending.length, equals(1));
      expect(pending.first.mutationType, equals('createCard'));
      payload = pending.first.payloadMap;
      expect(payload['title'], equals('Tiêu Đề Đã Sửa Khi Offline'));
      expect(payload['column_id'], equals(testColumnId2));

      // 4. Xóa thẻ khi vẫn offline
      await cardRepository.deleteCard(createdCard.id);

      // Thẻ biến mất hoàn toàn khỏi SQLite
      localCard = await cardLocalDataSource.getCardById(createdCard.id);
      expect(localCard, isNull);

      // Thuật toán Smart Compaction triệt tiêu 100%: 0 bản ghi rác trong hàng đợi
      pending = await mutationQueue.getPendingMutations();
      expect(
        pending,
        isEmpty,
        reason: 'Smart Compaction phải triệt tiêu cả createCard và deleteCard cho thực thể tạo offline!',
      );
    });
  });

  group('Kịch Bản 3: Thử Thách Đối Kháng Phát Hiện Lỗi Logic Trong Repository', () {
    test('TC_ADV_M3_BUG_001: LỖI BLIND WIPE TRONG _markMutationCompleted - Đổi tiêu đề offline, sau đó kéo thẻ khi online làm mất mutation updateCard!', () async {
      // 1. Giả lập thẻ đã có sẵn trên Supabase
      const existingCardId = 'card-existing-on-server';
      final existingCard = CardModel(
        id: existingCardId,
        boardId: testBoardId,
        columnId: testColumnId1,
        title: 'Tiêu Đề Cũ Trên Server',
        position: 1000.0,
        createdAt: DateTime.now().toUtc(),
      );
      await cardLocalDataSource.saveCard(existingCard);

      // 2. Thiết bị mất mạng: Người dùng sửa tiêu đề
      when(() => mockNetworkInfo.isConnected).thenAnswer((_) async => false);
      final editedCard = existingCard.copyWith(
        title: 'Tiêu Đề Mới Đã Sửa Offline',
      );
      await cardRepository.updateCard(editedCard.toEntity());

      // Xác nhận mutation updateCard đang chờ trong queue
      var pending = await mutationQueue.getPendingMutations();
      expect(pending.length, equals(1));
      expect(pending.first.mutationType, equals('updateCard'));
      expect(
        pending.first.payloadMap['title'],
        equals('Tiêu Đề Mới Đã Sửa Offline'),
      );

      // 3. Có mạng trở lại: Người dùng kéo thẻ sang cột 2
      when(() => mockNetworkInfo.isConnected).thenAnswer((_) async => true);
      when(
        () => mockCardRemote.updateCardPosition(
          cardId: existingCardId,
          targetColumnId: testColumnId2,
          newPosition: 3000.0,
        ),
      ).thenAnswer((_) async {});

      await cardRepository.updateCardPosition(
        cardId: existingCardId,
        targetColumnId: testColumnId2,
        newPosition: 3000.0,
      );

      // 4. KIỂM CHỨNG ĐỐI KHÁNG:
      // updateCardPosition chỉ gửi column_id và position lên server.
      // Nó KHÔNG gửi tiêu đề mới!
      // Do đó, mutation updateCard ('Tiêu Đề Mới Đã Sửa Offline') BẮT BUỘC PHẢI CÒN trong queue để SyncWorker đồng bộ sau!
      pending = await mutationQueue.getPendingMutations();

      // Nếu _markMutationCompleted(existingCardId) xóa sạch toàn bộ mutation của existingCardId,
      // mutation updateCard sẽ bị mất hoàn toàn -> BUG!
      final hasPendingUpdate = pending.any(
        (m) => m.entityId == existingCardId && m.mutationType == 'updateCard',
      );

      expect(
        hasPendingUpdate,
        isTrue,
        reason: 'BUG NGHIÊM TRỌNG: _markMutationCompleted đã xóa nhầm mutation updateCard khi chỉ có updateCardPosition thành công!',
      );
    });

    test('TC_ADV_M3_BUG_002: LỖI CREATE OFFLINE RỒI MOVE ONLINE LÀM MẤT HOÀN TOÀN THẺ KHỎI SUPABASE', () async {
      // 1. Offline: Tạo thẻ mới
      when(() => mockNetworkInfo.isConnected).thenAnswer((_) async => false);
      final newCard = await cardRepository.createCard(
        boardId: testBoardId,
        columnId: testColumnId1,
        title: 'Thẻ Tạo Offline Chờ Sync',
        position: 1000.0,
      );

      var pending = await mutationQueue.getPendingMutations();
      expect(pending.length, equals(1));
      expect(pending.first.mutationType, equals('createCard'));

      // 2. Vừa có mạng trở lại, người dùng kéo thẻ sang cột 2 trước khi SyncWorker chạy
      when(() => mockNetworkInfo.isConnected).thenAnswer((_) async => true);
      when(
        () => mockCardRemote.updateCardPosition(
          cardId: newCard.id,
          targetColumnId: testColumnId2,
          newPosition: 4000.0,
        ),
      ).thenAnswer((_) async {});

      await cardRepository.updateCardPosition(
        cardId: newCard.id,
        targetColumnId: testColumnId2,
        newPosition: 4000.0,
      );

      // 3. KIỂM CHỨNG ĐỐI KHÁNG:
      // Thẻ này CHƯA TỪNG được tạo trên Supabase (createCard chưa được gọi lên remote).
      // updateCardPosition trên server chỉ là update không có effect.
      // Nhưng _markMutationCompleted(newCard.id) có vô tình xóa sạch mutation createCard của thẻ không?
      pending = await mutationQueue.getPendingMutations();
      final hasPendingCreate = pending.any(
        (m) => m.entityId == newCard.id && m.mutationType == 'createCard',
      );

      expect(
        hasPendingCreate,
        isTrue,
        reason: 'BUG CỰC KỲ NGUY HIỂM: createCard mutation bị xóa sổ khỏi queue khi người dùng kéo thẻ lúc có mạng, thẻ sẽ vĩnh viễn không bao giờ được tạo trên Supabase!',
      );
    });

    test('TC_ADV_M3_BUG_003: LỖI fetchCards BỎ RƠI THẺ TẠO OFFLINE KHI MẠNG TRỰC TUYẾN TRỞ LẠI', () async {
      // 1. Offline: Người dùng tạo 1 thẻ
      when(() => mockNetworkInfo.isConnected).thenAnswer((_) async => false);
      final offlineCard = await cardRepository.createCard(
        boardId: testBoardId,
        columnId: testColumnId1,
        title: 'Thẻ Tôi Vừa Tạo Khi Không Có Mạng',
        position: 1000.0,
      );

      // Thẻ đã nằm trong SQLite
      expect(await cardLocalDataSource.getCards(testBoardId), hasLength(1));

      // 2. Có mạng trở lại, màn hình Board gọi fetchCards(testBoardId)
      when(() => mockNetworkInfo.isConnected).thenAnswer((_) async => true);
      final remoteCards = [
        CardModel(
          id: 'card-server-1',
          boardId: testBoardId,
          columnId: testColumnId1,
          title: 'Thẻ Cũ Đã Có Sẵn Trên Server',
          position: 500.0,
          createdAt: DateTime.now().toUtc(),
        ),
      ];
      when(() => mockCardRemote.getCards(testBoardId))
          .thenAnswer((_) async => remoteCards);

      final returnedCards = await cardRepository.fetchCards(testBoardId);

      // 3. KIỂM CHỨNG ĐỐI KHÁNG:
      // Người dùng vừa mở lại ứng dụng khi có mạng.
      // Danh sách thẻ trả về cho UI hiển thị BẮT BUỘC PHẢI CHỨA CẢ THẺ TẠO OFFLINE (offlineCard)!
      // Nếu chỉ trả về remoteCards (return remote;), thẻ offline của người dùng sẽ bị biến mất khỏi UI!
      final containsOfflineCard = returnedCards.any(
        (c) => c.id == offlineCard.id,
      );

      expect(
        containsOfflineCard,
        isTrue,
        reason: 'BUG HIỂN THỊ: fetchCards trả về remote thuần túy khiến thẻ tạo offline biến mất khỏi giao diện!',
      );
    });

    test('TC_ADV_M3_BUG_004: LỖI CỘT - Đổi tên cột offline rồi di chuyển cột online làm mất mutation updateColumn', () async {
      when(() => mockNetworkInfo.isConnected).thenAnswer((_) async => false);

      // Đổi tên cột khi offline
      await boardRepository.updateColumnTitle(
        testColumnId1,
        'Cần Làm Khẩn Cấp (Đổi Offline)',
      );

      var pending = await mutationQueue.getPendingMutations();
      expect(
        pending.any(
          (m) =>
              m.entityId == testColumnId1 && m.mutationType == 'updateColumn',
        ),
        isTrue,
      );

      // Có mạng trở lại: Di chuyển cột
      when(() => mockNetworkInfo.isConnected).thenAnswer((_) async => true);
      when(
        () => mockBoardRemote.updateColumnPosition(
          columnId: testColumnId1,
          newPosition: 5000.0,
        ),
      ).thenAnswer((_) async {});

      await boardRepository.updateColumnPosition(
        columnId: testColumnId1,
        newPosition: 5000.0,
      );

      // Kiểm tra mutation updateColumn còn trong queue không?
      pending = await mutationQueue.getPendingMutations();
      final hasPendingColumnUpdate = pending.any(
        (m) => m.entityId == testColumnId1 && m.mutationType == 'updateColumn',
      );

      expect(
        hasPendingColumnUpdate,
        isTrue,
        reason:
            'BUG: updateColumnPosition xóa sạch mutation updateColumn của cột!',
      );
    });

    test('TC_ADV_M3_BUG_005: LỖI fetchColumns BỎ RƠI CỘT TẠO OFFLINE KHI MẠNG TRỰC TUYẾN TRỞ LẠI', () async {
      when(() => mockNetworkInfo.isConnected).thenAnswer((_) async => false);

      final newCol = await boardRepository.createColumn(
        boardId: testBoardId,
        title: 'Cột Tạo Ngoại Tuyến Mới',
        position: 3000.0,
      );

      // Có mạng trở lại, gọi fetchColumns
      when(() => mockNetworkInfo.isConnected).thenAnswer((_) async => true);
      final remoteCols = [
        const ColumnModel(
          id: testColumnId1,
          boardId: testBoardId,
          title: 'Cần Làm (Remote)',
          position: 1000.0,
        ),
      ];
      when(() => mockBoardRemote.getColumns(testBoardId))
          .thenAnswer((_) async => remoteCols);

      final returnedCols = await boardRepository.fetchColumns(testBoardId);
      final containsOfflineCol = returnedCols.any((c) => c.id == newCol.id);

      expect(
        containsOfflineCol,
        isTrue,
        reason: 'BUG: fetchColumns trả về remote thuần túy khiến cột tạo offline biến mất!',
      );
    });

    test('TC_ADV_M3_BUG_006: LỖI getComments BỎ RƠI BÌNH LUẬN TẠO OFFLINE KHI MẠNG TRỰC TUYẾN TRỞ LẠI', () async {
      const cardId = 'card-comments-test';
      await cardLocalDataSource.saveCard(
        CardModel(
          id: cardId,
          boardId: testBoardId,
          columnId: testColumnId1,
          title: 'Thẻ Bác Ái',
          position: 1000.0,
          createdAt: DateTime.now().toUtc(),
        ),
      );

      when(() => mockNetworkInfo.isConnected).thenAnswer((_) async => false);
      final newComment = await commentRepository.addComment(
        cardId,
        'Bình luận tạo offline',
      );

      // Có mạng trở lại, gọi getComments
      when(() => mockNetworkInfo.isConnected).thenAnswer((_) async => true);
      when(() => mockCommentRemote.getComments(cardId))
          .thenAnswer((_) async => []);

      final returnedComments = await commentRepository.getComments(cardId);
      final containsOfflineComment = returnedComments.any(
        (c) => c.id == newComment.id,
      );

      expect(
        containsOfflineComment,
        isTrue,
        reason: 'BUG: getComments trả về remote thuần túy khiến bình luận tạo offline biến mất!',
      );
    });
  });

  group(
    'Kịch Bản 4: Lỗi Phân Quyền PostgrestException 403 (Permission Denied)',
    () {
      test('TC_ADV_M3_004_AUTH: Worker giữ lệnh xóa bị từ chối quyền và phát lỗi, không ACK giả', () async {
        const cardId = 'card-forbidden-delete';
        final initialCard = CardModel(
          id: cardId,
          boardId: testBoardId,
          columnId: testColumnId1,
          title: 'Thẻ Không Thể Xóa',
          position: 1000.0,
          createdAt: DateTime.now().toUtc(),
        );
        await cardLocalDataSource.saveCard(initialCard);

        when(() => mockNetworkInfo.isConnected).thenAnswer((_) async => true);
        when(() => mockCardRemote.deleteCard(cardId)).thenThrow(
          const PostgrestException(
            message:
                'new row violates row-level security policy for table cards',
            code: '42501',
          ),
        );

        await cardRepository.deleteCard(cardId);
        verifyNever(() => mockCardRemote.deleteCard(cardId));
        final errors = <String>[];
        final worker = OfflineSyncWorker(
          queue: mutationQueue,
          accountId: () => 'A',
          isConnected: () async => true,
          send: (_) => mockCardRemote.deleteCard(cardId),
        );
        final subscription = worker.errors.listen(errors.add);
        try {
          await worker.sync();
          expect((await mutationQueue.getFailures()).keys, contains(cardId));
          final row = (await db.query('local_pending_mutations')).single;
          expect(row['status'], 'failed');
          expect(row['retry_count'], 1);
          expect(errors, hasLength(1));
          expect(await cardLocalDataSource.getCardById(cardId), isNull);
          verify(() => mockCardRemote.deleteCard(cardId)).called(1);
        } finally {
          await subscription.cancel();
          await worker.dispose();
        }
      });
    },
  );
}

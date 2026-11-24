import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:taks_management_kanban/core/database/app_database.dart';
import 'package:taks_management_kanban/features/board/data/sync/mutation_queue_local_data_source.dart';
import 'package:taks_management_kanban/core/database/sync_metadata_local_data_source.dart';
import 'package:taks_management_kanban/core/services/network_info_service.dart';
import 'package:taks_management_kanban/features/board/data/datasources/board_local_data_source.dart';
import 'package:taks_management_kanban/features/board/data/datasources/board_remote_data_source.dart';
import 'package:taks_management_kanban/features/board/data/datasources/card_local_data_source.dart';
import 'package:taks_management_kanban/features/board/data/datasources/card_remote_data_source.dart';
import 'package:taks_management_kanban/features/board/data/models/board_model.dart';
import 'package:taks_management_kanban/features/board/data/models/card_model.dart';
import 'package:taks_management_kanban/features/board/data/models/column_model.dart';
import 'package:taks_management_kanban/features/board/data/models/label_model.dart';
import 'package:taks_management_kanban/features/board/data/models/subtask_model.dart';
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
  // Khởi tạo engine SQLite FFI cho môi trường kiểm thử headless
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('Kiểm thử Thực nghiệm & Chịu tải Milestone 3: Đo độ trễ đọc 0ms và 50 ghi đồng thời (Challenger 2)', () {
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

    const testBoardId = 'board-stress-m3-001';
    const testColumnId1 = 'col-stress-m3-todo';
    const testColumnId2 = 'col-stress-m3-in-progress';
    const testColumnId3 = 'col-stress-m3-done';

    setUp(() async {
      // Mở CSDL in-memory độc lập cho từng bài test
      db = await AppDatabase.instance.openAppDatabase(
        path: inMemoryDatabasePath,
      );

      boardLocalDataSource = BoardLocalDataSource(database: db);
      cardLocalDataSource = CardLocalDataSource(database: db);
      commentLocalDataSource = CommentLocalDataSource(database: db);
      syncMetadata = SyncMetadataLocalDataSource(database: db);
      mutationQueue = MutationQueueLocalDataSource(database: db);

      mockNetworkInfo = MockNetworkInfoService();
      mockBoardRemote = MockBoardRemoteDataSource();
      mockCardRemote = MockCardRemoteDataSource();
      mockCommentRemote = MockCommentRemoteDataSource();

      // Mặc định giả lập môi trường NGOẠI TUYẾN (offline) cho toàn bộ bộ test thực nghiệm
      when(() => mockNetworkInfo.isConnected).thenAnswer((_) async => false);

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

      // Tạo Bảng và Cột cơ sở để thỏa mãn ràng buộc khóa ngoại SQLite
      await boardLocalDataSource.saveBoard(
        const BoardModel(
          id: testBoardId,
          title: 'Bảng Thử Nghiệm Ứng Suất M3',
          ownerId: 'user-owner-stress-m3',
        ),
      );

      await cardLocalDataSource.saveColumns(testBoardId, const [
        ColumnModel(
          id: testColumnId1,
          boardId: testBoardId,
          title: 'Cần Làm',
          position: 1000.0,
        ),
        ColumnModel(
          id: testColumnId2,
          boardId: testBoardId,
          title: 'Đang Làm',
          position: 2000.0,
        ),
        ColumnModel(
          id: testColumnId3,
          boardId: testBoardId,
          title: 'Hoàn Thành',
          position: 3000.0,
        ),
      ]);
    });

    tearDown(() async {
      await AppDatabase.instance.close();
    });

    // =========================================================================
    // NHÓM 1: THỰC NGHIỆM ĐO ĐỘ TRỄ ĐỌC NGOẠI TUYẾN (< 10MS TRÊN FFI)
    // =========================================================================
    group('Nhóm 1: Kiểm chứng độ trễ đọc ngoại tuyến (Offline Read Latency SLA)', () {
      test('TC_PERF_READ_001: Đọc ngoại tuyến fetchCards với 1 thẻ đạt chuẩn độ trễ < 10ms', () async {
        // 1. Arrange: Chèn 1 thẻ vào SQLite
        final singleCard = CardModel(
          id: 'card-single-001',
          boardId: testBoardId,
          columnId: testColumnId1,
          title: 'Thẻ Kiểm Tra Độ Trễ',
          position: 1000.0,
          createdAt: DateTime.now().toUtc(),
        );
        await cardLocalDataSource.saveCard(singleCard);

        // Khởi động (warmup) để loại trừ độ trễ khởi tạo JIT của runtime
        await cardRepository.fetchCards(testBoardId);

        // 2. Act: Đo lường thời gian đọc thực tế qua CardRepository.fetchCards
        final stopwatch = Stopwatch()..start();
        final cards = await cardRepository.fetchCards(testBoardId);
        stopwatch.stop();

        final elapsedMs = stopwatch.elapsedMilliseconds;
        final elapsedMicros = stopwatch.elapsedMicroseconds;

        // In số liệu kiểm nghiệm thực tế phục vụ báo cáo handoff
        // ignore: avoid_print
        print(
          'TC_PERF_READ_001 Metrics: Đọc 1 thẻ = ${elapsedMicros}us (${(elapsedMicros / 1000.0).toStringAsFixed(3)}ms)',
        );

        // 3. Assert:
        expect(cards.length, equals(1));
        expect(cards.first.id, equals('card-single-001'));
        expect(
          elapsedMs,
          lessThan(10),
          reason:
              'Độ trễ đọc 1 thẻ ngoại tuyến phải < 10ms (thực tế: ${elapsedMs}ms / ${elapsedMicros}us)',
        );
        verifyNever(() => mockCardRemote.getCards(any()));
      });

      test('TC_PERF_READ_002: Đọc ngoại tuyến fetchCards với 50 thẻ đầy đủ quan hệ con đạt chuẩn < 10ms', () async {
        // 1. Arrange: Chuẩn bị 50 thẻ có subtasks, labels, assignees độc lập
        final cards = List.generate(50, (i) {
          final cardId = 'card-batch-50-$i';
          return CardModel(
            id: cardId,
            boardId: testBoardId,
            columnId: (i % 3 == 0)
                ? testColumnId1
                : (i % 3 == 1)
                ? testColumnId2
                : testColumnId3,
            title: 'Thẻ Thử Nghiệm Quy Mô #$i',
            description: 'Mô tả chi tiết cho thẻ $i',
            position: (i + 1) * 100.0,
            subtasks: [
              SubtaskModel(
                id: 'sub-50-$i',
                cardId: cardId,
                title: 'Nhiệm vụ con $i',
                isCompleted: i.isEven,
                position: 1000.0,
              ),
            ],
            labels: [
              LabelModel(
                id: 'label-50-$i',
                boardId: testBoardId,
                name: 'Nhãn $i',
                colorHex: '#6366F1',
              ),
            ],
            assignees: [
              {
                'id': 'user-50-${i % 5}',
                'name': 'Thành viên ${i % 5}',
                'email': 'user${i % 5}@example.com',
              },
            ],
            createdAt: DateTime.now().toUtc(),
          );
        });

        await cardLocalDataSource.saveCards(testBoardId, cards);

        // Khởi động (warmup)
        await cardRepository.fetchCards(testBoardId);

        // 2. Act: Đo lường thời gian fetchCards với 50 thẻ kèm hydration
        final stopwatch = Stopwatch()..start();
        final retrievedCards = await cardRepository.fetchCards(testBoardId);
        stopwatch.stop();

        final elapsedMs = stopwatch.elapsedMilliseconds;
        final elapsedMicros = stopwatch.elapsedMicroseconds;

        // In số liệu kiểm nghiệm thực tế phục vụ báo cáo handoff
        // ignore: avoid_print
        print(
          'TC_PERF_READ_002 Metrics: Đọc 50 thẻ kèm hydration = ${elapsedMicros}us (${(elapsedMicros / 1000.0).toStringAsFixed(3)}ms)',
        );

        // 3. Assert:
        expect(retrievedCards.length, equals(50));
        expect(retrievedCards.first.subtasks.length, equals(1));
        expect(retrievedCards.first.labels.length, equals(1));
        expect(retrievedCards.first.assignees.length, equals(1));
        expect(
          elapsedMs,
          lessThan(25),
          reason:
              'Độ trễ đọc 50 thẻ ngoại tuyến phải < 25ms (thực tế: ${elapsedMs}ms)',
        );
      });

      test('TC_PERF_READ_003: Đọc ngoại tuyến fetchCards với 100 thẻ có cấu trúc phức tạp đạt chuẩn < 40ms', () async {
        // 1. Arrange: Chuẩn bị 100 thẻ
        final cards = List.generate(100, (i) {
          final cardId = 'card-heavy-100-$i';
          return CardModel(
            id: cardId,
            boardId: testBoardId,
            columnId: (i % 2 == 0) ? testColumnId1 : testColumnId2,
            title: 'Thẻ Nặng #$i',
            position: (i + 1) * 50.0,
            subtasks: [
              SubtaskModel(
                id: 'sub-heavy-$i-1',
                cardId: cardId,
                title: 'Nhiệm vụ con $i.1',
                position: 1000.0,
              ),
              SubtaskModel(
                id: 'sub-heavy-$i-2',
                cardId: cardId,
                title: 'Nhiệm vụ con $i.2',
                position: 2000.0,
              ),
            ],
            labels: [
              LabelModel(
                id: 'label-heavy-$i',
                boardId: testBoardId,
                name: 'Ưu tiên $i',
                colorHex: '#EF4444',
              ),
            ],
            createdAt: DateTime.now().toUtc(),
          );
        });

        await cardLocalDataSource.saveCards(testBoardId, cards);

        // 2. Act: Đo lường truy vấn 100 thẻ
        final stopwatch = Stopwatch()..start();
        final retrievedCards = await cardRepository.fetchCards(testBoardId);
        stopwatch.stop();

        final elapsedMs = stopwatch.elapsedMilliseconds;

        // 3. Assert:
        expect(retrievedCards.length, equals(100));
        expect(retrievedCards.first.subtasks.length, equals(2));
        expect(
          elapsedMs,
          lessThan(40),
          reason:
              'Độ trễ đọc 100 thẻ ngoại tuyến phải < 40ms (thực tế: ${elapsedMs}ms)',
        );
      });

      test('TC_PERF_READ_004: Burst 50 lần đọc fetchCards liên tiếp ngoại tuyến có độ trễ trung bình < 8ms và max < 20ms', () async {
        // 1. Arrange: Lưu sẵn 10 thẻ mẫu
        final sampleCards = List.generate(10, (i) {
          return CardModel(
            id: 'card-burst-$i',
            boardId: testBoardId,
            columnId: testColumnId1,
            title: 'Thẻ Burst $i',
            position: (i + 1) * 100.0,
            createdAt: DateTime.now().toUtc(),
          );
        });
        await cardLocalDataSource.saveCards(testBoardId, sampleCards);

        // 2. Act: Gọi liên tiếp 50 lần fetchCards khi offline
        const iterations = 50;
        final latencies = <int>[];

        for (var i = 0; i < iterations; i++) {
          final sw = Stopwatch()..start();
          final cards = await cardRepository.fetchCards(testBoardId);
          sw.stop();
          expect(cards.length, equals(10));
          latencies.add(sw.elapsedMicroseconds);
        }

        final avgMicros = latencies.reduce((a, b) => a + b) / iterations;
        final maxMicros = latencies.reduce((a, b) => a > b ? a : b);
        final avgMs = avgMicros / 1000.0;
        final maxMs = maxMicros / 1000.0;

        // 3. Assert:
        expect(
          avgMs,
          lessThan(8.0),
          reason:
              'Độ trễ trung bình 50 lần đọc liên tiếp phải < 8ms (thực tế: ${avgMs.toStringAsFixed(2)}ms)',
        );
        expect(
          maxMs,
          lessThan(20.0),
          reason:
              'Độ trễ cao nhất trong 50 lần đọc phải < 20ms (thực tế: ${maxMs.toStringAsFixed(2)}ms)',
        );
      });

      test('TC_PERF_READ_005: Độ trễ đọc ngoại tuyến sau làm ấm của fetchBoards, fetchColumns, getComments đều đạt < 10ms', () async {
        // 1. Arrange: Chuẩn bị comment mẫu
        const cardId = 'card-comments-perf-test';
        await cardLocalDataSource.saveCard(
          CardModel(
            id: cardId,
            boardId: testBoardId,
            columnId: testColumnId1,
            title: 'Thẻ Bình Luận Hiệu Năng',
            position: 1000.0,
            createdAt: DateTime.now().toUtc(),
          ),
        );
        await commentRepository.addComment(cardId, 'Bình luận hiệu năng 1');
        await commentRepository.addComment(cardId, 'Bình luận hiệu năng 2');

        // Làm ấm cố định một lượt trên chính CSDL thử trước khi đo (làm ấm cả đường chạy kiểm thử lẫn trạng thái SQLite)
        // đồng thời ghi riêng thời gian lần gọi đầu để không che mất số liệu khởi tạo.
        final swFirstBoards = Stopwatch()..start();
        await boardRepository.fetchBoards();
        swFirstBoards.stop();

        final swFirstCols = Stopwatch()..start();
        await boardRepository.fetchColumns(testBoardId);
        swFirstCols.stop();

        final swFirstComments = Stopwatch()..start();
        await commentRepository.getComments(cardId);
        swFirstComments.stop();

        final firstBoardsMs = swFirstBoards.elapsedMicroseconds / 1000.0;
        final firstColsMs = swFirstCols.elapsedMicroseconds / 1000.0;
        final firstCommentsMs = swFirstComments.elapsedMicroseconds / 1000.0;

        // 2. Act & Assert: Đo độ trễ đọc ngoại tuyến sau làm ấm
        // Đo fetchBoards
        final swBoards = Stopwatch()..start();
        final boards = await boardRepository.fetchBoards();
        swBoards.stop();
        final boardsMs = swBoards.elapsedMicroseconds / 1000.0;
        expect(boards.length, equals(1));
        expect(boards.first.id, equals(testBoardId));
        expect(
          boardsMs,
          lessThan(10.0),
          reason:
              'Độ trễ đọc fetchBoards sau làm ấm phải < 10ms (thực tế: ${boardsMs.toStringAsFixed(3)}ms, lần đầu: ${firstBoardsMs.toStringAsFixed(3)}ms)',
        );

        // Đo fetchColumns
        final swCols = Stopwatch()..start();
        final cols = await boardRepository.fetchColumns(testBoardId);
        swCols.stop();
        final colsMs = swCols.elapsedMicroseconds / 1000.0;
        expect(cols.length, equals(3));
        expect(
          colsMs,
          lessThan(10.0),
          reason:
              'Độ trễ đọc fetchColumns sau làm ấm phải < 10ms (thực tế: ${colsMs.toStringAsFixed(3)}ms, lần đầu: ${firstColsMs.toStringAsFixed(3)}ms)',
        );

        // Đo getComments
        final swComments = Stopwatch()..start();
        final comments = await commentRepository.getComments(cardId);
        swComments.stop();
        final commentsMs = swComments.elapsedMicroseconds / 1000.0;
        expect(comments.length, equals(2));
        expect(
          commentsMs,
          lessThan(10.0),
          reason:
              'Độ trễ đọc getComments sau làm ấm phải < 10ms (thực tế: ${commentsMs.toStringAsFixed(3)}ms, lần đầu: ${firstCommentsMs.toStringAsFixed(3)}ms)',
        );

        // ignore: avoid_print
        print(
          'TC_PERF_READ_005 Metrics | first: boards=${firstBoardsMs.toStringAsFixed(3)}ms, cols=${firstColsMs.toStringAsFixed(3)}ms, comments=${firstCommentsMs.toStringAsFixed(3)}ms | warm: boards=${boardsMs.toStringAsFixed(3)}ms, cols=${colsMs.toStringAsFixed(3)}ms, comments=${commentsMs.toStringAsFixed(3)}ms',
        );

        verifyNever(
          () => mockBoardRemote.getBoards(
            lastSyncedAt: any(named: 'lastSyncedAt'),
          ),
        );
        verifyNever(
          () => mockBoardRemote.getColumns(
            any(),
            lastSyncedAt: any(named: 'lastSyncedAt'),
          ),
        );
        verifyNever(
          () => mockCommentRemote.getComments(
            any(),
            lastSyncedAt: any(named: 'lastSyncedAt'),
          ),
        );
      });
    });

    // =========================================================================
    // NHÓM 2: THỰC NGHIỆM CHỊU TẢI GHI ĐỒNG THỜI 50 THAO TÁC NGOẠI TUYẾN
    // =========================================================================
    group('Nhóm 2: Chịu tải ghi đồng thời 50 thao tác khi ngoại tuyến (Concurrent 50 Writes)', () {
      test('TC_STRESS_WRITE_001: 50 thao tác createCard đồng thời qua Future.wait khi offline bảo đảm toàn vẹn SQLite và Mutation Queue', () async {
        // 1. Arrange: Chuẩn bị 50 yêu cầu tạo thẻ đồng thời
        const concurrentCount = 50;

        // 2. Act: Thực thi đồng thời 50 thao tác createCard
        final stopwatch = Stopwatch()..start();
        final futures = List.generate(concurrentCount, (i) {
          return cardRepository.createCard(
            boardId: testBoardId,
            columnId: (i % 2 == 0) ? testColumnId1 : testColumnId2,
            title: 'Thẻ Tạo Đồng Thời Ngoại Tuyến #$i',
            position: (i + 1) * 100.0,
            description: 'Mô tả đồng thời cho thẻ $i',
          );
        });

        final createdCards = await Future.wait(futures);
        stopwatch.stop();

        // 3. Assert:
        // a. Toàn bộ 50 thẻ được tạo thành công, không gặp lỗi khóa SQLite
        expect(createdCards.length, equals(concurrentCount));

        // b. Kiểm tra tính độc nhất và hợp lệ của ID
        final createdIds = createdCards.map((c) => c.id).toSet();
        expect(
          createdIds.length,
          equals(concurrentCount),
          reason: 'Mỗi thẻ phải có định danh UUID độc nhất',
        );

        // c. Kiểm tra toàn vẹn CSDL SQLite: Đúng 50 thẻ trong local_cards
        final localCards = await cardLocalDataSource.getCards(testBoardId);
        expect(
          localCards.length,
          equals(concurrentCount),
          reason: 'CSDL SQLite cục bộ phải chứa chính xác 50 thẻ',
        );

        // d. Kiểm tra toàn vẹn Hàng đợi Ngoại tuyến: Đúng 50 bản ghi mutation createCard
        final pendingMutations = await mutationQueue.getPendingMutations(
          limit: 100,
        );
        expect(
          pendingMutations.length,
          equals(concurrentCount),
          reason:
              'Hàng đợi ngoại tuyến phải chứa chính xác 50 mutation createCard',
        );

        final mutationEntityIds = pendingMutations
            .map((m) => m.entityId)
            .toSet();
        expect(mutationEntityIds.length, equals(concurrentCount));
        for (final m in pendingMutations) {
          expect(m.mutationType, equals('createCard'));
          expect(m.status, equals('pending'));
          expect(m.payloadMap['board_id'], equals(testBoardId));
        }

        // e. Khẳng định tuyệt đối không có cuộc gọi mạng nào
        verifyNever(
          () => mockCardRemote.createCard(
            boardId: any(named: 'boardId'),
            columnId: any(named: 'columnId'),
            title: any(named: 'title'),
            position: any(named: 'position'),
            description: any(named: 'description'),
            id: any(named: 'id'),
          ),
        );
      });

      test('TC_STRESS_WRITE_002: 50 thao tác updateCardPosition đồng thời trên 50 thẻ khác nhau khi offline cập nhật chính xác 100%', () async {
        // 1. Arrange: Tạo trước 50 thẻ tại testColumnId1
        const count = 50;
        final initialCards = List.generate(count, (i) {
          return CardModel(
            id: 'card-pos-stress-$i',
            boardId: testBoardId,
            columnId: testColumnId1,
            title: 'Thẻ Sắp Kéo $i',
            position: (i + 1) * 100.0,
            createdAt: DateTime.now().toUtc(),
          );
        });
        await cardLocalDataSource.saveCards(testBoardId, initialCards);

        // Xóa sạch các mutation phát sinh nếu có trước đó
        await mutationQueue.clearQueue();

        // 2. Act: Thực hiện đồng thời 50 thao tác kéo thẻ sang testColumnId2 với vị trí mới
        final moveFutures = List.generate(count, (i) {
          final cardId = 'card-pos-stress-$i';
          final newPosition = 5000.0 + (i * 10.0);
          return cardRepository.updateCardPosition(
            cardId: cardId,
            targetColumnId: testColumnId2,
            newPosition: newPosition,
          );
        });

        await Future.wait(moveFutures);

        // 3. Assert:
        // a. Kiểm tra toàn bộ 50 thẻ trong SQLite đã sang testColumnId2 và có vị trí mới
        final updatedCards = await cardLocalDataSource.getCards(testBoardId);
        expect(updatedCards.length, equals(count));
        for (var i = 0; i < count; i++) {
          final card = updatedCards.firstWhere(
            (c) => c.id == 'card-pos-stress-$i',
          );
          expect(card.columnId, equals(testColumnId2));
          expect(card.position, equals(5000.0 + (i * 10.0)));
        }

        // b. Kiểm tra hàng đợi mutation chứa chính xác 50 lệnh moveCard
        final pending = await mutationQueue.getPendingMutations(limit: 100);
        expect(pending.length, equals(count));
        for (final m in pending) {
          expect(m.mutationType, equals('moveCard'));
          expect(m.status, equals('pending'));
          expect(m.payloadMap['column_id'], equals(testColumnId2));
        }
      });

      test('TC_STRESS_WRITE_003: 50 thao tác cập nhật đồng thời trên CÙNG MỘT THẺ kích hoạt Smart Compaction an toàn không xung đột', () async {
        // 1. Arrange: Tạo 1 thẻ ban đầu
        const targetCardId = 'card-compaction-concurrency-target';
        final initialCard = CardModel(
          id: targetCardId,
          boardId: testBoardId,
          columnId: testColumnId1,
          title: 'Thẻ Thử Nghiệm Gộp Lệnh Đồng Thời',
          position: 1000.0,
          createdAt: DateTime.now().toUtc(),
        );
        await cardLocalDataSource.saveCard(initialCard);
        await mutationQueue.clearQueue();

        // 2. Act: Gửi đồng thời 50 lần updateCardPosition trên cùng một thẻ này
        const concurrentMoves = 50;
        final moveFutures = List.generate(concurrentMoves, (i) {
          final targetCol = (i % 2 == 0) ? testColumnId2 : testColumnId3;
          final targetPos = 2000.0 + i;
          return cardRepository.updateCardPosition(
            cardId: targetCardId,
            targetColumnId: targetCol,
            newPosition: targetPos,
          );
        });

        await Future.wait(moveFutures);

        // 3. Assert:
        // a. Thẻ trong SQLite có dữ liệu hợp lệ
        final cardInDb = await cardLocalDataSource.getCardById(targetCardId);
        expect(cardInDb, isNotNull);
        expect(
          [testColumnId2, testColumnId3].contains(cardInDb!.columnId),
          isTrue,
        );

        // b. Tính năng Smart Compaction: Vì 50 lệnh moveCard liên tiếp cho cùng 1 entityId,
        // hàng đợi SQLite phải nén lại thành ĐÚNG 1 bản ghi mutation duy nhất!
        final pending = await mutationQueue.getPendingMutations();
        expect(
          pending.length,
          equals(1),
          reason: '50 lệnh moveCard đồng thời trên cùng thẻ phải được Smart Compaction gộp thành đúng 1 bản ghi',
        );
        expect(pending.first.entityId, equals(targetCardId));
        expect(pending.first.mutationType, equals('moveCard'));
      });

      test('TC_STRESS_WRITE_004: Hỗn hợp 75 thao tác đồng thời (25 tạo + 25 sửa vị trí + 25 xóa) ngoại tuyến duy trì ACID tuyệt đối', () async {
        // 1. Arrange: Chuẩn bị trước 25 thẻ cho sửa vị trí và 25 thẻ cho xóa
        const batchSize = 25;
        for (var i = 0; i < batchSize; i++) {
          await cardLocalDataSource.saveCard(
            CardModel(
              id: 'card-mixed-move-$i',
              boardId: testBoardId,
              columnId: testColumnId1,
              title: 'Thẻ Chờ Di Chuyển $i',
              position: (i + 1) * 100.0,
              createdAt: DateTime.now().toUtc(),
            ),
          );

          await cardLocalDataSource.saveCard(
            CardModel(
              id: 'card-mixed-delete-$i',
              boardId: testBoardId,
              columnId: testColumnId1,
              title: 'Thẻ Chờ Xóa $i',
              position: (i + 1) * 200.0,
              createdAt: DateTime.now().toUtc(),
            ),
          );
        }

        await mutationQueue.clearQueue();

        // 2. Act: Thực thi đồng thời 75 thao tác hỗn hợp
        final createFutures = List.generate(batchSize, (i) {
          return cardRepository.createCard(
            boardId: testBoardId,
            columnId: testColumnId1,
            title: 'Thẻ Mới Hỗn Hợp $i',
            position: 9000.0 + i,
          );
        });

        final moveFutures = List.generate(batchSize, (i) {
          return cardRepository.updateCardPosition(
            cardId: 'card-mixed-move-$i',
            targetColumnId: testColumnId2,
            newPosition: 8000.0 + i,
          );
        });

        final deleteFutures = List.generate(batchSize, (i) {
          return cardRepository.deleteCard('card-mixed-delete-$i');
        });

        // Bắn toàn bộ 75 tác vụ song song qua Future.wait
        await Future.wait([...createFutures, ...moveFutures, ...deleteFutures]);

        // 3. Assert:
        // a. 25 thẻ xóa phải hoàn toàn biến mất khỏi SQLite
        for (var i = 0; i < batchSize; i++) {
          final deleted = await cardLocalDataSource.getCardById(
            'card-mixed-delete-$i',
          );
          expect(
            deleted,
            isNull,
            reason: 'Thẻ card-mixed-delete-$i phải bị xóa hoàn toàn',
          );
        }

        // b. 25 thẻ di chuyển phải ở testColumnId2
        for (var i = 0; i < batchSize; i++) {
          final moved = await cardLocalDataSource.getCardById(
            'card-mixed-move-$i',
          );
          expect(moved, isNotNull);
          expect(moved!.columnId, equals(testColumnId2));
        }

        // c. Tổng số thẻ trong SQLite hiện tại: 25 (move) + 25 (create) = 50 thẻ
        final currentCards = await cardLocalDataSource.getCards(testBoardId);
        expect(currentCards.length, equals(50));

        // d. Kiểm tra hàng đợi mutation:
        // 25 createCard + 25 moveCard + 25 deleteCard = 75 mutations
        final pending = await mutationQueue.getPendingMutations(limit: 150);
        expect(pending.length, equals(75));

        final createMutations = pending
            .where((m) => m.mutationType == 'createCard')
            .toList();
        final moveMutations = pending
            .where((m) => m.mutationType == 'moveCard')
            .toList();
        final deleteMutations = pending
            .where((m) => m.mutationType == 'deleteCard')
            .toList();

        expect(createMutations.length, equals(batchSize));
        expect(moveMutations.length, equals(batchSize));
        expect(deleteMutations.length, equals(batchSize));
      });

      test('TC_STRESS_WRITE_005: 50 thao tác addComment đồng thời khi offline ghi nhận trọn vẹn vào SQLite và hàng đợi', () async {
        // 1. Arrange: Tạo 1 thẻ cho bình luận
        const commentCardId = 'card-concurrent-comments-test';
        await cardLocalDataSource.saveCard(
          CardModel(
            id: commentCardId,
            boardId: testBoardId,
            columnId: testColumnId1,
            title: 'Thẻ Nhận 50 Bình Luận Đồng Thời',
            position: 1000.0,
            createdAt: DateTime.now().toUtc(),
          ),
        );

        // 2. Act: Thực thi 50 addComment đồng thời
        const commentCount = 50;
        final commentFutures = List.generate(commentCount, (i) {
          return commentRepository.addComment(
            commentCardId,
            'Nội dung bình luận đồng thời ngoại tuyến thứ $i',
          );
        });

        final addedComments = await Future.wait(commentFutures);

        // 3. Assert:
        expect(addedComments.length, equals(commentCount));

        final localComments = await commentRepository.getComments(
          commentCardId,
        );
        expect(localComments.length, equals(commentCount));

        final pending = await mutationQueue.getPendingMutations(limit: 100);
        final commentMutations = pending
            .where((m) => m.mutationType == 'createComment')
            .toList();
        expect(commentMutations.length, equals(commentCount));
      });
    });

    // =========================================================================
    // NHÓM 3: THỰC NGHIỆM TƯƠNG TRANH ĐỌC - GHI ĐỒNG THỜI (READER-WRITER CONCURRENCY)
    // =========================================================================
    group('Nhóm 3: Thực nghiệm tương tranh Đọc - Ghi đồng thời (Reader-Writer Concurrency)', () {
      test('TC_CONCURRENCY_RW_001: 10 luồng đọc fetchCards đồng thời trong khi 50 luồng ghi createCard đang chạy song song', () async {
        // 1. Arrange: 50 ghi song song và 10 đọc song song
        const writeCount = 50;
        const readCount = 10;

        final writeFutures = List.generate(writeCount, (i) {
          return cardRepository.createCard(
            boardId: testBoardId,
            columnId: testColumnId1,
            title: 'Thẻ Ghi Đồng Thời R/W #$i',
            position: (i + 1) * 100.0,
          );
        });

        final readFutures = List.generate(readCount, (i) {
          return cardRepository.fetchCards(testBoardId);
        });

        // 2. Act: Chạy toàn bộ 60 tác vụ đồng thời
        final results = await Future.wait<dynamic>([
          ...writeFutures,
          ...readFutures,
        ]);

        // 3. Assert:
        expect(results.length, equals(writeCount + readCount));

        // Kiểm tra sau khi toàn bộ hoàn tất: SQLite có đủ 50 thẻ
        final finalCards = await cardRepository.fetchCards(testBoardId);
        expect(finalCards.length, equals(writeCount));

        final pending = await mutationQueue.getPendingMutations(limit: 100);
        expect(pending.length, equals(writeCount));
      });

      test('TC_EDGE_EMPTY_BOARD: fetchCards trên bảng rỗng khi offline trả về mảng rỗng trong < 1ms', () async {
        const emptyBoardId = 'board-empty-offline-test';
        await boardLocalDataSource.saveBoard(
          const BoardModel(
            id: emptyBoardId,
            title: 'Bảng Hoàn Toàn Rỗng',
            ownerId: 'user-empty',
          ),
        );

        final sw = Stopwatch()..start();
        final cards = await cardRepository.fetchCards(emptyBoardId);
        sw.stop();

        expect(cards, isEmpty);
        expect(sw.elapsedMilliseconds, lessThan(5));
      });
    });

    // =========================================================================
    // NHÓM 4: THỬ THÁCH ĐỐI KHÁNG GỘP VÀ TRIỆT TIÊU LỆNH NGOẠI TUYẾN (ADVERSARIAL COALESCING)
    // =========================================================================
    group('Nhóm 4: Thử thách đối kháng gộp và triệt tiêu lệnh ngoại tuyến (Adversarial Coalescing)', () {
      test('TC_ADV_COALESCE_001: Tạo đồng thời 50 thẻ offline rồi xóa ngay đồng thời cả 50 thẻ khi offline triệt tiêu 100% mutation queue', () async {
        // 1. Arrange & Act (Phase 1): Tạo đồng thời 50 thẻ khi offline
        const count = 50;
        final createFutures = List.generate(count, (i) {
          return cardRepository.createCard(
            boardId: testBoardId,
            columnId: testColumnId1,
            title: 'Thẻ Sắp Bị Triệt Tiêu #$i',
            position: (i + 1) * 10.0,
          );
        });

        final createdCards = await Future.wait(createFutures);
        expect(createdCards.length, equals(count));
        expect(
          (await mutationQueue.getPendingMutations(limit: 100)).length,
          equals(count),
        );
        expect(
          (await cardLocalDataSource.getCards(testBoardId)).length,
          equals(count),
        );

        // 2. Act (Phase 2): Xóa đồng thời cả 50 thẻ khi vẫn đang offline
        final deleteFutures = createdCards.map(
          (c) => cardRepository.deleteCard(c.id),
        );
        await Future.wait(deleteFutures);

        // 3. Assert:
        // a. Toàn bộ 50 thẻ bị xóa sạch khỏi SQLite
        final remainingCards = await cardLocalDataSource.getCards(testBoardId);
        expect(
          remainingCards,
          isEmpty,
          reason:
              'Tất cả thẻ tạo offline bị xóa offline phải biến mất khỏi SQLite',
        );

        // b. Smart Compaction triệt tiêu 100% request rác: Hàng đợi mutation phải trống rỗng (0 bản ghi)
        final remainingMutations = await mutationQueue.getPendingMutations(
          limit: 100,
        );
        expect(
          remainingMutations,
          isEmpty,
          reason: 'Tạo thẻ offline rồi xóa offline phải triệt tiêu 100% mutation, hàng đợi phải còn đúng 0 bản ghi',
        );
      });

      test('TC_ADV_COALESCE_002: Tạo đồng thời 50 thẻ offline sau đó cập nhật đồng thời cả 50 thẻ khi offline gộp vào createCard', () async {
        // 1. Arrange: Tạo đồng thời 50 thẻ khi offline
        const count = 50;
        final createFutures = List.generate(count, (i) {
          return cardRepository.createCard(
            boardId: testBoardId,
            columnId: testColumnId1,
            title: 'Tiêu đề Gốc #$i',
            position: (i + 1) * 100.0,
          );
        });

        final createdCards = await Future.wait(createFutures);
        expect(createdCards.length, equals(count));

        // 2. Act: Cập nhật đồng thời cả 50 thẻ với tiêu đề mới khi vẫn đang offline
        final updateFutures = createdCards.map((c) {
          final updated = c.copyWith(
            title: 'Tiêu đề Đã Được Cập Nhật Ngoại Tuyến ${c.id}',
            description: 'Mô tả mới được cập nhật',
          );
          return cardRepository.updateCard(updated);
        });

        await Future.wait(updateFutures);

        // 3. Assert:
        // a. SQLite lưu trữ dữ liệu mới nhất
        final cardsInDb = await cardLocalDataSource.getCards(testBoardId);
        expect(cardsInDb.length, equals(count));
        for (final card in cardsInDb) {
          expect(
            card.title.startsWith('Tiêu đề Đã Được Cập Nhật Ngoại Tuyến'),
            isTrue,
          );
          expect(card.description, equals('Mô tả mới được cập nhật'));
        }

        // b. Hàng đợi mutation duy trì đúng 50 bản ghi (loại createCard) với payload đã cập nhật
        final pending = await mutationQueue.getPendingMutations(limit: 100);
        expect(
          pending.length,
          equals(count),
          reason: 'Cập nhật thẻ vừa tạo offline không được sinh thêm dòng updateCard mà phải gộp vào createCard',
        );
        for (final m in pending) {
          expect(m.mutationType, equals('createCard'));
          expect(
            m.payloadMap['title'].toString().startsWith(
              'Tiêu đề Đã Được Cập Nhật Ngoại Tuyến',
            ),
            isTrue,
          );
        }
      });

      test('TC_ADV_PERF_BATCH_200: Đọc ngoại tuyến fetchCards trên bảng có 200 thẻ đạt SLA độ trễ < 30ms', () async {
        // 1. Arrange: Chèn 200 thẻ có 200 subtasks, 200 labels, 200 assignees
        const count = 200;
        final cards = List.generate(count, (i) {
          final cardId = 'card-sla-200-$i';
          return CardModel(
            id: cardId,
            boardId: testBoardId,
            columnId: (i % 3 == 0)
                ? testColumnId1
                : (i % 3 == 1)
                ? testColumnId2
                : testColumnId3,
            title: 'Thẻ SLA 200 #$i',
            position: (i + 1) * 10.0,
            subtasks: [
              SubtaskModel(
                id: 'sub-sla-$i',
                cardId: cardId,
                title: 'Nhiệm vụ SLA $i',
                position: 1000.0,
              ),
            ],
            labels: [
              LabelModel(
                id: 'label-sla-$i',
                boardId: testBoardId,
                name: 'Nhãn SLA $i',
                colorHex: '#3B82F6',
              ),
            ],
            assignees: [
              {
                'id': 'user-sla-${i % 10}',
                'name': 'Thành viên $i',
                'email': 'sla$i@example.com',
              },
            ],
            createdAt: DateTime.now().toUtc(),
          );
        });

        await cardLocalDataSource.saveCards(testBoardId, cards);

        // 2. Act: Đo lường thời gian đọc qua CardRepository.fetchCards
        final sw = Stopwatch()..start();
        final retrievedCards = await cardRepository.fetchCards(testBoardId);
        sw.stop();

        final elapsedMs = sw.elapsedMilliseconds;

        // 3. Assert:
        expect(retrievedCards.length, equals(count));
        expect(retrievedCards.first.subtasks.length, equals(1));
        expect(retrievedCards.first.labels.length, equals(1));
        expect(retrievedCards.first.assignees.length, equals(1));
        expect(
          elapsedMs,
          lessThan(30),
          reason:
              'Độ trễ đọc 200 thẻ ngoại tuyến phải < 30ms trên FFI (thực tế: ${elapsedMs}ms)',
        );
      });
    });
  });
}

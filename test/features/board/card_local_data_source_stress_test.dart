import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:taks_management_kanban/core/database/app_database.dart';
import 'package:taks_management_kanban/features/board/data/datasources/board_local_data_source.dart';
import 'package:taks_management_kanban/features/board/data/datasources/card_local_data_source.dart';
import 'package:taks_management_kanban/features/board/data/models/board_model.dart';
import 'package:taks_management_kanban/features/board/data/models/card_model.dart';
import 'package:taks_management_kanban/features/board/data/models/column_model.dart';
import 'package:taks_management_kanban/features/board/data/models/label_model.dart';
import 'package:taks_management_kanban/features/board/data/models/subtask_model.dart';

void main() {
  // Khởi tạo engine SQLite FFI cho môi trường headless
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('Kiểm thử Thực nghiệm & Chịu tải: CardLocalDataSource (Challenger 2)', () {
    late Database db;
    late CardLocalDataSource cardDataSource;
    late BoardLocalDataSource boardDataSource;

    const testBoardId = 'board-stress-test-1';
    const testColumnId1 = 'col-stress-todo';
    const testColumnId2 = 'col-stress-doing';
    const testColumnId3 = 'col-stress-done';

    setUp(() async {
      // Mở CSDL in-memory độc lập cho từng ca kiểm thử
      db = await AppDatabase.instance.openAppDatabase(
        path: inMemoryDatabasePath,
      );
      cardDataSource = CardLocalDataSource(database: db);
      boardDataSource = BoardLocalDataSource(database: db);

      // Khởi tạo Bảng Kanban mẫu
      await boardDataSource.saveBoard(
        const BoardModel(
          id: testBoardId,
          title: 'Bang Kiem Thu Hieu Nang Chịu Tai',
          ownerId: 'user-owner-stress',
        ),
      );

      // Khởi tạo 3 Cột mẫu để chứa các thẻ
      await cardDataSource.saveColumns(testBoardId, [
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
        const ColumnModel(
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

    test('TC_BUG_001_EMPIRICAL: Lưu nhiều thẻ dùng chung 1 Nhãn bị mất nhãn vì ConflictAlgorithm.replace gây CASCADE DELETE', () async {
      // 1. Chuẩn bị: Tạo 2 thẻ cùng dùng chung nhãn 'label-shared'
      const sharedLabel = LabelModel(
        id: 'label-shared',
        boardId: testBoardId,
        name: 'Urgent Bug',
        colorHex: '#EF4444',
      );

      final card1 = const CardModel(
        id: 'card-1',
        columnId: testColumnId1,
        boardId: testBoardId,
        title: 'Thẻ Thứ Nhất',
        position: 1000.0,
        labels: [sharedLabel],
      );

      final card2 = const CardModel(
        id: 'card-2',
        columnId: testColumnId1,
        boardId: testBoardId,
        title: 'Thẻ Thứ Hai',
        position: 2000.0,
        labels: [sharedLabel],
      );

      // 2. Thực thi: Lưu thẻ 1 trước
      await cardDataSource.saveCard(card1);
      final card1Before = await cardDataSource.getCardById('card-1');
      expect(
        card1Before!.labels.length,
        equals(1),
        reason: 'Thẻ 1 phải có 1 nhãn sau khi lưu',
      );

      // Lưu thẻ 2 (cùng dùng sharedLabel)
      await cardDataSource.saveCard(card2);

      // 3. Xác nhận: Kiểm tra thẻ 1 còn nhãn không?
      final card1After = await cardDataSource.getCardById('card-1');
      final card2After = await cardDataSource.getCardById('card-2');

      // Nếu bug tồn tại, thẻ 1 bị mất sạch nhãn (length == 0) vì SQLite CASCADE DELETE trên local_card_labels
      expect(
        card1After!.labels.length,
        equals(1),
        reason: 'Lỗi nghiêm trọng: Thẻ 1 bị mất nhãn sau khi Thẻ 2 được lưu cùng nhãn!',
      );
      expect(card2After!.labels.length, equals(1));
    });

    test('TC_BUG_002_EMPIRICAL: Cập nhật Cột đã có thẻ bằng saveColumn bị mất sạch thẻ trong cột vì ConflictAlgorithm.replace gây CASCADE DELETE', () async {
      // 1. Chuẩn bị: Tạo thẻ thuộc testColumnId1
      final card = const CardModel(
        id: 'card-in-col1',
        columnId: testColumnId1,
        boardId: testBoardId,
        title: 'Thẻ Thuộc Cột 1',
        position: 1000.0,
      );
      await cardDataSource.saveCard(card);

      final cardsBefore = await cardDataSource.getCards(testBoardId);
      expect(cardsBefore.length, equals(1));

      // 2. Thực thi: Cập nhật tiêu đề cột 1 thông qua saveColumn
      await cardDataSource.saveColumn(
        const ColumnModel(
          id: testColumnId1,
          boardId: testBoardId,
          title: 'Cần Làm (Đã sửa tiêu đề)',
          position: 1000.0,
        ),
      );

      // 3. Xác nhận: Thẻ trong cột có bị xóa không?
      final cardsAfter = await cardDataSource.getCards(testBoardId);
      expect(
        cardsAfter.length,
        equals(1),
        reason: 'Lỗi nghiêm trọng: Sửa tiêu đề cột đã xóa sạch thẻ trong cột vì ON DELETE CASCADE!',
      );
    });

    test('TC_BUG_003_EMPIRICAL: Cập nhật Bảng đã có thẻ bằng saveBoard bị mất sạch cột và thẻ vì ConflictAlgorithm.replace gây CASCADE DELETE', () async {
      // 1. Chuẩn bị: Tạo thẻ trong bảng
      final card = const CardModel(
        id: 'card-in-board',
        columnId: testColumnId1,
        boardId: testBoardId,
        title: 'Thẻ Thuộc Bảng',
        position: 1000.0,
      );
      await cardDataSource.saveCard(card);

      final colsBefore = await cardDataSource.getColumns(testBoardId);
      final cardsBefore = await cardDataSource.getCards(testBoardId);
      expect(colsBefore.length, equals(3));
      expect(cardsBefore.length, equals(1));

      // 2. Thực thi: Cập nhật thông tin bảng qua saveBoard
      await boardDataSource.saveBoard(
        const BoardModel(
          id: testBoardId,
          title: 'Bảng Đã Sửa Tiêu Đề',
          ownerId: 'user-owner-stress',
          description: 'Mô tả mới',
        ),
      );

      // 3. Xác nhận: Cột và thẻ có còn không?
      final colsAfter = await cardDataSource.getColumns(testBoardId);
      final cardsAfter = await cardDataSource.getCards(testBoardId);
      expect(
        colsAfter.length,
        equals(3),
        reason:
            'Lỗi nghiêm trọng: Sửa bảng đã xóa sạch cột vì ON DELETE CASCADE!',
      );
      expect(
        cardsAfter.length,
        equals(1),
        reason:
            'Lỗi nghiêm trọng: Sửa bảng đã xóa sạch thẻ vì ON DELETE CASCADE!',
      );
    });

    test('TC_STRESS_BATCH_200: Ghi hàng loạt 200 thẻ không trùng nhãn và đo thời gian lưu trữ cùng độ trễ getCards', () async {
      // 1. Chuẩn bị: Chuẩn bị 200 thẻ với 200 nhãn độc lập để đo hiệu năng thuần
      const cardCount = 200;
      final cards = List.generate(cardCount, (i) {
        final cardId = 'card-perf-$i';
        return CardModel(
          id: cardId,
          columnId: (i % 2 == 0) ? testColumnId1 : testColumnId2,
          boardId: testBoardId,
          title: 'Thẻ Thử Nghiệm #$i',
          description: 'Mô tả thẻ $i',
          position: (i + 1) * 10.0,
          subtasks: [
            SubtaskModel(
              id: 'sub-$cardId-1',
              cardId: cardId,
              title: 'Nhiệm vụ con 1 thẻ $i',
              isCompleted: i.isEven,
              position: 1000.0,
            ),
          ],
          labels: [
            LabelModel(
              id: 'label-perf-$i',
              boardId: testBoardId,
              name: 'Nhãn $i',
              colorHex: '#6366F1',
            ),
          ],
          assignees: [
            {
              'id': 'user-perf-${i % 10}',
              'name': 'Thành viên ${i % 10}',
              'email': 'user${i % 10}@example.com',
            },
          ],
        );
      });

      // 2. Thực thi: Đo thời gian lưu 200 thẻ
      final saveStopwatch = Stopwatch()..start();
      await cardDataSource.saveCards(testBoardId, cards);
      saveStopwatch.stop();
      final saveElapsedMs = saveStopwatch.elapsedMilliseconds;

      // 3. Thực thi: Đo thời gian truy vấn getCards(200 thẻ) kèm nạp quan hệ
      final getStopwatch = Stopwatch()..start();
      final retrievedCards = await cardDataSource.getCards(testBoardId);
      getStopwatch.stop();
      final getElapsedMs = getStopwatch.elapsedMilliseconds;

      // 4. Xác nhận: Tính chính xác của dữ liệu
      expect(retrievedCards.length, equals(cardCount));
      expect(retrievedCards.first.subtasks.length, equals(1));
      expect(retrievedCards.first.labels.length, equals(1));
      expect(retrievedCards.first.assignees.length, equals(1));

      // Hiệu năng: saveCards < 3000ms và getCards < 500ms
      expect(saveElapsedMs, lessThan(3000));
      expect(getElapsedMs, lessThan(500));
    });

    test('TC_CONCURRENCY_001: Xung đột đồng thời khi 10 tác vụ song song gọi updateCardPosition', () async {
      // 1. Chuẩn bị: Tạo 10 thẻ
      const count = 10;
      final cards = List.generate(count, (i) {
        return CardModel(
          id: 'card-concurrent-$i',
          columnId: testColumnId1,
          boardId: testBoardId,
          title: 'Thẻ Đồng Thời $i',
          position: i * 100.0,
        );
      });
      await cardDataSource.saveCards(testBoardId, cards);

      // 2. Thực thi: Chạy 10 tác vụ cập nhật vị trí đồng thời bằng Future.wait
      final futures = List.generate(count, (i) {
        return cardDataSource.updateCardPosition(
          'card-concurrent-$i',
          testColumnId3,
          9999.0 + i,
        );
      });

      await expectLater(Future.wait(futures), completes);

      // 3. Xác nhận: Kiểm tra toàn bộ 10 thẻ đã được chuyển sang cột 3 với vị trí mới
      final updatedCards = await cardDataSource.getCards(testBoardId);
      expect(updatedCards.length, equals(count));
      for (final card in updatedCards) {
        expect(card.columnId, equals(testColumnId3));
        expect(card.position, greaterThanOrEqualTo(9999.0));
      }
    });

    test('TC_CONCURRENCY_002: Tác vụ đồng thời kết hợp giữa saveCard và updateCardPosition', () async {
      // 1. Chuẩn bị: Tạo sẵn 5 thẻ
      final initialCards = List.generate(5, (i) {
        return CardModel(
          id: 'card-mix-$i',
          columnId: testColumnId1,
          boardId: testBoardId,
          title: 'Thẻ Ban Đầu $i',
          position: i * 10.0,
        );
      });
      await cardDataSource.saveCards(testBoardId, initialCards);

      // 2. Thực thi: Chạy đồng thời 5 tác vụ updateCardPosition và 5 tác vụ saveCard mới
      final updateFutures = List.generate(5, (i) {
        return cardDataSource.updateCardPosition(
          'card-mix-$i',
          testColumnId2,
          500.0 + i,
        );
      });

      final insertFutures = List.generate(5, (i) {
        return cardDataSource.saveCard(
          CardModel(
            id: 'card-mix-new-$i',
            columnId: testColumnId1,
            boardId: testBoardId,
            title: 'Thẻ Mới Thêm $i',
            position: 1000.0 + i,
          ),
        );
      });

      await expectLater(
        Future.wait([...updateFutures, ...insertFutures]),
        completes,
      );

      // 3. Xác nhận: Tổng số thẻ phải là 10
      final allCards = await cardDataSource.getCards(testBoardId);
      expect(allCards.length, equals(10));
    });

    test('TC_CONCURRENCY_003: 50 lần cập nhật vị trí liên tiếp cực nhanh mô phỏng kéo thẻ liên tục', () async {
      const cardId = 'card-rapid-drag';
      await cardDataSource.saveCard(
        const CardModel(
          id: cardId,
          columnId: testColumnId1,
          boardId: testBoardId,
          title: 'Thẻ Kéo Thả Liên Tục',
          position: 1000.0,
        ),
      );

      const iterations = 50;
      final stopwatch = Stopwatch()..start();
      for (var i = 1; i <= iterations; i++) {
        final targetCol = (i % 2 == 0) ? testColumnId2 : testColumnId1;
        await cardDataSource.updateCardPosition(cardId, targetCol, i * 100.0);
      }
      stopwatch.stop();

      final card = await cardDataSource.getCardById(cardId);
      expect(card, isNotNull);
      expect(card!.position, equals(5000.0));
      expect(card.columnId, equals(testColumnId2));
    });
  });
}

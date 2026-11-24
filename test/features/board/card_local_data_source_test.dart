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
  // Khởi tạo SQLite FFI engine cho môi trường kiểm thử headless
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late Database db;
  late CardLocalDataSource dataSource;
  late BoardLocalDataSource boardDataSource;

  const testBoardId = 'board-test-1';
  const testColumnId1 = 'col-todo';
  const testColumnId2 = 'col-done';

  setUp(() async {
    // Mở cơ sở dữ liệu in-memory độc lập cho từng ca kiểm thử
    db = await AppDatabase.instance.openAppDatabase(path: inMemoryDatabasePath);
    dataSource = CardLocalDataSource(database: db);
    boardDataSource = BoardLocalDataSource(database: db);

    // Tạo bảng Kanban cha để thỏa mãn ràng buộc khóa ngoại
    await boardDataSource.saveBoard(
      const BoardModel(
        id: testBoardId,
        title: 'Bảng Dự Án Mẫu',
        ownerId: 'user-owner',
      ),
    );
  });

  tearDown(() async {
    // Đóng kết nối và giải phóng bộ nhớ CSDL sau mỗi ca kiểm thử
    await AppDatabase.instance.close();
  });

  group('Kiểm thử Quản lý Cột Kanban (local_columns)', () {
    test('saveColumn, saveColumns và getColumns sắp xếp theo position tăng dần kèm cardsCount', () async {
      // 1. Chuẩn bị: Tạo 2 cột
      final col1 = const ColumnModel(
        id: testColumnId1,
        boardId: testBoardId,
        title: 'Cần Làm',
        position: 1000.0,
      );
      final col2 = const ColumnModel(
        id: testColumnId2,
        boardId: testBoardId,
        title: 'Hoàn Thành',
        position: 2000.0,
      );

      // 2. Thực thi: Lưu cột vào SQLite
      await dataSource.saveColumns(testBoardId, [col2, col1]);
      final retrievedColumns = await dataSource.getColumns(testBoardId);

      // 3. Kiểm chứng: Danh sách trả về đủ 2 cột và được sắp xếp theo position tăng dần
      expect(retrievedColumns.length, equals(2));
      expect(retrievedColumns[0].id, equals(testColumnId1));
      expect(retrievedColumns[0].title, equals('Cần Làm'));
      expect(retrievedColumns[0].cardsCount, equals(0));

      expect(retrievedColumns[1].id, equals(testColumnId2));
      expect(retrievedColumns[1].title, equals('Hoàn Thành'));
      expect(retrievedColumns[1].cardsCount, equals(0));
    });

    test(
      'getColumns tính toán chính xác cardsCount sau khi có thẻ thuộc cột',
      () async {
        // Tạo cột
        await dataSource.saveColumn(
          const ColumnModel(
            id: testColumnId1,
            boardId: testBoardId,
            title: 'Cần Làm',
            position: 1000.0,
          ),
        );

        // Thêm 2 thẻ vào cột
        await dataSource.saveCards(testBoardId, [
          const CardModel(
            id: 'card-1',
            columnId: testColumnId1,
            boardId: testBoardId,
            title: 'Thẻ 1',
            position: 100.0,
          ),
          const CardModel(
            id: 'card-2',
            columnId: testColumnId1,
            boardId: testBoardId,
            title: 'Thẻ 2',
            position: 200.0,
          ),
        ]);

        final columns = await dataSource.getColumns(testBoardId);
        expect(columns.length, equals(1));
        expect(columns.first.cardsCount, equals(2));
      },
    );

    test('Cập nhật cột bằng saveColumn không làm mất các thẻ thuộc cột (Upsert bảo toàn CASCADE)', () async {
      const colId = 'col-upsert-protect';
      await dataSource.saveColumn(
        const ColumnModel(
          id: colId,
          boardId: testBoardId,
          title: 'Cột Chưa Đổi Tên',
          position: 1000.0,
        ),
      );

      await dataSource.saveCard(
        const CardModel(
          id: 'card-safe-col',
          columnId: colId,
          boardId: testBoardId,
          title: 'Thẻ Được Bảo Vệ',
          position: 100.0,
        ),
      );

      // Cập nhật lại cột
      await dataSource.saveColumn(
        const ColumnModel(
          id: colId,
          boardId: testBoardId,
          title: 'Cột Đã Đổi Tên An Toàn',
          position: 1500.0,
        ),
      );

      // Kiểm chứng thẻ vẫn còn nguyên
      final card = await dataSource.getCardById('card-safe-col');
      expect(card, isNotNull);
      expect(card!.title, equals('Thẻ Được Bảo Vệ'));
    });

    test('deleteColumn xóa cột và cascade xóa thẻ thuộc cột', () async {
      await dataSource.saveColumn(
        const ColumnModel(
          id: testColumnId1,
          boardId: testBoardId,
          title: 'Cột Để Xóa',
          position: 1000.0,
        ),
      );

      await dataSource.saveCard(
        const CardModel(
          id: 'card-in-col',
          columnId: testColumnId1,
          boardId: testBoardId,
          title: 'Thẻ trong cột',
          position: 100.0,
        ),
      );

      expect((await dataSource.getColumns(testBoardId)).length, equals(1));
      expect(await dataSource.getCardById('card-in-col'), isNotNull);

      // Xóa cột
      await dataSource.deleteColumn(testColumnId1);

      // Cột và thẻ đều biến mất
      expect((await dataSource.getColumns(testBoardId)).length, equals(0));
      expect(await dataSource.getCardById('card-in-col'), isNull);
    });
  });

  group('Kiểm thử Quản lý Thẻ và Quan hệ con (local_cards, subtasks, labels, assignees)', () {
    setUp(() async {
      // Tạo trước cột để thẻ tham chiếu
      await dataSource.saveColumn(
        const ColumnModel(
          id: testColumnId1,
          boardId: testBoardId,
          title: 'Cần Làm',
          position: 1000.0,
        ),
      );
    });

    test('saveCard và getCardById nạp đầy đủ subtasks, labels, assignees và các biến đếm', () async {
      // 1. Chuẩn bị: Thẻ với subtasks, labels, assignees
      final card = CardModel(
        id: 'card-full-detail',
        columnId: testColumnId1,
        boardId: testBoardId,
        title: 'Viết báo cáo tuần',
        description: 'Mô tả chi tiết về tiến độ',
        position: 65536.0,
        startDate: DateTime.utc(2026, 10, 25, 8, 0, 0),
        dueDate: DateTime.utc(2026, 10, 30, 17, 0, 0),
        isCompleted: false,
        coverUrl: 'https://example.com/cover.png',
        createdBy: 'user-creator',
        subtasks: const [
          SubtaskModel(
            id: 'sub-1',
            cardId: 'card-full-detail',
            title: 'Thu thập số liệu',
            isCompleted: true,
            position: 10.0,
          ),
          SubtaskModel(
            id: 'sub-2',
            cardId: 'card-full-detail',
            title: 'Soạn thảo nội dung',
            isCompleted: false,
            position: 20.0,
          ),
        ],
        labels: const [
          LabelModel(
            id: 'label-frontend',
            boardId: testBoardId,
            name: 'Giao Diện',
            colorHex: '#3B82F6',
          ),
          LabelModel(
            id: 'label-urgent',
            boardId: testBoardId,
            name: 'Khẩn Cấp',
            colorHex: '#EF4444',
          ),
        ],
        assignees: const [
          {
            'id': 'user-assignee-1',
            'name': 'Lê Văn Phụ Trách',
            'avatar': 'https://example.com/assignee1.png',
            'email': 'assignee1@kanbanflow.vn',
          },
        ],
      );

      // 2. Thực thi: Lưu thẻ vào SQLite
      await dataSource.saveCard(card);
      final retrieved = await dataSource.getCardById('card-full-detail');

      // 3. Kiểm chứng: Thẻ và toàn bộ thực thể con
      expect(retrieved, isNotNull);
      expect(retrieved!.id, equals('card-full-detail'));
      expect(retrieved.title, equals('Viết báo cáo tuần'));
      expect(retrieved.description, equals('Mô tả chi tiết về tiến độ'));
      expect(retrieved.position, equals(65536.0));
      expect(retrieved.coverUrl, equals('https://example.com/cover.png'));
      expect(retrieved.startDate, equals(DateTime.utc(2026, 10, 25, 8, 0, 0)));
      expect(retrieved.dueDate, equals(DateTime.utc(2026, 10, 30, 17, 0, 0)));

      // Kiểm tra subtasks
      expect(retrieved.subtasks.length, equals(2));
      expect(retrieved.subtasksCount, equals(2));
      expect(retrieved.completedSubtasksCount, equals(1));
      expect(retrieved.subtasks[0].id, equals('sub-1'));
      expect(retrieved.subtasks[0].isCompleted, isTrue);
      expect(retrieved.subtasks[1].id, equals('sub-2'));
      expect(retrieved.subtasks[1].isCompleted, isFalse);

      // Kiểm tra labels
      expect(retrieved.labels.length, equals(2));
      expect(retrieved.labels.any((l) => l.name == 'Giao Diện'), isTrue);
      expect(retrieved.labels.any((l) => l.name == 'Khẩn Cấp'), isTrue);

      // Kiểm tra assignees
      expect(retrieved.assignees.length, equals(1));
      expect(retrieved.assignees.first['id'], equals('user-assignee-1'));
      expect(retrieved.assignees.first['name'], equals('Lê Văn Phụ Trách'));
      expect(
        retrieved.assignees.first['avatar'],
        equals('https://example.com/assignee1.png'),
      );
    });

    test(
      'getCards trả về danh sách thẻ sắp xếp theo position tăng dần',
      () async {
        final cardA = const CardModel(
          id: 'card-pos-300',
          columnId: testColumnId1,
          boardId: testBoardId,
          title: 'Thẻ vị trí 300',
          position: 300.0,
        );
        final cardB = const CardModel(
          id: 'card-pos-100',
          columnId: testColumnId1,
          boardId: testBoardId,
          title: 'Thẻ vị trí 100',
          position: 100.0,
        );
        final cardC = const CardModel(
          id: 'card-pos-200',
          columnId: testColumnId1,
          boardId: testBoardId,
          title: 'Thẻ vị trí 200',
          position: 200.0,
        );

        await dataSource.saveCards(testBoardId, [cardA, cardB, cardC]);

        final cards = await dataSource.getCards(testBoardId);
        expect(cards.length, equals(3));
        expect(cards[0].id, equals('card-pos-100'));
        expect(cards[1].id, equals('card-pos-200'));
        expect(cards[2].id, equals('card-pos-300'));
      },
    );

    test('saveCard cập nhật đồng bộ khi sửa danh sách subtasks', () async {
      final initialCard = CardModel(
        id: 'card-sync-subtasks',
        columnId: testColumnId1,
        boardId: testBoardId,
        title: 'Thẻ kiểm thử sửa subtask',
        position: 100.0,
        subtasks: const [
          SubtaskModel(
            id: 'sub-old-1',
            cardId: 'card-sync-subtasks',
            title: 'Nhiệm vụ con cũ 1',
            position: 1.0,
          ),
          SubtaskModel(
            id: 'sub-old-2',
            cardId: 'card-sync-subtasks',
            title: 'Nhiệm vụ con cũ 2',
            position: 2.0,
          ),
        ],
      );
      await dataSource.saveCard(initialCard);

      // Kiểm tra đã có 2 nhiệm vụ con
      var retrieved = await dataSource.getCardById('card-sync-subtasks');
      expect(retrieved!.subtasks.length, equals(2));

      // Cập nhật chỉ còn 1 nhiệm vụ con mới
      final updatedCard = initialCard.copyWith(
        subtasks: const [
          SubtaskModel(
            id: 'sub-new-1',
            cardId: 'card-sync-subtasks',
            title: 'Nhiệm vụ con mới hoàn toàn',
            position: 1.0,
          ),
        ],
      );
      await dataSource.saveCard(updatedCard);

      retrieved = await dataSource.getCardById('card-sync-subtasks');
      expect(retrieved!.subtasks.length, equals(1));
      expect(retrieved.subtasks.first.id, equals('sub-new-1'));
      expect(
        retrieved.subtasks.first.title,
        equals('Nhiệm vụ con mới hoàn toàn'),
      );
    });

    test('Cập nhật thẻ bằng saveCard bảo toàn bình luận và tệp đính kèm (Upsert bảo toàn CASCADE)', () async {
      const cardId = 'card-preserve-comments';
      final card = CardModel(
        id: cardId,
        columnId: testColumnId1,
        boardId: testBoardId,
        title: 'Thẻ Có Bình Luận Và Tệp',
        position: 100.0,
      );
      await dataSource.saveCard(card);

      // Thêm bình luận và tệp trực tiếp vào CSDL
      await db.insert(AppDatabase.tableComments, {
        'id': 'comm-safe-1',
        'card_id': cardId,
        'user_id': 'user-owner',
        'content': 'Bình luận quan trọng',
        'created_at': DateTime.now().toUtc().toIso8601String(),
      });

      await db.insert(AppDatabase.tableAttachments, {
        'id': 'att-safe-1',
        'card_id': cardId,
        'file_name': 'tailieu.pdf',
        'file_size': 1024,
        'file_type': 'application/pdf',
        'file_url': 'https://kanbanflow.vn/tailieu.pdf',
        'created_at': DateTime.now().toUtc().toIso8601String(),
      });

      // Cập nhật thẻ
      await dataSource.saveCard(card.copyWith(title: 'Thẻ Đã Sửa Tiêu Đề'));

      // Kiểm chứng bình luận và tệp đính kèm không bị xóa
      final comments = await db.query(
        AppDatabase.tableComments,
        where: 'card_id = ?',
        whereArgs: [cardId],
      );
      final attachments = await db.query(
        AppDatabase.tableAttachments,
        where: 'card_id = ?',
        whereArgs: [cardId],
      );

      expect(comments.length, equals(1));
      expect(attachments.length, equals(1));
    });
  });

  group('Kiểm thử Cập nhật vị trí thẻ tức thì (updateCardPosition)', () {
    setUp(() async {
      await dataSource.saveColumn(
        const ColumnModel(
          id: testColumnId1,
          boardId: testBoardId,
          title: 'Cột 1',
          position: 1000.0,
        ),
      );
      await dataSource.saveColumn(
        const ColumnModel(
          id: testColumnId2,
          boardId: testBoardId,
          title: 'Cột 2',
          position: 2000.0,
        ),
      );
      await dataSource.saveCard(
        const CardModel(
          id: 'card-move-test',
          columnId: testColumnId1,
          boardId: testBoardId,
          title: 'Thẻ di chuyển',
          position: 100.0,
        ),
      );
    });

    test(
      'updateCardPosition cập nhật tức thì column_id và position của thẻ',
      () async {
        // Thực thi: Di chuyển thẻ sang cột 2 ở vị trí 500.0
        await dataSource.updateCardPosition(
          'card-move-test',
          testColumnId2,
          500.0,
        );

        // Kiểm chứng: Giá trị mới đã được cập nhật ngay lập tức
        final updatedCard = await dataSource.getCardById('card-move-test');
        expect(updatedCard, isNotNull);
        expect(updatedCard!.columnId, equals(testColumnId2));
        expect(updatedCard.position, equals(500.0));
        expect(updatedCard.updatedAt, isNotNull);
      },
    );
  });

  group('Kiểm thử Xóa thẻ và Xóa lan truyền (deleteCard & CASCADE)', () {
    setUp(() async {
      await dataSource.saveColumn(
        const ColumnModel(
          id: testColumnId1,
          boardId: testBoardId,
          title: 'Cột Chính',
          position: 1000.0,
        ),
      );
    });

    test('deleteCard kích hoạt ON DELETE CASCADE tự động dọn sạch subtasks, labels, assignees và comments', () async {
      // 1. Chuẩn bị: Thẻ với đầy đủ quan hệ con
      final card = CardModel(
        id: 'card-cascade-test',
        columnId: testColumnId1,
        boardId: testBoardId,
        title: 'Thẻ Sắp Bị Xóa',
        position: 100.0,
        subtasks: const [
          SubtaskModel(
            id: 'sub-cas-1',
            cardId: 'card-cascade-test',
            title: 'Nhiệm vụ con 1',
            position: 1.0,
          ),
          SubtaskModel(
            id: 'sub-cas-2',
            cardId: 'card-cascade-test',
            title: 'Nhiệm vụ con 2',
            position: 2.0,
          ),
        ],
        labels: const [
          LabelModel(
            id: 'lbl-cas-1',
            boardId: testBoardId,
            name: 'Nhãn 1',
            colorHex: '#10B981',
          ),
        ],
        assignees: const [
          {
            'id': 'user-cas-1',
            'name': 'Người Dùng Lan Truyền',
            'email': 'cas@kanbanflow.vn',
          },
        ],
      );

      await dataSource.saveCard(card);

      // Thêm 1 bình luận trực tiếp vào local_comments
      await db.insert(AppDatabase.tableComments, {
        'id': 'comment-cas-1',
        'card_id': 'card-cascade-test',
        'user_id': 'user-cas-1',
        'content': 'Bình luận sắp bị xóa',
        'created_at': DateTime.now().toUtc().toIso8601String(),
      });

      // Xác minh dữ liệu đã tồn tại trong các bảng con
      expect(
        (await db.query(
          AppDatabase.tableSubtasks,
          where: 'card_id = ?',
          whereArgs: ['card-cascade-test'],
        )).length,
        equals(2),
      );
      expect(
        (await db.query(
          AppDatabase.tableCardLabels,
          where: 'card_id = ?',
          whereArgs: ['card-cascade-test'],
        )).length,
        equals(1),
      );
      expect(
        (await db.query(
          AppDatabase.tableCardAssignees,
          where: 'card_id = ?',
          whereArgs: ['card-cascade-test'],
        )).length,
        equals(1),
      );
      expect(
        (await db.query(
          AppDatabase.tableComments,
          where: 'card_id = ?',
          whereArgs: ['card-cascade-test'],
        )).length,
        equals(1),
      );

      // 2. Thực thi: Xóa thẻ
      await dataSource.deleteCard('card-cascade-test');

      // 3. Kiểm chứng: Thẻ và toàn bộ dữ liệu liên quan trong 4 bảng con đều bị dọn sạch
      expect(await dataSource.getCardById('card-cascade-test'), isNull);
      expect(
        (await db.query(
          AppDatabase.tableSubtasks,
          where: 'card_id = ?',
          whereArgs: ['card-cascade-test'],
        )).isEmpty,
        isTrue,
      );
      expect(
        (await db.query(
          AppDatabase.tableCardLabels,
          where: 'card_id = ?',
          whereArgs: ['card-cascade-test'],
        )).isEmpty,
        isTrue,
      );
      expect(
        (await db.query(
          AppDatabase.tableCardAssignees,
          where: 'card_id = ?',
          whereArgs: ['card-cascade-test'],
        )).isEmpty,
        isTrue,
      );
      expect(
        (await db.query(
          AppDatabase.tableComments,
          where: 'card_id = ?',
          whereArgs: ['card-cascade-test'],
        )).isEmpty,
        isTrue,
      );
    });
  });
}

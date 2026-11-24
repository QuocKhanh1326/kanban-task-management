import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:taks_management_kanban/core/database/app_database.dart';
import 'package:taks_management_kanban/features/board/data/datasources/board_local_data_source.dart';
import 'package:taks_management_kanban/features/board/data/datasources/card_local_data_source.dart';
import 'package:taks_management_kanban/features/board/data/models/board_member_model.dart';
import 'package:taks_management_kanban/features/board/data/models/board_model.dart';
import 'package:taks_management_kanban/features/board/data/models/card_model.dart';
import 'package:taks_management_kanban/features/board/data/models/column_model.dart';
import 'package:taks_management_kanban/features/board/data/models/label_model.dart';
import 'package:taks_management_kanban/features/board/data/models/subtask_model.dart';
import 'package:taks_management_kanban/features/comment/data/datasources/comment_local_data_source.dart';
import 'package:taks_management_kanban/features/comment/data/models/comment_model.dart';

void main() {
  // Khởi tạo SQLite FFI engine cho kiểm thử headless
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('Thử Thách Đối Kháng & Kiểm Thử Biên (Adversarial Suite) - Milestone 2', () {
    late Database db;
    late BoardLocalDataSource boardDataSource;
    late CardLocalDataSource cardDataSource;
    late CommentLocalDataSource commentDataSource;

    const String testBoardId = 'board-adversarial-m2';
    const String testColumnId1 = 'col-adv-todo';
    const String testColumnId2 = 'col-adv-doing';
    const String testColumnId3 = 'col-adv-done';

    setUp(() async {
      db = await AppDatabase.instance.openAppDatabase(
        path: inMemoryDatabasePath,
      );
      boardDataSource = BoardLocalDataSource(database: db);
      cardDataSource = CardLocalDataSource(database: db);
      commentDataSource = CommentLocalDataSource(database: db);

      // Khởi tạo Board cơ sở
      await boardDataSource.saveBoard(
        const BoardModel(
          id: testBoardId,
          title: 'Bảng Thử Nghiệm Đối Kháng',
          ownerId: 'owner-adv-user',
        ),
      );

      // Khởi tạo 3 cột Kanban cơ sở
      await cardDataSource.saveColumns(testBoardId, const [
        ColumnModel(
          id: testColumnId1,
          boardId: testBoardId,
          title: 'Cần Làm',
          position: 1000.0,
        ),
        ColumnModel(
          id: testColumnId2,
          boardId: testBoardId,
          title: 'Đang Thực Hiện',
          position: 2000.0,
        ),
        ColumnModel(
          id: testColumnId3,
          boardId: testBoardId,
          title: 'Đã Hoàn Thành',
          position: 3000.0,
        ),
      ]);
    });

    tearDown(() async {
      await AppDatabase.instance.close();
    });

    // =========================================================================
    // PHẦN 1: CardLocalDataSource - Stress Test Hydration & Boundary
    // =========================================================================
    group('CardLocalDataSource - Stress Test & Quan Hệ Lồng Nhau Phức Tạp', () {
      test('TC_ADV_M2_001: Thẻ có 50 subtasks, 10 labels, 10 assignees - Hydration chính xác, đúng thứ tự và hiệu năng cao', () async {
        // 1. Arrange: Chuẩn bị 50 subtasks với position ngẫu nhiên/xen kẽ
        final List<SubtaskModel> subtasks = List.generate(50, (index) {
          final isCompleted = index % 3 == 0; // 17 completed
          return SubtaskModel(
            id: 'sub-adv-$index',
            cardId: 'card-heavy-1',
            title:
                'Nhiệm vụ con thử nghiệm số $index với nội dung tiếng Việt có dấu',
            isCompleted: isCompleted,
            position:
                (50 - index) *
                10.0, // position nghịch đảo để kiểm tra sắp xếp ASC
          );
        });

        // Chuẩn bị 10 nhãn phân loại
        final List<LabelModel> labels = List.generate(10, (index) {
          return LabelModel(
            id: 'lbl-adv-$index',
            boardId: testBoardId,
            name: 'Nhãn phân loại mức độ $index',
            colorHex: '#${(100000 + index * 8888).toRadixString(16)}',
          );
        });

        // Chuẩn bị 10 người phụ trách chưa có trong local_profiles
        final List<Map<String, dynamic>> assignees = List.generate(10, (index) {
          return {
            'id': 'user-assignee-adv-$index',
            'full_name': 'Kỹ Sư Phụ Trách Số $index',
            'email': 'engineer_$index@kanbanflow.vn',
            'avatar_url': 'https://kanbanflow.vn/avatars/user_$index.png',
          };
        });

        final card = CardModel(
          id: 'card-heavy-1',
          columnId: testColumnId1,
          boardId: testBoardId,
          title: 'Thẻ Công Việc Cực Lớn Với Hàng Loạt Quan Hệ Con',
          description:
              'Mô tả chi tiết thẻ kiểm thử tải nặng với cấu trúc quan hệ sâu',
          position: 100.0,
          subtasks: subtasks,
          labels: labels,
          assignees: assignees,
        );

        // 2. Act: Lưu thẻ vào SQLite và đo thời gian thực thi
        final stopwatchSave = Stopwatch()..start();
        await cardDataSource.saveCard(card);
        stopwatchSave.stop();

        // Đo thời gian đọc và hydration
        final stopwatchHydrate = Stopwatch()..start();
        final retrievedCard = await cardDataSource.getCardById('card-heavy-1');
        stopwatchHydrate.stop();

        // 3. Assert: Kiểm tra tính toàn vẹn và chính xác 100%
        expect(retrievedCard, isNotNull);
        expect(retrievedCard!.id, equals('card-heavy-1'));
        expect(retrievedCard.subtasksCount, equals(50));
        expect(retrievedCard.completedSubtasksCount, equals(17));
        expect(retrievedCard.subtasks.length, equals(50));
        expect(retrievedCard.labels.length, equals(10));
        expect(retrievedCard.assignees.length, equals(10));

        // Kiểm tra thứ tự sắp xếp subtasks: position tăng dần (ASC)
        for (int i = 0; i < retrievedCard.subtasks.length - 1; i++) {
          expect(
            retrievedCard.subtasks[i].position <=
                retrievedCard.subtasks[i + 1].position,
            isTrue,
            reason: 'Subtasks phải được sắp xếp theo position ASC',
          );
        }

        // Kiểm tra thông tin profile của assignee được nạp đầy đủ qua JOIN
        final firstAssignee = retrievedCard.assignees.firstWhere(
          (a) => a['id'] == 'user-assignee-adv-0',
        );
        expect(firstAssignee['name'], equals('Kỹ Sư Phụ Trách Số 0'));
        expect(
          firstAssignee['avatar'],
          equals('https://kanbanflow.vn/avatars/user_0.png'),
        );

        // Kiểm tra hiệu năng: Thao tác nạp và lưu dữ liệu thẻ phức tạp < 500ms
        expect(stopwatchSave.elapsedMilliseconds, lessThan(500));
        expect(stopwatchHydrate.elapsedMilliseconds, lessThan(200));
      });

      test('TC_ADV_M2_002: Hydration hàng loạt 10 thẻ với số lượng quan hệ khác nhau - Không rò rỉ dữ liệu chéo giữa các thẻ', () async {
        // 1. Arrange: Tạo 10 thẻ
        // Thẻ lẻ có subtasks, thẻ chẵn không có; mỗi thẻ có nhãn và assignee riêng
        final List<CardModel> batchCards = [];
        for (int i = 0; i < 10; i++) {
          final cardId = 'card-batch-$i';
          final cardSubtasks = (i % 2 == 1)
              ? List.generate(
                  5,
                  (sIdx) => SubtaskModel(
                    id: 'sub-$cardId-$sIdx',
                    cardId: cardId,
                    title: 'Nhiệm vụ $sIdx của thẻ $i',
                    position: (sIdx + 1) * 100.0,
                  ),
                )
              : <SubtaskModel>[];

          final cardLabels = [
            LabelModel(
              id: 'lbl-batch-$i',
              boardId: testBoardId,
              name: 'Nhãn Thẻ $i',
              colorHex: '#6366F1',
            ),
          ];

          final cardAssignees = [
            {
              'id': 'user-batch-$i',
              'name': 'Thành Viên $i',
              'email': 'user$i@kanbanflow.vn',
            },
          ];

          batchCards.add(
            CardModel(
              id: cardId,
              columnId: (i < 5) ? testColumnId1 : testColumnId2,
              boardId: testBoardId,
              title: 'Thẻ Hàng Loạt $i',
              position: (i + 1) * 100.0,
              subtasks: cardSubtasks,
              labels: cardLabels,
              assignees: cardAssignees,
            ),
          );
        }

        // 2. Act: Lưu hàng loạt 10 thẻ trong 1 transaction
        await cardDataSource.saveCards(testBoardId, batchCards);
        final loadedCards = await cardDataSource.getCards(testBoardId);

        // 3. Assert: 10 thẻ được nạp đầy đủ và chính xác không bị trộn lẫn
        expect(loadedCards.length, equals(10));
        for (int i = 0; i < 10; i++) {
          final loaded = loadedCards.firstWhere((c) => c.id == 'card-batch-$i');
          if (i % 2 == 1) {
            expect(loaded.subtasks.length, equals(5));
            expect(
              loaded.subtasks.every((s) => s.cardId == 'card-batch-$i'),
              isTrue,
            );
          } else {
            expect(loaded.subtasks, isEmpty);
          }
          expect(loaded.labels.length, equals(1));
          expect(loaded.labels.first.id, equals('lbl-batch-$i'));
          expect(loaded.assignees.length, equals(1));
          expect(loaded.assignees.first['id'], equals('user-batch-$i'));
        }
      });

      test('TC_ADV_M2_003: updateCardPosition cập nhật tức thì column_id, position và tự động đồng bộ cardsCount của cả 2 cột', () async {
        // 1. Arrange: Tạo 2 thẻ tại Cột 1
        await cardDataSource.saveCards(testBoardId, const [
          CardModel(
            id: 'card-move-1',
            columnId: testColumnId1,
            boardId: testBoardId,
            title: 'Thẻ Di Chuyển 1',
            position: 1000.0,
          ),
          CardModel(
            id: 'card-move-2',
            columnId: testColumnId1,
            boardId: testBoardId,
            title: 'Thẻ Di Chuyển 2',
            position: 2000.0,
          ),
        ]);

        // Kiểm tra cardsCount ban đầu
        var columns = await cardDataSource.getColumns(testBoardId);
        expect(
          columns.firstWhere((c) => c.id == testColumnId1).cardsCount,
          equals(2),
        );
        expect(
          columns.firstWhere((c) => c.id == testColumnId2).cardsCount,
          equals(0),
        );

        // 2. Act: Kéo thẻ 1 từ Cột 1 sang Cột 2 tại vị trí 1500.0
        await cardDataSource.updateCardPosition(
          'card-move-1',
          testColumnId2,
          1500.0,
        );

        // 3. Assert: Thẻ 1 lập tức chuyển sang Cột 2 với vị trí mới
        final movedCard = await cardDataSource.getCardById('card-move-1');
        expect(movedCard, isNotNull);
        expect(movedCard!.columnId, equals(testColumnId2));
        expect(movedCard.position, equals(1500.0));
        expect(movedCard.updatedAt, isNotNull);

        // Kiểm tra cardsCount của cả 2 cột phản ánh ngay lập tức (1 thẻ ở Cột 1, 1 thẻ ở Cột 2)
        columns = await cardDataSource.getColumns(testBoardId);
        expect(
          columns.firstWhere((c) => c.id == testColumnId1).cardsCount,
          equals(1),
        );
        expect(
          columns.firstWhere((c) => c.id == testColumnId2).cardsCount,
          equals(1),
        );
      });

      test('TC_ADV_M2_004: Di chuyển thẻ sang column_id không tồn tại - Ném ngoại lệ vi phạm khóa ngoại SQLite', () async {
        // 1. Arrange: Tạo thẻ
        await cardDataSource.saveCard(
          const CardModel(
            id: 'card-fk-violation',
            columnId: testColumnId1,
            boardId: testBoardId,
            title: 'Thẻ Thử Nghiệm Vi Phạm Khóa Ngoại',
            position: 1000.0,
          ),
        );

        // 2. Act & Assert: Di chuyển thẻ vào cột 'col-ghost-does-not-exist' phải bị SQLite chặn bởi FOREIGN KEY
        expect(
          () async => await cardDataSource.updateCardPosition(
            'card-fk-violation',
            'col-ghost-does-not-exist',
            500.0,
          ),
          throwsA(isA<DatabaseException>()),
        );
      });

      test('TC_ADV_M2_005: Xóa thẻ kích hoạt CASCADE xóa sạch subtasks, card_labels, card_assignees, comments, attachments nhưng giữ nguyên local_labels và local_profiles', () async {
        // 1. Arrange: Chuẩn bị thẻ có đầy đủ liên kết
        const cardId = 'card-cascade-full';
        final card = CardModel(
          id: cardId,
          columnId: testColumnId1,
          boardId: testBoardId,
          title: 'Thẻ Chuẩn Bị Xóa Hoàn Toàn',
          position: 1000.0,
          subtasks: const [
            SubtaskModel(
              id: 'sub-cas-full-1',
              cardId: cardId,
              title: 'Nhiệm vụ con cần xóa',
              position: 1.0,
            ),
          ],
          labels: const [
            LabelModel(
              id: 'lbl-cas-preserve',
              boardId: testBoardId,
              name: 'Nhãn Cần Bảo Toàn',
              colorHex: '#10B981',
            ),
          ],
          assignees: const [
            {
              'id': 'user-cas-preserve',
              'name': 'Người Dùng Bảo Toàn',
              'email': 'preserve@kanbanflow.vn',
            },
          ],
        );
        await cardDataSource.saveCard(card);

        // Thêm trực tiếp 1 comment và 1 attachment vào CSDL
        await db.insert(AppDatabase.tableComments, {
          'id': 'comm-cas-1',
          'card_id': cardId,
          'user_id': 'user-cas-preserve',
          'content': 'Nội dung bình luận sẽ bị cascade xóa',
          'created_at': DateTime.now().toUtc().toIso8601String(),
        });
        await db.insert(AppDatabase.tableAttachments, {
          'id': 'att-cas-1',
          'card_id': cardId,
          'file_name': 'tailieu.pdf',
          'file_size': 1024,
          'file_type': 'application/pdf',
          'file_url': 'https://kanbanflow.vn/files/tailieu.pdf',
          'created_at': DateTime.now().toUtc().toIso8601String(),
        });

        // Xác nhận dữ liệu ban đầu tồn tại ở tất cả các bảng
        expect(
          (await db.query(
            AppDatabase.tableCards,
            where: 'id = ?',
            whereArgs: [cardId],
          )).length,
          equals(1),
        );
        expect(
          (await db.query(
            AppDatabase.tableSubtasks,
            where: 'card_id = ?',
            whereArgs: [cardId],
          )).length,
          equals(1),
        );
        expect(
          (await db.query(
            AppDatabase.tableCardLabels,
            where: 'card_id = ?',
            whereArgs: [cardId],
          )).length,
          equals(1),
        );
        expect(
          (await db.query(
            AppDatabase.tableCardAssignees,
            where: 'card_id = ?',
            whereArgs: [cardId],
          )).length,
          equals(1),
        );
        expect(
          (await db.query(
            AppDatabase.tableComments,
            where: 'card_id = ?',
            whereArgs: [cardId],
          )).length,
          equals(1),
        );
        expect(
          (await db.query(
            AppDatabase.tableAttachments,
            where: 'card_id = ?',
            whereArgs: [cardId],
          )).length,
          equals(1),
        );
        expect(
          (await db.query(
            AppDatabase.tableLabels,
            where: 'id = ?',
            whereArgs: ['lbl-cas-preserve'],
          )).length,
          equals(1),
        );
        expect(
          (await db.query(
            AppDatabase.tableProfiles,
            where: 'id = ?',
            whereArgs: ['user-cas-preserve'],
          )).length,
          equals(1),
        );

        // 2. Act: Xóa thẻ
        await cardDataSource.deleteCard(cardId);

        // 3. Assert: Thẻ và toàn bộ thực thể con bị xóa sạch
        expect(await cardDataSource.getCardById(cardId), isNull);
        expect(
          (await db.query(
            AppDatabase.tableSubtasks,
            where: 'card_id = ?',
            whereArgs: [cardId],
          )),
          isEmpty,
        );
        expect(
          (await db.query(
            AppDatabase.tableCardLabels,
            where: 'card_id = ?',
            whereArgs: [cardId],
          )),
          isEmpty,
        );
        expect(
          (await db.query(
            AppDatabase.tableCardAssignees,
            where: 'card_id = ?',
            whereArgs: [cardId],
          )),
          isEmpty,
        );
        expect(
          (await db.query(
            AppDatabase.tableComments,
            where: 'card_id = ?',
            whereArgs: [cardId],
          )),
          isEmpty,
        );
        expect(
          (await db.query(
            AppDatabase.tableAttachments,
            where: 'card_id = ?',
            whereArgs: [cardId],
          )),
          isEmpty,
        );

        // Nhưng Nhãn phân loại và Hồ sơ người dùng thuộc Board/Hệ thống vẫn được bảo toàn nguyên vẹn
        expect(
          (await db.query(
            AppDatabase.tableLabels,
            where: 'id = ?',
            whereArgs: ['lbl-cas-preserve'],
          )).length,
          equals(1),
        );
        expect(
          (await db.query(
            AppDatabase.tableProfiles,
            where: 'id = ?',
            whereArgs: ['user-cas-preserve'],
          )).length,
          equals(1),
        );
      });
    });

    // =========================================================================
    // PHẦN 2: BoardLocalDataSource - Foreign Key & Cascade Deletion
    // =========================================================================
    group('BoardLocalDataSource - Ràng Buộc Khóa Ngoại & Xóa Phân Cấp', () {
      test('TC_ADV_M2_006: Thêm thành viên với profile chưa từng có trong local_profiles - Tự động tạo hồ sơ, không lỗi khóa ngoại', () async {
        // 1. Arrange: Chuẩn bị 3 thành viên: 1 người chưa có profile, 1 người đã có profile đầy đủ
        const String existingUserId = 'user-pre-existing';
        await db.insert(AppDatabase.tableProfiles, {
          'id': existingUserId,
          'full_name': 'Hồ Sơ Đã Có Từ Trước',
          'email': 'existing@kanbanflow.vn',
          'avatar_url': 'https://kanbanflow.vn/old.png',
          'bio': 'Lập trình viên kỳ cựu',
          'updated_at': DateTime.utc(2026, 1, 1).toIso8601String(),
        });

        final members = [
          BoardMemberModel(
            id: 'bm-adv-new',
            boardId: testBoardId,
            userId: 'user-brand-new-999',
            role: 'MEMBER',
            fullName: 'Thành Viên Mới Tinh',
            email: 'newbie@kanbanflow.vn',
            avatarUrl: 'https://kanbanflow.vn/newbie.png',
          ),
          BoardMemberModel(
            id: 'bm-adv-existing',
            boardId: testBoardId,
            userId: existingUserId,
            role: 'ADMIN',
            fullName: 'Hồ Sơ Đã Có Từ Trước',
            email: 'existing@kanbanflow.vn',
          ),
        ];

        // 2. Act: Lưu danh sách thành viên vào bảng
        await boardDataSource.saveMembers(testBoardId, members);
        final retrievedMembers = await boardDataSource.getMembers(testBoardId);

        // 3. Assert: Cả 2 thành viên đều được lưu thành công và nạp thông tin chính xác
        expect(retrievedMembers.length, equals(2));

        final newMember = retrievedMembers.firstWhere(
          (m) => m.userId == 'user-brand-new-999',
        );
        expect(newMember.fullName, equals('Thành Viên Mới Tinh'));
        expect(newMember.email, equals('newbie@kanbanflow.vn'));

        // Hồ sơ người dùng cũ không bị ghi đè mất trường 'bio' nhờ ConflictAlgorithm.ignore
        final profileRows = await db.query(
          AppDatabase.tableProfiles,
          where: 'id = ?',
          whereArgs: [existingUserId],
        );
        expect(profileRows.first['bio'], equals('Lập trình viên kỳ cựu'));
      });

      test('TC_ADV_M2_007: Xóa toàn bộ Board kích hoạt CASCADE xóa sạch columns, cards, labels, subtasks, members, comments, attachments', () async {
        // 1. Arrange: Dựng một cây thực thể phân cấp hoàn chỉnh dưới testBoardId
        // Cột -> Thẻ -> Subtasks, Labels, Assignees, Comments, Attachments
        await cardDataSource.saveCard(
          CardModel(
            id: 'card-tree-root',
            columnId: testColumnId1,
            boardId: testBoardId,
            title: 'Thẻ Gốc Cây Phân Cấp',
            position: 1000.0,
            subtasks: const [
              SubtaskModel(
                id: 'sub-tree-1',
                cardId: 'card-tree-root',
                title: 'Subtask Trong Cây',
                position: 1.0,
              ),
            ],
            labels: const [
              LabelModel(
                id: 'lbl-tree-1',
                boardId: testBoardId,
                name: 'Nhãn Cây Phân Cấp',
                colorHex: '#3B82F6',
              ),
            ],
            assignees: const [
              {
                'id': 'user-tree-1',
                'name': 'User Cây Phân Cấp',
                'email': 'tree@kanbanflow.vn',
              },
            ],
          ),
        );

        await boardDataSource.saveMembers(testBoardId, [
          BoardMemberModel(
            id: 'bm-tree-1',
            boardId: testBoardId,
            userId: 'user-tree-1',
            role: 'MEMBER',
          ),
        ]);

        await db.insert(AppDatabase.tableComments, {
          'id': 'comm-tree-1',
          'card_id': 'card-tree-root',
          'user_id': 'user-tree-1',
          'content': 'Bình luận trong cây phân cấp',
          'created_at': DateTime.now().toUtc().toIso8601String(),
        });

        // Xác nhận trước khi xóa, mọi bảng đều có dữ liệu
        expect(
          (await db.query(
            AppDatabase.tableBoards,
            where: 'id = ?',
            whereArgs: [testBoardId],
          )).length,
          equals(1),
        );
        expect(
          (await db.query(
            AppDatabase.tableColumns,
            where: 'board_id = ?',
            whereArgs: [testBoardId],
          )).length,
          equals(3),
        );
        expect(
          (await db.query(
            AppDatabase.tableCards,
            where: 'board_id = ?',
            whereArgs: [testBoardId],
          )).length,
          equals(1),
        );
        expect(
          (await db.query(
            AppDatabase.tableLabels,
            where: 'board_id = ?',
            whereArgs: [testBoardId],
          )).length,
          equals(1),
        );
        expect(
          (await db.query(
            AppDatabase.tableBoardMembers,
            where: 'board_id = ?',
            whereArgs: [testBoardId],
          )).length,
          equals(1),
        );
        expect(
          (await db.query(
            AppDatabase.tableSubtasks,
            where: 'card_id = ?',
            whereArgs: ['card-tree-root'],
          )).length,
          equals(1),
        );
        expect(
          (await db.query(
            AppDatabase.tableCardLabels,
            where: 'card_id = ?',
            whereArgs: ['card-tree-root'],
          )).length,
          equals(1),
        );
        expect(
          (await db.query(
            AppDatabase.tableCardAssignees,
            where: 'card_id = ?',
            whereArgs: ['card-tree-root'],
          )).length,
          equals(1),
        );
        expect(
          (await db.query(
            AppDatabase.tableComments,
            where: 'card_id = ?',
            whereArgs: ['card-tree-root'],
          )).length,
          equals(1),
        );

        // 2. Act: Xóa Board
        await boardDataSource.deleteBoard(testBoardId);

        // 3. Assert: Toàn bộ 9 bảng thuộc phân cấp của Board bị dọn sạch 100%
        expect(await boardDataSource.getBoardById(testBoardId), isNull);
        expect(
          (await db.query(
            AppDatabase.tableColumns,
            where: 'board_id = ?',
            whereArgs: [testBoardId],
          )),
          isEmpty,
        );
        expect(
          (await db.query(
            AppDatabase.tableCards,
            where: 'board_id = ?',
            whereArgs: [testBoardId],
          )),
          isEmpty,
        );
        expect(
          (await db.query(
            AppDatabase.tableLabels,
            where: 'board_id = ?',
            whereArgs: [testBoardId],
          )),
          isEmpty,
        );
        expect(
          (await db.query(
            AppDatabase.tableBoardMembers,
            where: 'board_id = ?',
            whereArgs: [testBoardId],
          )),
          isEmpty,
        );
        expect(
          (await db.query(
            AppDatabase.tableSubtasks,
            where: 'card_id = ?',
            whereArgs: ['card-tree-root'],
          )),
          isEmpty,
        );
        expect(
          (await db.query(
            AppDatabase.tableCardLabels,
            where: 'card_id = ?',
            whereArgs: ['card-tree-root'],
          )),
          isEmpty,
        );
        expect(
          (await db.query(
            AppDatabase.tableCardAssignees,
            where: 'card_id = ?',
            whereArgs: ['card-tree-root'],
          )),
          isEmpty,
        );
        expect(
          (await db.query(
            AppDatabase.tableComments,
            where: 'card_id = ?',
            whereArgs: ['card-tree-root'],
          )),
          isEmpty,
        );

        // Hồ sơ người dùng (local_profiles) không thuộc Board nên được giữ an toàn
        expect(
          (await db.query(
            AppDatabase.tableProfiles,
            where: 'id = ?',
            whereArgs: ['user-tree-1'],
          )).length,
          equals(1),
        );
      });

      test('TC_ADV_M2_008: Xóa Cột (deleteColumn) tự động xóa toàn bộ các thẻ thuộc cột đó và các thực thể con', () async {
        // 1. Arrange: Tạo 2 thẻ trong Cột 1 và 1 thẻ trong Cột 2
        await cardDataSource.saveCard(
          const CardModel(
            id: 'card-col-del-1',
            columnId: testColumnId1,
            boardId: testBoardId,
            title: 'Thẻ Thuộc Cột 1',
            position: 1000.0,
            subtasks: [
              SubtaskModel(
                id: 'sub-col-del-1',
                cardId: 'card-col-del-1',
                title: 'Subtask của Thẻ 1',
                position: 1.0,
              ),
            ],
          ),
        );
        await cardDataSource.saveCard(
          const CardModel(
            id: 'card-col-del-2',
            columnId: testColumnId2,
            boardId: testBoardId,
            title: 'Thẻ Thuộc Cột 2 (Giữ Lại)',
            position: 1000.0,
          ),
        );

        // 2. Act: Xóa Cột 1
        await cardDataSource.deleteColumn(testColumnId1);

        // 3. Assert: Cột 1 và Thẻ 1 (kèm subtask) bị xóa sạch; Thẻ 2 thuộc Cột 2 vẫn nguyên vẹn
        final remainingColumns = await cardDataSource.getColumns(testBoardId);
        expect(remainingColumns.any((c) => c.id == testColumnId1), isFalse);
        expect(await cardDataSource.getCardById('card-col-del-1'), isNull);
        expect(
          (await db.query(
            AppDatabase.tableSubtasks,
            where: 'id = ?',
            whereArgs: ['sub-col-del-1'],
          )),
          isEmpty,
        );

        // Thẻ ở Cột 2 vẫn còn
        expect(await cardDataSource.getCardById('card-col-del-2'), isNotNull);
      });
    });

    // =========================================================================
    // PHẦN 3: CommentLocalDataSource - Unicode Cực Dài & Chuỗi Nhạy Cảm
    // =========================================================================
    group('CommentLocalDataSource - Nội Dung Unicode Dài & Chuỗi Nhạy Cảm', () {
      test('TC_ADV_M2_009: Thêm và đọc bình luận với nội dung Unicode cực dài (10.000 ký tự tiếng Việt có dấu, ký tự thoát, SQL Injection)', () async {
        // 1. Arrange: Tạo thẻ làm cha cho bình luận
        const cardId = 'card-comment-adv';
        await cardDataSource.saveCard(
          const CardModel(
            id: cardId,
            columnId: testColumnId1,
            boardId: testBoardId,
            title: 'Thẻ Thảo Luận Unicode',
            position: 1000.0,
          ),
        );

        // Chuỗi Unicode tiếng Việt có dấu cực dài kết hợp ký tự đặc biệt, dấu nháy đơn, nháy kép, và payload SQL Injection
        final buffer = StringBuffer();
        buffer.write('Bình luận bắt đầu: ');
        buffer.write(
          "Học tiếng Việt: 'Ăn quả nhớ kẻ trồng cây', \"Uống nước nhớ nguồn\". ",
        );
        buffer.write(
          "Payload kiểm thử bảo mật: '; DROP TABLE local_comments; -- ' OR '1'='1'. ",
        );
        while (buffer.length < 10000) {
          buffer.write(
            'Đoạn văn bản kiểm thử độ dài cực đại của bình luận offline trên CSDL SQLite cục bộ. ',
          );
        }
        final longContent = buffer.toString();

        final comment = CommentModel(
          id: 'comm-unicode-long',
          cardId: cardId,
          userId: 'user-writer-1',
          content: longContent,
          createdAt: DateTime.utc(2026, 10, 25, 9, 30, 0),
          userName: 'Tác Giả Nguyễn Văn Bình Luận',
          userAvatar: 'https://kanbanflow.vn/avatar.png',
          userEmail: 'writer@kanbanflow.vn',
        );

        // 2. Act: Lưu bình luận vào SQLite
        await commentDataSource.saveComment(comment);
        final comments = await commentDataSource.getComments(cardId);

        // 3. Assert: Dữ liệu được đọc ra khớp 100% từng ký tự, không bị cắt xén (truncate) hay hỏng bảng
        expect(comments.length, equals(1));
        final loadedComment = comments.first;
        expect(loadedComment.id, equals('comm-unicode-long'));
        expect(loadedComment.content.length, equals(longContent.length));
        expect(loadedComment.content, equals(longContent));
        expect(loadedComment.userName, equals('Tác Giả Nguyễn Văn Bình Luận'));

        // Xác nhận bảng local_comments không bị phá hoại bởi SQL Injection payload
        final tableCheck = await db.rawQuery(
          "SELECT name FROM sqlite_master WHERE type='table' AND name='local_comments'",
        );
        expect(tableCheck.length, equals(1));
      });

      test('TC_ADV_M2_010: Cập nhật thẻ thay đổi hoàn toàn danh sách subtasks, labels, assignees - Không để lại bản ghi mồ côi', () async {
        // 1. Arrange: Tạo thẻ ban đầu với subtask-1, label-1, assignee-1
        const cardId = 'card-diff-test';
        final initialCard = CardModel(
          id: cardId,
          columnId: testColumnId1,
          boardId: testBoardId,
          title: 'Thẻ Ban Đầu',
          position: 1000.0,
          subtasks: const [
            SubtaskModel(
              id: 'sub-old-1',
              cardId: cardId,
              title: 'Nhiệm vụ cũ',
              position: 10.0,
            ),
          ],
          labels: const [
            LabelModel(
              id: 'lbl-old-1',
              boardId: testBoardId,
              name: 'Nhãn Cũ',
              colorHex: '#111111',
            ),
          ],
          assignees: const [
            {
              'id': 'user-old-1',
              'name': 'User Cũ',
              'email': 'old@kanbanflow.vn',
            },
          ],
        );
        await cardDataSource.saveCard(initialCard);

        // 2. Act: Cập nhật thẻ: xóa hết cái cũ, thay bằng subtask-new-1, label-new-1, assignee-new-1
        final updatedCard = initialCard.copyWith(
          title: 'Thẻ Sau Khi Cập Nhật Toàn Diện',
          subtasks: const [
            SubtaskModel(
              id: 'sub-new-1',
              cardId: cardId,
              title: 'Nhiệm vụ mới',
              position: 20.0,
            ),
          ],
          labels: const [
            LabelModel(
              id: 'lbl-new-1',
              boardId: testBoardId,
              name: 'Nhãn Mới',
              colorHex: '#999999',
            ),
          ],
          assignees: const [
            {
              'id': 'user-new-1',
              'name': 'User Mới',
              'email': 'new@kanbanflow.vn',
            },
          ],
        );
        await cardDataSource.saveCard(updatedCard);

        // 3. Assert: Kiểm tra CSDL không còn liên kết cũ của thẻ này
        final retrieved = await cardDataSource.getCardById(cardId);
        expect(retrieved, isNotNull);
        expect(retrieved!.subtasks.length, equals(1));
        expect(retrieved.subtasks.first.id, equals('sub-new-1'));

        expect(retrieved.labels.length, equals(1));
        expect(retrieved.labels.first.id, equals('lbl-new-1'));

        expect(retrieved.assignees.length, equals(1));
        expect(retrieved.assignees.first['id'], equals('user-new-1'));

        // Xác nhận bản ghi cũ không còn liên kết với cardId trong các bảng liên kết
        final oldSubtasks = await db.query(
          AppDatabase.tableSubtasks,
          where: 'id = ?',
          whereArgs: ['sub-old-1'],
        );
        expect(oldSubtasks, isEmpty);

        final oldCardLabels = await db.query(
          AppDatabase.tableCardLabels,
          where: 'card_id = ? AND label_id = ?',
          whereArgs: [cardId, 'lbl-old-1'],
        );
        expect(oldCardLabels, isEmpty);

        final oldCardAssignees = await db.query(
          AppDatabase.tableCardAssignees,
          where: 'card_id = ? AND user_id = ?',
          whereArgs: [cardId, 'user-old-1'],
        );
        expect(oldCardAssignees, isEmpty);
      });

      test('TC_ADV_M2_011: Vị trí thẻ và subtask với giá trị biên cực đoan (âm, 0, số thực siêu nhỏ, số cực lớn)', () async {
        // 1. Arrange: Tạo các thẻ với position: -999999.5, 0.0, 0.0000001, 1000000000.0
        final cards = [
          const CardModel(
            id: 'c-pos-huge',
            columnId: testColumnId1,
            boardId: testBoardId,
            title: 'Thẻ Cực Lớn',
            position: 1000000000.0,
          ),
          const CardModel(
            id: 'c-pos-neg',
            columnId: testColumnId1,
            boardId: testBoardId,
            title: 'Thẻ Số Âm',
            position: -999999.5,
          ),
          const CardModel(
            id: 'c-pos-zero',
            columnId: testColumnId1,
            boardId: testBoardId,
            title: 'Thẻ Vị Trí 0',
            position: 0.0,
          ),
          const CardModel(
            id: 'c-pos-micro',
            columnId: testColumnId1,
            boardId: testBoardId,
            title: 'Thẻ Siêu Nhỏ',
            position: 0.0000001,
          ),
        ];

        // 2. Act: Lưu danh sách
        await cardDataSource.saveCards(testBoardId, cards);
        final loadedCards = await cardDataSource.getCards(testBoardId);

        // 3. Assert: Sắp xếp position tăng dần chính xác
        expect(loadedCards.length, equals(4));
        expect(loadedCards[0].id, equals('c-pos-neg'));
        expect(loadedCards[1].id, equals('c-pos-zero'));
        expect(loadedCards[2].id, equals('c-pos-micro'));
        expect(loadedCards[3].id, equals('c-pos-huge'));
      });

      test('TC_ADV_M2_BUG_001: Hai thẻ dùng chung một nhãn - Khi lưu thẻ 2, nhãn của thẻ 1 bị xóa sạch do ConflictAlgorithm.replace trên local_labels', () async {
        // 1. Arrange: Tạo 1 nhãn dùng chung
        final sharedLabel = LabelModel(
          id: 'lbl-shared-tag',
          boardId: testBoardId,
          name: 'Tính Năng Mới',
          colorHex: '#3B82F6',
        );

        final card1 = CardModel(
          id: 'card-shared-1',
          columnId: testColumnId1,
          boardId: testBoardId,
          title: 'Thẻ Thứ Nhất Dùng Nhãn Chung',
          position: 1000.0,
          labels: [sharedLabel],
        );

        final card2 = CardModel(
          id: 'card-shared-2',
          columnId: testColumnId1,
          boardId: testBoardId,
          title: 'Thẻ Thứ Hai Dùng Nhãn Chung',
          position: 2000.0,
          labels: [sharedLabel],
        );

        // 2. Act: Lưu thẻ 1 trước
        await cardDataSource.saveCard(card1);
        var retrievedCard1 = await cardDataSource.getCardById('card-shared-1');
        expect(
          retrievedCard1!.labels.length,
          equals(1),
          reason: 'Thẻ 1 phải có 1 nhãn sau khi lưu',
        );

        // Bây giờ lưu thẻ 2 (cũng mang sharedLabel)
        await cardDataSource.saveCard(card2);

        // 3. Assert: Kiểm tra lại thẻ 1
        retrievedCard1 = await cardDataSource.getCardById('card-shared-1');
        final retrievedCard2 = await cardDataSource.getCardById(
          'card-shared-2',
        );

        expect(
          retrievedCard2!.labels.length,
          equals(1),
          reason: 'Thẻ 2 phải có 1 nhãn',
        );
        // NẾU BUG TỒN TẠI: Thẻ 1 sẽ bị mất nhãn (labels.length == 0) do ConflictAlgorithm.replace trên local_labels kích hoạt ON DELETE CASCADE!
        expect(
          retrievedCard1!.labels.length,
          equals(1),
          reason: 'BUG: Thẻ 1 bị mất nhãn khi thẻ 2 lưu cùng nhãn!',
        );
      });

      test('TC_ADV_M2_BUG_002: Cập nhật Cột (saveColumn) khi đã có Thẻ trong cột - Thẻ có bị cascade xóa sạch do ConflictAlgorithm.replace trên local_columns không?', () async {
        // 1. Arrange: Tạo 1 cột ban đầu
        const colId = 'col-existing-test';
        await cardDataSource.saveColumn(
          const ColumnModel(
            id: colId,
            boardId: testBoardId,
            title: 'Cột Ban Đầu',
            position: 5000.0,
          ),
        );

        // Thêm 1 thẻ vào cột đó
        await cardDataSource.saveCard(
          const CardModel(
            id: 'card-in-col',
            columnId: colId,
            boardId: testBoardId,
            title: 'Thẻ Nằm Trong Cột',
            position: 1000.0,
          ),
        );

        // Xác nhận thẻ đang tồn tại
        expect(await cardDataSource.getCardById('card-in-col'), isNotNull);

        // 2. Act: Cập nhật lại cột (ví dụ đổi tiêu đề cột) bằng saveColumn
        await cardDataSource.saveColumn(
          const ColumnModel(
            id: colId,
            boardId: testBoardId,
            title: 'Cột Đã Đổi Tên',
            position: 5000.0,
          ),
        );

        // 3. Assert: Thẻ trong cột có còn tồn tại không?
        // NẾU BUG TỒN TẠI: ConflictAlgorithm.replace trên local_columns sẽ DELETE cột cũ trước -> SQLite kích hoạt CASCADE xóa luôn thẻ 'card-in-col'!
        final cardAfterColUpdate = await cardDataSource.getCardById(
          'card-in-col',
        );
        expect(
          cardAfterColUpdate,
          isNotNull,
          reason: 'BUG: Thẻ bị xóa sạch khi cập nhật cột qua saveColumn!',
        );
      });

      test('TC_ADV_M2_BUG_003: Cập nhật Bảng (saveBoard) khi đã có Cột và Thẻ - Cột và Thẻ có bị cascade xóa sạch do ConflictAlgorithm.replace trên local_boards không?', () async {
        // 1. Arrange: Tạo 1 cột và 1 thẻ dưới testBoardId
        const colId = 'col-board-update-test';
        await cardDataSource.saveColumn(
          const ColumnModel(
            id: colId,
            boardId: testBoardId,
            title: 'Cột Của Bảng',
            position: 1000.0,
          ),
        );

        await cardDataSource.saveCard(
          const CardModel(
            id: 'card-board-update-test',
            columnId: colId,
            boardId: testBoardId,
            title: 'Thẻ Của Bảng',
            position: 1000.0,
          ),
        );

        // Xác nhận trước khi cập nhật bảng
        expect(
          await cardDataSource.getCardById('card-board-update-test'),
          isNotNull,
        );
        expect(
          (await cardDataSource.getColumns(testBoardId)).length,
          equals(4),
        ); // 3 cột ban đầu + 1 cột mới

        // 2. Act: Cập nhật lại thông tin Board (đổi title) bằng saveBoard
        await boardDataSource.saveBoard(
          const BoardModel(
            id: testBoardId,
            title: 'Tiêu Đề Bảng Mới Đã Sửa',
            ownerId: 'owner-adv-user',
          ),
        );

        // 3. Assert: Cột và Thẻ có bị xóa không?
        // NẾU BUG TỒN TẠI: ConflictAlgorithm.replace trên local_boards sẽ DELETE board cũ trước -> SQLite kích hoạt CASCADE xóa toàn bộ cột và thẻ!
        final columnsAfterBoardUpdate = await cardDataSource.getColumns(
          testBoardId,
        );
        final cardAfterBoardUpdate = await cardDataSource.getCardById(
          'card-board-update-test',
        );

        expect(
          columnsAfterBoardUpdate.isNotEmpty,
          isTrue,
          reason:
              'BUG: Toàn bộ cột bị xóa sạch khi cập nhật bảng qua saveBoard!',
        );
        expect(
          cardAfterBoardUpdate,
          isNotNull,
          reason:
              'BUG: Toàn bộ thẻ bị xóa sạch khi cập nhật bảng qua saveBoard!',
        );
      });

      test('TC_ADV_M2_BUG_004: Cập nhật Thẻ (saveCard) khi đã có Bình luận và Tệp đính kèm - Bình luận và tệp có bị cascade xóa sạch do ConflictAlgorithm.replace trên local_cards không?', () async {
        // 1. Arrange: Tạo thẻ ban đầu
        const cardId = 'card-comments-att-test';
        final card = CardModel(
          id: cardId,
          columnId: testColumnId1,
          boardId: testBoardId,
          title: 'Thẻ Có Bình Luận',
          position: 1000.0,
        );
        await cardDataSource.saveCard(card);

        // Thêm 1 bình luận và 1 attachment trực tiếp vào CSDL
        await db.insert(AppDatabase.tableComments, {
          'id': 'comm-test-persist',
          'card_id': cardId,
          'user_id': 'owner-adv-user',
          'content': 'Bình luận quan trọng cần bảo toàn',
          'created_at': DateTime.now().toUtc().toIso8601String(),
        });
        await db.insert(AppDatabase.tableAttachments, {
          'id': 'att-test-persist',
          'card_id': cardId,
          'file_name': 'tailieu_quantrong.pdf',
          'file_size': 2048,
          'file_type': 'application/pdf',
          'file_url': 'https://kanbanflow.vn/files/tailieu_quantrong.pdf',
          'created_at': DateTime.now().toUtc().toIso8601String(),
        });

        expect(
          (await db.query(
            AppDatabase.tableComments,
            where: 'card_id = ?',
            whereArgs: [cardId],
          )).length,
          equals(1),
        );
        expect(
          (await db.query(
            AppDatabase.tableAttachments,
            where: 'card_id = ?',
            whereArgs: [cardId],
          )).length,
          equals(1),
        );

        // 2. Act: Cập nhật thẻ (ví dụ đổi tiêu đề thẻ) bằng saveCard
        await cardDataSource.saveCard(
          card.copyWith(title: 'Tiêu Đề Thẻ Đã Thay Đổi'),
        );

        // 3. Assert: Bình luận và tệp đính kèm có còn nguyên vẹn không?
        // NẾU BUG TỒN TẠI: ConflictAlgorithm.replace trên local_cards sẽ DELETE thẻ cũ trước -> SQLite kích hoạt CASCADE xóa luôn comments và attachments!
        final commentsAfterUpdate = await db.query(
          AppDatabase.tableComments,
          where: 'card_id = ?',
          whereArgs: [cardId],
        );
        final attachmentsAfterUpdate = await db.query(
          AppDatabase.tableAttachments,
          where: 'card_id = ?',
          whereArgs: [cardId],
        );

        expect(
          commentsAfterUpdate.isNotEmpty,
          isTrue,
          reason: 'BUG: Toàn bộ bình luận bị xóa sạch khi cập nhật thẻ qua saveCard!',
        );
        expect(
          attachmentsAfterUpdate.isNotEmpty,
          isTrue,
          reason: 'BUG: Toàn bộ tệp đính kèm bị xóa sạch khi cập nhật thẻ qua saveCard!',
        );
      });
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:taks_management_kanban/core/database/app_database.dart';
import 'package:taks_management_kanban/features/board/data/sync/pending_mutation_model.dart';
import 'package:taks_management_kanban/core/database/models/sync_metadata_model.dart';
import 'package:taks_management_kanban/features/attachment/data/models/attachment_model.dart';
import 'package:taks_management_kanban/features/auth/data/models/user_profile_model.dart';
import 'package:taks_management_kanban/features/board/data/models/board_member_model.dart';
import 'package:taks_management_kanban/features/board/data/models/board_model.dart';
import 'package:taks_management_kanban/features/board/data/models/card_assignee_model.dart';
import 'package:taks_management_kanban/features/board/data/models/card_label_model.dart';
import 'package:taks_management_kanban/features/board/data/models/card_model.dart';
import 'package:taks_management_kanban/features/board/data/models/column_model.dart';
import 'package:taks_management_kanban/features/board/data/models/label_model.dart';
import 'package:taks_management_kanban/features/board/data/models/subtask_model.dart';
import 'package:taks_management_kanban/features/comment/data/models/comment_model.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late Database db;

  setUp(() async {
    db = await AppDatabase.instance.openAppDatabase(path: inMemoryDatabasePath);
  });

  tearDown(() async {
    await AppDatabase.instance.close();
  });

  // ===========================================================================
  // GROUP 1: TC_ADV_SCHEMA_001 - DDL COLUMN PARITY & 13-TABLE INSERTION
  // ===========================================================================
  group('TC_ADV_SCHEMA_001: SQLite DDL Column Parity & 13-Table Insertion Validation', () {
    test('100% of keys in toLocalMap() match actual columns in SQLite schema across all 13 models', () async {
      // Helper lấy danh sách tên cột thực tế từ SQLite PRAGMA
      Future<Set<String>> getTableColumns(String tableName) async {
        final info = await db.rawQuery('PRAGMA table_info($tableName);');
        return info.map((r) => r['name'] as String).toSet();
      }

      final now = DateTime.utc(2026, 10, 24, 12, 0, 0);

      final modelsAndTables = <String, Map<String, dynamic>>{
        AppDatabase.tableProfiles: const UserProfileModel(
          id: 'p-1',
          email: 'test@example.com',
          fullName: 'Tên Thử Nghiệm',
        ).toLocalMap(),
        AppDatabase.tableBoards: BoardModel(
          id: 'b-1',
          title: 'Bảng Test',
          ownerId: 'p-1',
          createdAt: now,
        ).toLocalMap(),
        AppDatabase.tableBoardMembers: BoardMemberModel(
          id: 'bm-1',
          boardId: 'b-1',
          userId: 'p-1',
          joinedAt: now,
        ).toLocalMap(),
        AppDatabase.tableColumns: ColumnModel(
          id: 'col-1',
          boardId: 'b-1',
          title: 'Cột 1',
          position: 1000.0,
          createdAt: now,
        ).toLocalMap(),
        AppDatabase.tableCards: CardModel(
          id: 'c-1',
          columnId: 'col-1',
          boardId: 'b-1',
          title: 'Thẻ 1',
          position: 1000.0,
          createdAt: now,
        ).toLocalMap(),
        AppDatabase.tableLabels: LabelModel(
          id: 'lbl-1',
          boardId: 'b-1',
          name: 'Khẩn cấp',
          colorHex: '#EF4444',
          createdAt: now,
        ).toLocalMap(),
        AppDatabase.tableCardLabels: const CardLabelModel(
          id: 'cl-1',
          cardId: 'c-1',
          labelId: 'lbl-1',
        ).toLocalMap(),
        AppDatabase.tableCardAssignees: CardAssigneeModel(
          id: 'ca-1',
          cardId: 'c-1',
          userId: 'p-1',
          assignedAt: now,
        ).toLocalMap(),
        AppDatabase.tableSubtasks: SubtaskModel(
          id: 's-1',
          cardId: 'c-1',
          title: 'Công việc con 1',
          position: 1000.0,
          createdAt: now,
        ).toLocalMap(),
        AppDatabase.tableComments: CommentModel(
          id: 'cm-1',
          cardId: 'c-1',
          userId: 'p-1',
          content: 'Nội dung bình luận',
          createdAt: now,
        ).toLocalMap(),
        AppDatabase.tableAttachments: AttachmentModel(
          id: 'att-1',
          cardId: 'c-1',
          uploadedBy: 'p-1',
          fileName: 'test.png',
          fileSize: 1024,
          fileType: 'image/png',
          fileUrl: 'http://example.com/test.png',
          createdAt: now,
        ).toLocalMap(),
        AppDatabase.tableSyncMetadata: SyncMetadataModel(
          entityKey: 'boards',
          lastSyncedAt: now,
        ).toLocalMap(),
        AppDatabase.tablePendingMutations: PendingMutationModel(
          id: 'mut-1',
          entityId: 'c-1',
          mutationType: 'UPDATE',
          payload: '{"title":"new"}',
          createdAt: now,
        ).toLocalMap(),
      };

      expect(modelsAndTables.length, equals(13));

      for (final entry in modelsAndTables.entries) {
        final table = entry.key;
        final map = entry.value;
        final tableColumns = await getTableColumns(table);

        for (final key in map.keys) {
          expect(
            tableColumns.contains(key),
            isTrue,
            reason:
                'Khóa "$key" trong $table.toLocalMap() không tồn tại trong DDL SQLite!',
          );
        }
      }
    });

    test('Inserting toLocalMap() of all 13 models sequentially succeeds with 0 schema errors', () async {
      final now = DateTime.utc(2026, 10, 24, 12, 0, 0);

      // 1. Profile
      final profile = const UserProfileModel(
        id: 'user_alpha',
        email: 'alpha@kanban.vn',
        fullName: 'Nguyễn Văn Alpha',
        avatarUrl: 'https://cdn.example.com/alpha.png',
        bio: 'Kỹ sư phần mềm cao cấp',
      );
      await db.insert(AppDatabase.tableProfiles, profile.toLocalMap());

      // 2. Board
      final board = BoardModel(
        id: 'board_alpha',
        title: 'Bảng Quản Trị Dự Án',
        description: 'Mô tả bảng dự án Kanban',
        backgroundColor: '#6366F1',
        backgroundImage: 'https://cdn.example.com/bg.jpg',
        isPrivate: true,
        isArchived: false,
        ownerId: 'user_alpha',
        createdAt: now,
        updatedAt: now,
      );
      await db.insert(AppDatabase.tableBoards, board.toLocalMap());

      // 3. Board Member
      final member = BoardMemberModel(
        id: 'bm_alpha',
        boardId: 'board_alpha',
        userId: 'user_alpha',
        role: 'admin',
        joinedAt: now,
      );
      await db.insert(AppDatabase.tableBoardMembers, member.toLocalMap());

      // 4. Column
      final column = ColumnModel(
        id: 'col_alpha',
        boardId: 'board_alpha',
        title: 'Đang Thực Hiện',
        position: 1000.0,
        isArchived: false,
        createdAt: now,
        updatedAt: now,
      );
      await db.insert(AppDatabase.tableColumns, column.toLocalMap());

      // 5. Card
      final card = CardModel(
        id: 'card_alpha',
        columnId: 'col_alpha',
        boardId: 'board_alpha',
        title: 'Hiện thực hóa Offline CSDL',
        description: 'Chi tiết nhiệm vụ tuần 10',
        position: 1000.0,
        startDate: now,
        dueDate: now.add(const Duration(days: 7)),
        isCompleted: false,
        coverUrl: 'https://cdn.example.com/cover.jpg',
        createdBy: 'user_alpha',
        createdAt: now,
        updatedAt: now,
      );
      await db.insert(AppDatabase.tableCards, card.toLocalMap());

      // 6. Label
      final label = LabelModel(
        id: 'lbl_alpha',
        boardId: 'board_alpha',
        name: 'Ưu tiên cao',
        colorHex: '#EF4444',
        createdAt: now,
      );
      await db.insert(AppDatabase.tableLabels, label.toLocalMap());

      // 7. Card Label
      final cardLabel = const CardLabelModel(
        id: 'cl_alpha',
        cardId: 'card_alpha',
        labelId: 'lbl_alpha',
      );
      await db.insert(AppDatabase.tableCardLabels, cardLabel.toLocalMap());

      // 8. Card Assignee
      final cardAssignee = CardAssigneeModel(
        id: 'ca_alpha',
        cardId: 'card_alpha',
        userId: 'user_alpha',
        assignedAt: now,
      );
      await db.insert(
        AppDatabase.tableCardAssignees,
        cardAssignee.toLocalMap(),
      );

      // 9. Subtask
      final subtask = SubtaskModel(
        id: 'sub_alpha',
        cardId: 'card_alpha',
        title: 'Kiểm thử Serialization SQLite',
        position: 1000.0,
        isCompleted: true,
        createdAt: now,
        updatedAt: now,
      );
      await db.insert(AppDatabase.tableSubtasks, subtask.toLocalMap());

      // 10. Comment
      final comment = CommentModel(
        id: 'cm_alpha',
        cardId: 'card_alpha',
        userId: 'user_alpha',
        content: 'Bình luận thử nghiệm tiến độ công việc',
        createdAt: now,
        updatedAt: now,
      );
      await db.insert(AppDatabase.tableComments, comment.toLocalMap());

      // 11. Attachment
      final attachment = AttachmentModel(
        id: 'att_alpha',
        cardId: 'card_alpha',
        uploadedBy: 'user_alpha',
        fileName: 'tailieu_offline.pdf',
        fileSize: 2048576,
        fileType: 'application/pdf',
        fileUrl: 'file:///data/tailieu_offline.pdf',
        createdAt: now,
      );
      await db.insert(AppDatabase.tableAttachments, attachment.toLocalMap());

      // 12. Sync Metadata
      final syncMeta = SyncMetadataModel(
        entityKey: 'cards_queue',
        lastSyncedAt: now,
      );
      await db.insert(AppDatabase.tableSyncMetadata, syncMeta.toLocalMap());

      // 13. Pending Mutation
      final mutation = PendingMutationModel(
        id: 'mut_alpha',
        entityId: 'card_alpha',
        mutationType: 'UPDATE_CARD',
        payload: '{"title":"Tiêu đề cập nhật mới"}',
        status: 'pending',
        createdAt: now,
        retryCount: 0,
      );
      await db.insert(AppDatabase.tablePendingMutations, mutation.toLocalMap());

      // Kiểm chứng toàn bộ 13 bảng đều có đúng 1 bản ghi
      final tables = [
        AppDatabase.tableProfiles,
        AppDatabase.tableBoards,
        AppDatabase.tableBoardMembers,
        AppDatabase.tableColumns,
        AppDatabase.tableCards,
        AppDatabase.tableLabels,
        AppDatabase.tableCardLabels,
        AppDatabase.tableCardAssignees,
        AppDatabase.tableSubtasks,
        AppDatabase.tableComments,
        AppDatabase.tableAttachments,
        AppDatabase.tableSyncMetadata,
        AppDatabase.tablePendingMutations,
      ];

      for (final t in tables) {
        final count =
            (await db.rawQuery('SELECT COUNT(*) as c FROM $t;')).first['c']
                as int;
        expect(
          count,
          equals(1),
          reason: 'Bảng $t phải chứa đúng 1 bản ghi sau khi chèn',
        );
      }
    });
  });

  // ===========================================================================
  // GROUP 2: TC_ADV_EXTREME_002 - EXTREME VALUES & BOUNDARY CONDITIONS
  // ===========================================================================
  group('TC_ADV_EXTREME_002: Extreme Values & Boundary Stress Testing', () {
    test('All nullable fields set to null do not crash serialization or SQLite insertion', () async {
      // Profile với toàn bộ trường tùy chọn là null
      final minimalProfile = const UserProfileModel(
        id: 'prof_null',
        email: 'nullfields@example.com',
        fullName: null,
        avatarUrl: null,
        bio: null,
        createdAt: null,
        updatedAt: null,
      );
      final profMap = minimalProfile.toLocalMap();
      expect(profMap['full_name'], isNull);
      expect(profMap['avatar_url'], isNull);
      expect(profMap['bio'], isNull);
      expect(profMap['created_at'], isNull);
      expect(profMap['updated_at'], isNull);
      await db.insert(AppDatabase.tableProfiles, profMap);

      final restoredProf = UserProfileModel.fromLocalMap(
        (await db.query(
          AppDatabase.tableProfiles,
          where: 'id = ?',
          whereArgs: ['prof_null'],
        )).first,
      );
      expect(restoredProf.fullName, isNull);
      expect(restoredProf.avatarUrl, isNull);
      expect(restoredProf.bio, isNull);
      expect(restoredProf.createdAt, isNull);
      expect(restoredProf.updatedAt, isNull);

      // Board với nullable fields là null
      final minimalBoard = const BoardModel(
        id: 'b_null',
        title: 'Bảng Rỗng',
        description: null,
        backgroundImage: null,
        ownerId: 'prof_null',
        createdAt: null,
        updatedAt: null,
      );
      final boardMap = minimalBoard.toLocalMap();
      expect(boardMap['description'], isNull);
      expect(boardMap['background_image'], isNull);
      await db.insert(AppDatabase.tableBoards, boardMap);

      final restoredBoard = BoardModel.fromLocalMap(
        (await db.query(
          AppDatabase.tableBoards,
          where: 'id = ?',
          whereArgs: ['b_null'],
        )).first,
      );
      expect(restoredBoard.description, isNull);
      expect(restoredBoard.backgroundImage, isNull);
      expect(restoredBoard.createdAt, isNull);

      // Column
      final minimalCol = const ColumnModel(
        id: 'col_null',
        boardId: 'b_null',
        title: 'Cột Rỗng',
        position: 0.0,
        createdAt: null,
        updatedAt: null,
      );
      await db.insert(AppDatabase.tableColumns, minimalCol.toLocalMap());

      // Card với startDate, dueDate, coverUrl, createdBy, description là null
      final minimalCard = const CardModel(
        id: 'card_null',
        columnId: 'col_null',
        boardId: 'b_null',
        title: 'Thẻ Giá Trị Null',
        position: 0.0,
        description: null,
        startDate: null,
        dueDate: null,
        coverUrl: null,
        createdBy: null,
        createdAt: null,
        updatedAt: null,
      );
      await db.insert(AppDatabase.tableCards, minimalCard.toLocalMap());

      final restoredCard = CardModel.fromLocalMap(
        (await db.query(
          AppDatabase.tableCards,
          where: 'id = ?',
          whereArgs: ['card_null'],
        )).first,
      );
      expect(restoredCard.description, isNull);
      expect(restoredCard.startDate, isNull);
      expect(restoredCard.dueDate, isNull);
      expect(restoredCard.coverUrl, isNull);
      expect(restoredCard.createdBy, isNull);
      expect(restoredCard.createdAt, isNull);
      expect(restoredCard.updatedAt, isNull);
    });

    test('Empty strings in text fields are preserved exactly without null conversion', () async {
      await db.insert(
        AppDatabase.tableProfiles,
        const UserProfileModel(
          id: 'prof_empty',
          email: '',
          fullName: '',
          bio: '',
        ).toLocalMap(),
      );

      final profRow = (await db.query(
        AppDatabase.tableProfiles,
        where: 'id = ?',
        whereArgs: ['prof_empty'],
      )).first;
      final restored = UserProfileModel.fromLocalMap(profRow);
      expect(restored.email, equals(''));
      expect(restored.fullName, equals(''));
      expect(restored.bio, equals(''));

      // Pending mutation với payload là chuỗi rỗng
      final emptyMutation = PendingMutationModel(
        id: 'mut_empty',
        entityId: 'ent_empty',
        mutationType: '',
        payload: '',
        createdAt: DateTime.utc(2026, 10, 24),
      );
      await db.insert(
        AppDatabase.tablePendingMutations,
        emptyMutation.toLocalMap(),
      );

      final mutRow = (await db.query(
        AppDatabase.tablePendingMutations,
        where: 'id = ?',
        whereArgs: ['mut_empty'],
      )).first;
      final restoredMut = PendingMutationModel.fromLocalMap(mutRow);
      expect(restoredMut.mutationType, equals(''));
      expect(restoredMut.payload, equals(''));
    });

    test('Vietnamese Unicode accents & compound characters are preserved with 100% fidelity', () async {
      const vietnameseTitle =
          'Bảng Kế Hoạch 2026: Ắ Ằ Ẳ Ẵ Ặ, Ế Ề Ể Ễ Ệ, Ố Ồ Ổ Ỗ Ộ, Ư Ứ Ừ Ử Ữ Ự, Đ';
      const vietnameseDesc =
          'Mô tả chi tiết bằng tiếng Việt có dấu: Hoàng Sa, Trường Sa là của Việt Nam. Ứng dụng quản trị thẻ Kanban.';
      const vietnameseName = 'Nguyễn Triệu Hoàng Khôi Nguyên Vũ Đặng';

      await db.insert(AppDatabase.tableProfiles, {
        'id': 'prof_vn',
        'email': 'khoidang@example.vn',
        'full_name': vietnameseName,
        'bio': vietnameseDesc,
      });

      final board = BoardModel(
        id: 'board_vn',
        title: vietnameseTitle,
        description: vietnameseDesc,
        ownerId: 'prof_vn',
      );
      await db.insert(AppDatabase.tableBoards, board.toLocalMap());

      final boardRow = (await db.query(
        AppDatabase.tableBoards,
        where: 'id = ?',
        whereArgs: ['board_vn'],
      )).first;
      final restoredBoard = BoardModel.fromLocalMap(boardRow);

      expect(restoredBoard.title, equals(vietnameseTitle));
      expect(restoredBoard.description, equals(vietnameseDesc));
    });

    test('Boundary timestamps: Leap year, distant future/past, and sub-second precision', () async {
      // Leap day: 2024-02-29T23:59:59.999Z
      final leapDate = DateTime.utc(2024, 2, 29, 23, 59, 59, 999);
      // Epoch: 1970-01-01T00:00:00.000Z
      final epochDate = DateTime.utc(1970, 1, 1, 0, 0, 0, 0);
      // Future: 2099-12-31T23:59:59.999Z
      final futureDate = DateTime.utc(2099, 12, 31, 23, 59, 59, 999);

      final meta1 = SyncMetadataModel(
        entityKey: 'leap_meta',
        lastSyncedAt: leapDate,
      );
      final meta2 = SyncMetadataModel(
        entityKey: 'epoch_meta',
        lastSyncedAt: epochDate,
      );
      final meta3 = SyncMetadataModel(
        entityKey: 'future_meta',
        lastSyncedAt: futureDate,
      );

      await db.insert(AppDatabase.tableSyncMetadata, meta1.toLocalMap());
      await db.insert(AppDatabase.tableSyncMetadata, meta2.toLocalMap());
      await db.insert(AppDatabase.tableSyncMetadata, meta3.toLocalMap());

      final row1 = (await db.query(
        AppDatabase.tableSyncMetadata,
        where: 'entity_key = ?',
        whereArgs: ['leap_meta'],
      )).first;
      final row2 = (await db.query(
        AppDatabase.tableSyncMetadata,
        where: 'entity_key = ?',
        whereArgs: ['epoch_meta'],
      )).first;
      final row3 = (await db.query(
        AppDatabase.tableSyncMetadata,
        where: 'entity_key = ?',
        whereArgs: ['future_meta'],
      )).first;

      final restored1 = SyncMetadataModel.fromLocalMap(row1);
      final restored2 = SyncMetadataModel.fromLocalMap(row2);
      final restored3 = SyncMetadataModel.fromLocalMap(row3);

      expect(restored1.lastSyncedAt.isAtSameMomentAs(leapDate), isTrue);
      expect(restored1.lastSyncedAt.year, equals(2024));
      expect(restored1.lastSyncedAt.month, equals(2));
      expect(restored1.lastSyncedAt.day, equals(29));

      expect(restored2.lastSyncedAt.isAtSameMomentAs(epochDate), isTrue);
      expect(restored2.lastSyncedAt.year, equals(1970));

      expect(restored3.lastSyncedAt.isAtSameMomentAs(futureDate), isTrue);
      expect(restored3.lastSyncedAt.year, equals(2099));
    });

    test('Position floating-point boundaries: Negative, zero, sub-fractional, and extreme values', () async {
      await db.insert(AppDatabase.tableProfiles, {
        'id': 'p_pos',
        'email': 'pos@test.com',
      });
      await db.insert(AppDatabase.tableBoards, {
        'id': 'b_pos',
        'title': 'B',
        'owner_id': 'p_pos',
      });

      final positions = <String, double>{
        'col_neg': -1000.5,
        'col_zero': 0.0,
        'col_tiny': 0.000000001,
        'col_huge': 1000000000000.0, // 1e12
        'col_frac': 65536.125,
      };

      for (final entry in positions.entries) {
        final col = ColumnModel(
          id: entry.key,
          boardId: 'b_pos',
          title: 'Cột ${entry.key}',
          position: entry.value,
        );
        await db.insert(AppDatabase.tableColumns, col.toLocalMap());

        final row = (await db.query(
          AppDatabase.tableColumns,
          where: 'id = ?',
          whereArgs: [entry.key],
        )).first;
        final restored = ColumnModel.fromLocalMap(row);
        expect(restored.position, closeTo(entry.value, 0.0000001));
      }
    });

    test('SQLite integer-coercion handling on REAL position columns (num -> double)', () async {
      // Khi SQLite nhận số nguyên như 1000 hoặc 0, nó có thể lưu hoặc trả về dạng int trong Dart.
      // CardModel, ColumnModel và SubtaskModel phải dùng `(map['position'] as num?)?.toDouble()`
      final simulatedRow = <String, dynamic>{
        'id': 'sim_card',
        'column_id': 'col1',
        'board_id': 'b1',
        'title': 'Thẻ Test Coercion',
        'position': 1000, // Kiểu int từ SQLite driver
        'is_completed': 0,
      };

      final card = CardModel.fromLocalMap(simulatedRow);
      expect(card.position, equals(1000.0));
      expect(card.position, isA<double>());

      final simulatedSubtaskRow = <String, dynamic>{
        'id': 'sim_sub',
        'card_id': 'sim_card',
        'title': 'Nhiệm vụ con',
        'position': 2000, // Kiểu int
        'is_completed': 1,
      };
      final subtask = SubtaskModel.fromLocalMap(simulatedSubtaskRow);
      expect(subtask.position, equals(2000.0));
      expect(subtask.position, isA<double>());
    });
  });

  // ===========================================================================
  // GROUP 3: TC_ADV_BOOLEAN_003 - BOOLEAN PERMUTATIONS & FALLBACKS
  // ===========================================================================
  group('TC_ADV_BOOLEAN_003: Boolean Edge Cases & Permutations (1, 0, true, false, null)', () {
    test('BoardModel: is_private and is_archived permutations', () {
      // 1. Integer 1 -> true
      final mapInt1 = {
        'id': 'b1',
        'title': 'B1',
        'is_private': 1,
        'is_archived': 1,
      };
      final modelInt1 = BoardModel.fromLocalMap(mapInt1);
      expect(modelInt1.isPrivate, isTrue);
      expect(modelInt1.isArchived, isTrue);

      // 2. Integer 0 -> false
      final mapInt0 = {
        'id': 'b2',
        'title': 'B2',
        'is_private': 0,
        'is_archived': 0,
      };
      final modelInt0 = BoardModel.fromLocalMap(mapInt0);
      expect(modelInt0.isPrivate, isFalse);
      expect(modelInt0.isArchived, isFalse);

      // 3. Boolean true in map -> true
      final mapBoolTrue = {
        'id': 'b3',
        'title': 'B3',
        'is_private': true,
        'is_archived': true,
      };
      final modelBoolTrue = BoardModel.fromLocalMap(mapBoolTrue);
      expect(modelBoolTrue.isPrivate, isTrue);
      expect(modelBoolTrue.isArchived, isTrue);

      // 4. Boolean false in map -> false
      final mapBoolFalse = {
        'id': 'b4',
        'title': 'B4',
        'is_private': false,
        'is_archived': false,
      };
      final modelBoolFalse = BoardModel.fromLocalMap(mapBoolFalse);
      expect(modelBoolFalse.isPrivate, isFalse);
      expect(modelBoolFalse.isArchived, isFalse);

      // 5. Missing keys -> false
      final mapMissing = {'id': 'b5', 'title': 'B5'};
      final modelMissing = BoardModel.fromLocalMap(mapMissing);
      expect(modelMissing.isPrivate, isFalse);
      expect(modelMissing.isArchived, isFalse);

      // 6. Null values -> false
      final mapNull = {
        'id': 'b6',
        'title': 'B6',
        'is_private': null,
        'is_archived': null,
      };
      final modelNull = BoardModel.fromLocalMap(mapNull);
      expect(modelNull.isPrivate, isFalse);
      expect(modelNull.isArchived, isFalse);
    });

    test('ColumnModel: is_archived permutations', () {
      expect(
        ColumnModel.fromLocalMap({'id': 'c', 'is_archived': 1}).isArchived,
        isTrue,
      );
      expect(
        ColumnModel.fromLocalMap({'id': 'c', 'is_archived': 0}).isArchived,
        isFalse,
      );
      expect(
        ColumnModel.fromLocalMap({'id': 'c', 'is_archived': true}).isArchived,
        isTrue,
      );
      expect(
        ColumnModel.fromLocalMap({'id': 'c', 'is_archived': false}).isArchived,
        isFalse,
      );
      expect(
        ColumnModel.fromLocalMap({'id': 'c', 'is_archived': null}).isArchived,
        isFalse,
      );
      expect(ColumnModel.fromLocalMap({'id': 'c'}).isArchived, isFalse);
    });

    test('CardModel: is_completed permutations', () {
      expect(
        CardModel.fromLocalMap({'id': 'c', 'is_completed': 1}).isCompleted,
        isTrue,
      );
      expect(
        CardModel.fromLocalMap({'id': 'c', 'is_completed': 0}).isCompleted,
        isFalse,
      );
      expect(
        CardModel.fromLocalMap({'id': 'c', 'is_completed': true}).isCompleted,
        isTrue,
      );
      expect(
        CardModel.fromLocalMap({'id': 'c', 'is_completed': false}).isCompleted,
        isFalse,
      );
      expect(
        CardModel.fromLocalMap({'id': 'c', 'is_completed': null}).isCompleted,
        isFalse,
      );
      expect(CardModel.fromLocalMap({'id': 'c'}).isCompleted, isFalse);
    });

    test('SubtaskModel: is_completed permutations', () {
      expect(
        SubtaskModel.fromLocalMap({'id': 's', 'is_completed': 1}).isCompleted,
        isTrue,
      );
      expect(
        SubtaskModel.fromLocalMap({'id': 's', 'is_completed': 0}).isCompleted,
        isFalse,
      );
      expect(
        SubtaskModel.fromLocalMap({'id': 's', 'is_completed': true})
            .isCompleted,
        isTrue,
      );
      expect(
        SubtaskModel.fromLocalMap({'id': 's', 'is_completed': false})
            .isCompleted,
        isFalse,
      );
      expect(
        SubtaskModel.fromLocalMap({'id': 's', 'is_completed': null})
            .isCompleted,
        isFalse,
      );
      expect(SubtaskModel.fromLocalMap({'id': 's'}).isCompleted, isFalse);
    });
  });

  // ===========================================================================
  // GROUP 4: TC_ADV_ROUNDTRIP_004 - FULL ROUNDTRIP FIDELITY & ATTRIBUTE INTEGRITY
  // ===========================================================================
  group('TC_ADV_ROUNDTRIP_004: In-Memory & Database Roundtrip Fidelity across all 13 Models', () {
    test('UserProfileModel roundtrip preserves all attributes', () {
      final now = DateTime.utc(2026, 10, 24, 10, 30, 0);
      final model = UserProfileModel(
        id: 'u_rt_1',
        email: 'user_rt@kanban.vn',
        fullName: 'Nguyễn Văn Roundtrip',
        avatarUrl: 'https://cdn.example.com/u_rt_1.png',
        bio: 'Hồ sơ người dùng hoàn hảo',
        createdAt: now,
        updatedAt: now,
      );

      final restored = UserProfileModel.fromLocalMap(model.toLocalMap());
      expect(restored.id, equals(model.id));
      expect(restored.email, equals(model.email));
      expect(restored.fullName, equals(model.fullName));
      expect(restored.avatarUrl, equals(model.avatarUrl));
      expect(restored.bio, equals(model.bio));
      expect(restored.createdAt, equals(model.createdAt));
      expect(restored.updatedAt, equals(model.updatedAt));
    });

    test('BoardModel roundtrip preserves all attributes', () {
      final now = DateTime.utc(2026, 10, 24, 10, 30, 0);
      final model = BoardModel(
        id: 'b_rt_1',
        title: 'Bảng Roundtrip',
        description: 'Mô tả chi tiết',
        backgroundColor: '#10B981',
        backgroundImage: 'https://cdn.example.com/bg_rt.png',
        isPrivate: true,
        isArchived: true,
        ownerId: 'u_rt_1',
        createdAt: now,
        updatedAt: now,
      );

      final restored = BoardModel.fromLocalMap(model.toLocalMap());
      expect(restored.id, equals(model.id));
      expect(restored.title, equals(model.title));
      expect(restored.description, equals(model.description));
      expect(restored.backgroundColor, equals(model.backgroundColor));
      expect(restored.backgroundImage, equals(model.backgroundImage));
      expect(restored.isPrivate, equals(model.isPrivate));
      expect(restored.isArchived, equals(model.isArchived));
      expect(restored.ownerId, equals(model.ownerId));
      expect(restored.createdAt, equals(model.createdAt));
      expect(restored.updatedAt, equals(model.updatedAt));
    });

    test('BoardMemberModel roundtrip preserves all attributes', () {
      final now = DateTime.utc(2026, 10, 24, 10, 30, 0);
      final model = BoardMemberModel(
        id: 'bm_rt_1',
        boardId: 'b_rt_1',
        userId: 'u_rt_1',
        role: 'admin',
        joinedAt: now,
      );

      final restored = BoardMemberModel.fromLocalMap(model.toLocalMap());
      expect(restored.id, equals(model.id));
      expect(restored.boardId, equals(model.boardId));
      expect(restored.userId, equals(model.userId));
      expect(restored.role, equals(model.role));
      expect(restored.joinedAt, equals(model.joinedAt));
    });

    test('ColumnModel roundtrip preserves all attributes', () {
      final now = DateTime.utc(2026, 10, 24, 10, 30, 0);
      final model = ColumnModel(
        id: 'col_rt_1',
        boardId: 'b_rt_1',
        title: 'Cột Hoàn Thiện',
        position: 1500.5,
        isArchived: true,
        createdAt: now,
        updatedAt: now,
      );

      final restored = ColumnModel.fromLocalMap(model.toLocalMap());
      expect(restored.id, equals(model.id));
      expect(restored.boardId, equals(model.boardId));
      expect(restored.title, equals(model.title));
      expect(restored.position, equals(model.position));
      expect(restored.isArchived, equals(model.isArchived));
      expect(restored.createdAt, equals(model.createdAt));
      expect(restored.updatedAt, equals(model.updatedAt));
    });

    test('CardModel roundtrip preserves all critical DDL attributes', () {
      final now = DateTime.utc(2026, 10, 24, 10, 30, 0);
      final model = CardModel(
        id: 'c_rt_1',
        columnId: 'col_rt_1',
        boardId: 'b_rt_1',
        title: 'Thẻ Kiểm Tra Toàn Vẹn',
        description: 'Chi tiết thẻ',
        position: 32768.75,
        startDate: now,
        dueDate: now.add(const Duration(days: 3)),
        isCompleted: true,
        coverUrl: 'https://cdn.example.com/cover.png',
        createdBy: 'u_rt_1',
        createdAt: now,
        updatedAt: now,
      );

      final restored = CardModel.fromLocalMap(model.toLocalMap());
      expect(restored.id, equals(model.id));
      expect(restored.columnId, equals(model.columnId));
      expect(restored.boardId, equals(model.boardId));
      expect(restored.title, equals(model.title));
      expect(restored.description, equals(model.description));
      expect(restored.position, equals(model.position));
      expect(restored.startDate, equals(model.startDate));
      expect(restored.dueDate, equals(model.dueDate));
      expect(restored.isCompleted, equals(model.isCompleted));
      expect(restored.coverUrl, equals(model.coverUrl));
      expect(restored.createdBy, equals(model.createdBy));
      expect(restored.createdAt, equals(model.createdAt));
      expect(restored.updatedAt, equals(model.updatedAt));
    });

    test('LabelModel roundtrip preserves all attributes', () {
      final now = DateTime.utc(2026, 10, 24, 10, 30, 0);
      final model = LabelModel(
        id: 'lbl_rt_1',
        boardId: 'b_rt_1',
        name: 'Nhãn Thử Nghiệm',
        colorHex: '#3B82F6',
        createdAt: now,
      );

      final restored = LabelModel.fromLocalMap(model.toLocalMap());
      expect(restored.id, equals(model.id));
      expect(restored.boardId, equals(model.boardId));
      expect(restored.name, equals(model.name));
      expect(restored.colorHex, equals(model.colorHex));
      expect(restored.createdAt, equals(model.createdAt));
    });

    test(
      'CardLabelModel and CardAssigneeModel roundtrip preserve all attributes',
      () {
        final now = DateTime.utc(2026, 10, 24, 10, 30, 0);

        // CardLabelModel
        final cardLabel = const CardLabelModel(
          id: 'cl_rt_1',
          cardId: 'c_rt_1',
          labelId: 'lbl_rt_1',
        );
        final restoredCL = CardLabelModel.fromLocalMap(cardLabel.toLocalMap());
        expect(restoredCL.id, equals(cardLabel.id));
        expect(restoredCL.cardId, equals(cardLabel.cardId));
        expect(restoredCL.labelId, equals(cardLabel.labelId));

        // CardAssigneeModel
        final cardAssignee = CardAssigneeModel(
          id: 'ca_rt_1',
          cardId: 'c_rt_1',
          userId: 'u_rt_1',
          assignedAt: now,
        );
        final restoredCA = CardAssigneeModel.fromLocalMap(
          cardAssignee.toLocalMap(),
        );
        expect(restoredCA.id, equals(cardAssignee.id));
        expect(restoredCA.cardId, equals(cardAssignee.cardId));
        expect(restoredCA.userId, equals(cardAssignee.userId));
        expect(restoredCA.assignedAt, equals(cardAssignee.assignedAt));
      },
    );

    test('SubtaskModel roundtrip preserves all attributes', () {
      final now = DateTime.utc(2026, 10, 24, 10, 30, 0);
      final model = SubtaskModel(
        id: 'sub_rt_1',
        cardId: 'c_rt_1',
        title: 'Nhiệm vụ kiểm thử',
        isCompleted: true,
        position: 4096.0,
        createdAt: now,
        updatedAt: now,
      );

      final restored = SubtaskModel.fromLocalMap(model.toLocalMap());
      expect(restored.id, equals(model.id));
      expect(restored.cardId, equals(model.cardId));
      expect(restored.title, equals(model.title));
      expect(restored.isCompleted, equals(model.isCompleted));
      expect(restored.position, equals(model.position));
      expect(restored.createdAt, equals(model.createdAt));
      expect(restored.updatedAt, equals(model.updatedAt));
    });

    test('CommentModel roundtrip preserves all DDL attributes', () {
      final now = DateTime.utc(2026, 10, 24, 10, 30, 0);
      final model = CommentModel(
        id: 'cm_rt_1',
        cardId: 'c_rt_1',
        userId: 'u_rt_1',
        content: 'Nội dung phản hồi',
        createdAt: now,
        updatedAt: now,
      );

      final restored = CommentModel.fromLocalMap(model.toLocalMap());
      expect(restored.id, equals(model.id));
      expect(restored.cardId, equals(model.cardId));
      expect(restored.userId, equals(model.userId));
      expect(restored.content, equals(model.content));
      expect(restored.createdAt, equals(model.createdAt));
      expect(restored.updatedAt, equals(model.updatedAt));
    });

    test('AttachmentModel roundtrip preserves all attributes', () {
      final now = DateTime.utc(2026, 10, 24, 10, 30, 0);
      final model = AttachmentModel(
        id: 'att_rt_1',
        cardId: 'c_rt_1',
        uploadedBy: 'u_rt_1',
        fileName: 'bao_cao_quy_4.docx',
        fileSize: 4500000,
        fileType: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        fileUrl: 'file:///storage/docs/bao_cao.docx',
        createdAt: now,
      );

      final restored = AttachmentModel.fromLocalMap(model.toLocalMap());
      expect(restored.id, equals(model.id));
      expect(restored.cardId, equals(model.cardId));
      expect(restored.uploadedBy, equals(model.uploadedBy));
      expect(restored.fileName, equals(model.fileName));
      expect(restored.fileSize, equals(model.fileSize));
      expect(restored.fileType, equals(model.fileType));
      expect(restored.fileUrl, equals(model.fileUrl));
      expect(restored.createdAt, equals(model.createdAt));
    });

    test('SyncMetadataModel and PendingMutationModel roundtrip preserve all attributes', () {
      final now = DateTime.utc(2026, 10, 24, 10, 30, 0);

      // SyncMetadataModel
      final meta = SyncMetadataModel(
        entityKey: 'columns_full',
        lastSyncedAt: now,
      );
      final restoredMeta = SyncMetadataModel.fromLocalMap(meta.toLocalMap());
      expect(restoredMeta.entityKey, equals(meta.entityKey));
      expect(restoredMeta.lastSyncedAt, equals(meta.lastSyncedAt));

      // PendingMutationModel
      final mutation = PendingMutationModel(
        id: 'mut_rt_1',
        entityId: 'card_xyz',
        mutationType: 'DELETE',
        payload: '{"cascade": true}',
        status: 'in_flight',
        createdAt: now,
        retryCount: 3,
      );
      final restoredMutation = PendingMutationModel.fromLocalMap(
        mutation.toLocalMap(),
      );
      expect(restoredMutation.id, equals(mutation.id));
      expect(restoredMutation.entityId, equals(mutation.entityId));
      expect(restoredMutation.mutationType, equals(mutation.mutationType));
      expect(restoredMutation.payload, equals(mutation.payload));
      expect(restoredMutation.status, equals(mutation.status));
      expect(restoredMutation.createdAt, equals(mutation.createdAt));
      expect(restoredMutation.retryCount, equals(mutation.retryCount));
    });
  });

  // ===========================================================================
  // GROUP 5: TC_ADV_CORRUPTION_005 - CORRUPTED / MALFORMED INPUT RESILIENCE
  // ===========================================================================
  group(
    'TC_ADV_CORRUPTION_005: Resilience to Malformed & Corrupted Map Inputs',
    () {
      test(
        'Malformed timestamp strings fall back safely without FormatException',
        () {
          final corruptedMap = <String, dynamic>{
            'id': 'prof_corrupt',
            'email': 'corrupt@kanban.vn',
            'created_at': 'NOT_A_VALID_DATE_STRING_123',
            'updated_at': 'corrupted-garbage-date',
          };

          final profile = UserProfileModel.fromLocalMap(corruptedMap);
          expect(profile.createdAt, isNull);
          expect(profile.updatedAt, isNull);

          final corruptedCardMap = <String, dynamic>{
            'id': 'card_corrupt',
            'start_date': 'INVALID_START_DATE',
            'due_date': 'INVALID_DUE_DATE',
          };
          final card = CardModel.fromLocalMap(corruptedCardMap);
          expect(card.startDate, isNull);
          expect(card.dueDate, isNull);
        },
      );

      test('Empty Map input to infrastructure models does not throw unhandled exceptions', () {
        final syncMeta = SyncMetadataModel.fromLocalMap({});
        expect(syncMeta.entityKey, equals(''));
        expect(syncMeta.lastSyncedAt, isNotNull);

        final mutation = PendingMutationModel.fromLocalMap({});
        expect(mutation.id, equals(''));
        expect(mutation.entityId, equals(''));
        expect(mutation.mutationType, equals(''));
        expect(mutation.payload, equals(''));
        expect(mutation.status, equals('pending'));
        expect(mutation.retryCount, equals(0));
        expect(mutation.createdAt, isNotNull);

        final cardLabel = CardLabelModel.fromLocalMap({});
        expect(cardLabel.id, equals(''));
        expect(cardLabel.cardId, equals(''));
        expect(cardLabel.labelId, equals(''));

        final cardAssignee = CardAssigneeModel.fromLocalMap({});
        expect(cardAssignee.id, equals(''));
        expect(cardAssignee.cardId, equals(''));
        expect(cardAssignee.userId, equals(''));
        expect(cardAssignee.assignedAt, isNull);
      });

      test('Unexpected numeric type conversions for fileSize, retryCount and position', () {
        // fileSize as double in map
        final att = AttachmentModel.fromLocalMap({
          'id': 'att_num',
          'file_size': 4096.0, // double instead of int
        });
        expect(att.fileSize, equals(4096));

        // retryCount as double in map
        final mut = PendingMutationModel.fromLocalMap({
          'id': 'mut_num',
          'retry_count': 5.0, // double instead of int
        });
        expect(mut.retryCount, equals(5));

        // position as int in column map
        final col = ColumnModel.fromLocalMap({
          'id': 'col_num',
          'position': 100, // int instead of double
        });
        expect(col.position, equals(100.0));
      });
    },
  );
}

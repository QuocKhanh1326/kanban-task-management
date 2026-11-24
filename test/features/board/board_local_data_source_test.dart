import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:sqflite_common/sqflite_logger.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:taks_management_kanban/core/database/app_database.dart';
import 'package:taks_management_kanban/features/board/data/datasources/board_local_data_source.dart';
import 'package:taks_management_kanban/features/board/data/models/board_member_model.dart';
import 'package:taks_management_kanban/features/board/data/models/board_model.dart';
import 'package:taks_management_kanban/features/board/data/models/label_model.dart';

void main() {
  // Khởi tạo SQLite FFI engine cho môi trường kiểm thử headless
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late Database db;
  late BoardLocalDataSource dataSource;
  final calls = <String>[];

  setUp(() async {
    // Mở cơ sở dữ liệu in-memory độc lập cho từng ca kiểm thử
    // ignore: experimental_member_use
    final factory = SqfliteDatabaseFactoryLogger(
      databaseFactoryFfi,
      options: SqfliteLoggerOptions(
        type: SqfliteDatabaseFactoryLoggerType.invoke,
        log: (event) => calls.add((event as SqfliteLoggerInvokeEvent).method),
      ),
    );
    db = await AppDatabase.instance.openAppDatabase(
      path: inMemoryDatabasePath,
      factory: factory,
    );
    dataSource = BoardLocalDataSource(database: db);
  });

  tearDown(() async {
    // Đóng kết nối và giải phóng bộ nhớ CSDL sau mỗi ca kiểm thử
    await AppDatabase.instance.close();
  });

  test('Đối soát 500 bảng gom lượt gọi SQLite và giữ dữ liệu cục bộ', () async {
    final boards = List.generate(500, (index) {
      final id = 'board-$index';
      return BoardModel(id: id, title: id, ownerId: 'owner');
    });
    await dataSource.saveBoards(boards.take(499).toList());
    await dataSource.setStarred('board-0', true);
    await db.insert('local_columns', {
      'id': 'column',
      'board_id': 'board-0',
      'title': 'Cột',
      'position': 1,
    });
    await db.insert('local_sync_metadata', {
      'entity_key': 'revoked_board:board-0',
      'last_synced_at': '2026-11-13T00:00:00Z',
    });
    calls.clear();
    await dataSource.reconcileBoards([
      boards.first,
      ...boards.skip(2),
      boards.first.copyWith(title: 'Tên mới'),
    ]);
    final reconcileCalls = calls.length;

    final board = (await dataSource.getBoardById('board-0'))!;
    expect(board.title, 'Tên mới');
    expect(board.isStarred, isTrue);
    expect(await dataSource.getBoardById('board-1'), isNull);
    expect(await dataSource.getBoardById('board-499'), isNotNull);
    expect(await db.query('local_columns'), hasLength(1));
    printOnFailure('Số lượt gọi SQLite khi đối soát: $reconcileCalls');
    expect(reconcileCalls, lessThanOrEqualTo(10));
  });

  test(
    'Dashboard đếm thẻ hiện hành của từng bảng và cập nhật khi sửa/xóa offline',
    () async {
      for (final id in ['board-1', 'board-2', 'board-empty']) {
        await dataSource.saveBoard(
          BoardModel(id: id, title: id, ownerId: 'owner'),
        );
        await db.insert('local_columns', {
          'id': 'column-$id',
          'board_id': id,
          'title': 'Cột',
          'position': 1,
        });
      }
      for (final values in [
        ['c1', 'board-1', 0],
        ['c2', 'board-1', 1],
        ['c3', 'board-2', 1],
      ]) {
        await db.insert('local_cards', {
          'id': values[0],
          'board_id': values[1],
          'column_id': 'column-${values[1]}',
          'title': 'Thẻ thử',
          'position': 1,
          'is_completed': values[2],
        });
      }
      final first = {
        for (final board in await dataSource.getBoards()) board.id: board,
      };
      expect(first['board-1']!.totalTasks, 2);
      expect(first['board-1']!.doneTasks, 1);
      expect(first['board-2']!.totalTasks, 1);
      expect(first['board-empty']!.totalTasks, 0);
      await db.update(
        'local_cards',
        {'is_completed': 1},
        where: 'id = ?',
        whereArgs: ['c1'],
      );
      expect((await dataSource.getBoardById('board-1'))!.doneTasks, 2);
      await db.delete('local_cards', where: 'id = ?', whereArgs: ['c2']);
      final last = (await dataSource.getBoards()).firstWhere(
        (board) => board.id == 'board-1',
      );
      expect(last.totalTasks, 1);
      expect(last.doneTasks, 1);
    },
  );

  group('Kiểm thử CRUD Bảng Kanban (local_boards)', () {
    test(
      'Lưu một bảng và lấy lại thông tin chi tiết qua getBoardById',
      () async {
        // 1. Chuẩn bị: Dữ liệu bảng Kanban
        final board = BoardModel(
          id: 'board-1',
          title: 'Dự án KanbanFlow Mobile',
          description: 'Phát triển ứng dụng quản lý công việc',
          backgroundColor: '#6366F1',
          backgroundImage: 'https://example.com/bg.jpg',
          isPrivate: true,
          isArchived: false,
          ownerId: 'user-owner-1',
          createdAt: DateTime.utc(2026, 10, 25, 8, 0, 0),
          updatedAt: DateTime.utc(2026, 10, 25, 8, 30, 0),
        );

        // 2. Thực thi: Lưu bảng vào SQLite
        await dataSource.saveBoard(board);
        final retrieved = await dataSource.getBoardById('board-1');

        // 3. Kiểm chứng: Toàn bộ thông tin được lưu trữ chính xác
        expect(retrieved, isNotNull);
        expect(retrieved!.id, equals('board-1'));
        expect(retrieved.title, equals('Dự án KanbanFlow Mobile'));
        expect(
          retrieved.description,
          equals('Phát triển ứng dụng quản lý công việc'),
        );
        expect(retrieved.backgroundColor, equals('#6366F1'));
        expect(retrieved.backgroundImage, equals('https://example.com/bg.jpg'));
        expect(retrieved.isPrivate, isTrue);
        expect(retrieved.isArchived, isFalse);
        expect(retrieved.ownerId, equals('user-owner-1'));
        expect(
          retrieved.createdAt,
          equals(DateTime.utc(2026, 10, 25, 8, 0, 0)),
        );
        expect(
          retrieved.updatedAt,
          equals(DateTime.utc(2026, 10, 25, 8, 30, 0)),
        );
      },
    );

    test('getBoardById trả về null khi id không tồn tại', () async {
      final retrieved = await dataSource.getBoardById('board-non-existent');
      expect(retrieved, isNull);
    });

    test('Lưu danh sách bảng hàng loạt và lấy danh sách sắp xếp theo created_at DESC', () async {
      // 1. Chuẩn bị: Tạo 3 bảng với thời gian tạo khác nhau
      final b1 = BoardModel(
        id: 'board-old',
        title: 'Bảng Cũ',
        ownerId: 'user-1',
        createdAt: DateTime.utc(2026, 10, 20, 10, 0, 0),
      );
      final b2 = BoardModel(
        id: 'board-middle',
        title: 'Bảng Trung Bình',
        ownerId: 'user-1',
        createdAt: DateTime.utc(2026, 10, 22, 10, 0, 0),
      );
      final b3 = BoardModel(
        id: 'board-new',
        title: 'Bảng Mới Nhất',
        ownerId: 'user-1',
        createdAt: DateTime.utc(2026, 10, 25, 10, 0, 0),
      );

      // 2. Thực thi: Lưu hàng loạt
      await dataSource.saveBoards([b1, b2, b3]);
      final boards = await dataSource.getBoards();

      // 3. Kiểm chứng: Danh sách trả về đủ 3 bảng và sắp xếp theo created_at giảm dần
      expect(boards.length, equals(3));
      expect(boards[0].id, equals('board-new'));
      expect(boards[1].id, equals('board-middle'));
      expect(boards[2].id, equals('board-old'));
    });

    test('Lọc bảng theo trạng thái isArchived qua getBoards', () async {
      final activeBoard = BoardModel(
        id: 'board-active',
        title: 'Bảng Đang Hoạt Động',
        ownerId: 'user-1',
        isArchived: false,
        createdAt: DateTime.utc(2026, 10, 25, 9, 0, 0),
      );
      final archivedBoard = BoardModel(
        id: 'board-archived',
        title: 'Bảng Đã Lưu Trữ',
        ownerId: 'user-1',
        isArchived: true,
        createdAt: DateTime.utc(2026, 10, 25, 9, 30, 0),
      );

      await dataSource.saveBoards([activeBoard, archivedBoard]);

      final activeList = await dataSource.getBoards(isArchived: false);
      expect(activeList.length, equals(1));
      expect(activeList.first.id, equals('board-active'));

      final archivedList = await dataSource.getBoards(isArchived: true);
      expect(archivedList.length, equals(1));
      expect(archivedList.first.id, equals('board-archived'));
    });

    test(
      'Cập nhật đè bảng đã tồn tại thông qua saveBoard bảo toàn các trường mới',
      () async {
        final initialBoard = BoardModel(
          id: 'board-update-test',
          title: 'Tiêu đề ban đầu',
          ownerId: 'user-1',
          backgroundColor: '#000000',
        );
        await dataSource.saveBoard(initialBoard);

        final updatedBoard = initialBoard.copyWith(
          title: 'Tiêu đề đã sửa đổi',
          backgroundColor: '#FFFFFF',
        );
        await dataSource.saveBoard(updatedBoard);

        final retrieved = await dataSource.getBoardById('board-update-test');
        expect(retrieved, isNotNull);
        expect(retrieved!.title, equals('Tiêu đề đã sửa đổi'));
        expect(retrieved.backgroundColor, equals('#FFFFFF'));
      },
    );

    test('Cập nhật bảng không làm mất mát các thực thể con phụ thuộc (Upsert bảo toàn CASCADE)', () async {
      final board = BoardModel(
        id: 'board-safe-upsert',
        title: 'Bảng Ban Đầu',
        ownerId: 'user-1',
      );
      await dataSource.saveBoard(board);

      // Thêm cột con và nhãn con phụ thuộc khóa ngoại bảng
      await db.insert(AppDatabase.tableColumns, {
        'id': 'col-safe-1',
        'board_id': 'board-safe-upsert',
        'title': 'Cột Phụ Thuộc',
        'position': 1000.0,
      });

      await dataSource.saveLabels('board-safe-upsert', [
        LabelModel(
          id: 'label-safe-1',
          boardId: 'board-safe-upsert',
          name: 'Nhãn An Toàn',
          colorHex: '#6366F1',
        ),
      ]);

      // Cập nhật lại bảng bằng saveBoard
      await dataSource.saveBoard(
        board.copyWith(title: 'Bảng Đã Đổi Tên An Toàn'),
      );

      // Kiểm chứng cột và nhãn con không bị xóa do CASCADE
      final columns = await db.query(
        AppDatabase.tableColumns,
        where: 'board_id = ?',
        whereArgs: ['board-safe-upsert'],
      );
      final labels = await dataSource.getLabels('board-safe-upsert');

      expect(columns.length, equals(1));
      expect(labels.length, equals(1));
    });

    test('Xóa bảng qua deleteBoard', () async {
      final board = BoardModel(
        id: 'board-delete-test',
        title: 'Bảng để xóa',
        ownerId: 'user-1',
      );
      await dataSource.saveBoard(board);

      expect(await dataSource.getBoardById('board-delete-test'), isNotNull);

      await dataSource.deleteBoard('board-delete-test');
      expect(await dataSource.getBoardById('board-delete-test'), isNull);
    });
  });

  group(
    'Kiểm thử Quản lý Thành viên Bảng (local_board_members & local_profiles)',
    () {
      test('saveMembers tự động chèn profile và lấy đầy đủ thông tin profile qua getMembers', () async {
        // 1. Chuẩn bị: Tạo bảng cha trước để thỏa mãn khóa ngoại
        final board = BoardModel(
          id: 'board-members-test',
          title: 'Bảng Thành Viên',
          ownerId: 'user-owner',
        );
        await dataSource.saveBoard(board);

        final members = [
          BoardMemberModel(
            id: 'bm-1',
            boardId: 'board-members-test',
            userId: 'user-1',
            role: 'ADMIN',
            joinedAt: DateTime.utc(2026, 10, 25, 7, 0, 0),
            email: 'admin@kanbanflow.vn',
            fullName: 'Nguyễn Văn Quản Trị',
            avatarUrl: 'https://example.com/avatar1.png',
          ),
          BoardMemberModel(
            id: 'bm-2',
            boardId: 'board-members-test',
            userId: 'user-2',
            role: 'MEMBER',
            joinedAt: DateTime.utc(2026, 10, 25, 8, 0, 0),
            email: 'dev@kanbanflow.vn',
            fullName: 'Trần Văn Lập Trình',
            avatarUrl: 'https://example.com/avatar2.png',
          ),
        ];

        // 2. Thực thi: Lưu danh sách thành viên
        await dataSource.saveMembers('board-members-test', members);
        final retrievedMembers = await dataSource.getMembers(
          'board-members-test',
        );

        // 3. Kiểm chứng: Kiểm tra số lượng và thông tin profile được JOIN thành công
        expect(retrievedMembers.length, equals(2));

        final m1 = retrievedMembers.firstWhere((m) => m.userId == 'user-1');
        expect(m1.role, equals('ADMIN'));
        expect(m1.email, equals('admin@kanbanflow.vn'));
        expect(m1.fullName, equals('Nguyễn Văn Quản Trị'));
        expect(m1.avatarUrl, equals('https://example.com/avatar1.png'));

        final m2 = retrievedMembers.firstWhere((m) => m.userId == 'user-2');
        expect(m2.role, equals('MEMBER'));
        expect(m2.email, equals('dev@kanbanflow.vn'));
        expect(m2.fullName, equals('Trần Văn Lập Trình'));

        // Kiểm tra bảng local_profiles đã chứa 2 hồ sơ
        final profilesInDb = await db.query(AppDatabase.tableProfiles);
        expect(profilesInDb.length, equals(2));
      });

      test(
        'getMembers trả về danh sách rỗng khi bảng không có thành viên',
        () async {
          final members = await dataSource.getMembers('board-empty');
          expect(members, isEmpty);
        },
      );
    },
  );

  group('Kiểm thử Quản lý Nhãn phân loại (local_labels)', () {
    test('saveLabels, getLabels và deleteLabel hoạt động chính xác', () async {
      // 1. Chuẩn bị: Tạo bảng cha
      final board = BoardModel(
        id: 'board-label-test',
        title: 'Bảng Nhãn',
        ownerId: 'user-1',
      );
      await dataSource.saveBoard(board);

      final labels = [
        LabelModel(
          id: 'label-1',
          boardId: 'board-label-test',
          name: 'Khẩn Cấp',
          colorHex: '#EF4444',
          createdAt: DateTime.utc(2026, 10, 25, 8, 0, 0),
        ),
        LabelModel(
          id: 'label-2',
          boardId: 'board-label-test',
          name: 'Tính Năng Mới',
          colorHex: '#3B82F6',
          createdAt: DateTime.utc(2026, 10, 25, 8, 10, 0),
        ),
      ];

      // 2. Thực thi: Lưu danh sách nhãn
      await dataSource.saveLabels('board-label-test', labels);
      final retrievedLabels = await dataSource.getLabels('board-label-test');

      // 3. Kiểm chứng
      expect(retrievedLabels.length, equals(2));
      expect(retrievedLabels.any((l) => l.name == 'Khẩn Cấp'), isTrue);
      expect(retrievedLabels.any((l) => l.name == 'Tính Năng Mới'), isTrue);

      // Thực thi: Xóa 1 nhãn
      await dataSource.deleteLabel('label-1');
      final remainingLabels = await dataSource.getLabels('board-label-test');

      // Kiểm chứng
      expect(remainingLabels.length, equals(1));
      expect(remainingLabels.first.id, equals('label-2'));
    });
  });

  group('Kiểm thử Ràng buộc Xóa Lan truyền (ON DELETE CASCADE)', () {
    test(
      'Xóa bảng sẽ tự động xóa sạch toàn bộ thành viên và nhãn thuộc bảng đó',
      () async {
        // 1. Chuẩn bị: Tạo bảng, thành viên và nhãn
        final board = BoardModel(
          id: 'board-cascade-test',
          title: 'Bảng Kiểm Thử Xóa Lan Truyền',
          ownerId: 'user-1',
        );
        await dataSource.saveBoard(board);

        await dataSource.saveMembers('board-cascade-test', [
          BoardMemberModel(
            id: 'bm-cascade-1',
            boardId: 'board-cascade-test',
            userId: 'user-cascade-1',
            role: 'ADMIN',
            fullName: 'Người Dùng Lan Truyền',
          ),
        ]);

        await dataSource.saveLabels('board-cascade-test', [
          LabelModel(
            id: 'label-cascade-1',
            boardId: 'board-cascade-test',
            name: 'Nhãn Lan Truyền',
            colorHex: '#10B981',
          ),
        ]);

        // Kiểm tra dữ liệu trước khi xóa
        expect(
          (await dataSource.getMembers('board-cascade-test')).length,
          equals(1),
        );
        expect(
          (await dataSource.getLabels('board-cascade-test')).length,
          equals(1),
        );

        // 2. Thực thi: Xóa bảng
        await dataSource.deleteBoard('board-cascade-test');

        // 3. Kiểm chứng: Toàn bộ dữ liệu con đã bị SQLite cascade xóa sạch
        expect(await dataSource.getBoardById('board-cascade-test'), isNull);
        expect(await dataSource.getMembers('board-cascade-test'), isEmpty);
        expect(await dataSource.getLabels('board-cascade-test'), isEmpty);
      },
    );
  });
}

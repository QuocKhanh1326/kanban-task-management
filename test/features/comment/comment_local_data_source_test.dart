import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:taks_management_kanban/core/database/app_database.dart';
import 'package:taks_management_kanban/features/board/data/datasources/board_local_data_source.dart';
import 'package:taks_management_kanban/features/board/data/datasources/card_local_data_source.dart';
import 'package:taks_management_kanban/features/board/data/models/board_model.dart';
import 'package:taks_management_kanban/features/board/data/models/card_model.dart';
import 'package:taks_management_kanban/features/board/data/models/column_model.dart';
import 'package:taks_management_kanban/features/comment/data/datasources/comment_local_data_source.dart';
import 'package:taks_management_kanban/features/comment/data/models/comment_model.dart';

void main() {
  // Khởi tạo SQLite FFI engine cho môi trường kiểm thử headless
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late Database db;
  late CommentLocalDataSource dataSource;
  late CardLocalDataSource cardDataSource;
  late BoardLocalDataSource boardDataSource;

  const testBoardId = 'board-comm-test';
  const testColumnId = 'col-comm-test';
  const testCardId = 'card-comm-test';

  setUp(() async {
    // Mở cơ sở dữ liệu in-memory độc lập cho từng ca kiểm thử
    db = await AppDatabase.instance.openAppDatabase(path: inMemoryDatabasePath);
    dataSource = CommentLocalDataSource(database: db);
    cardDataSource = CardLocalDataSource(database: db);
    boardDataSource = BoardLocalDataSource(database: db);

    // Tạo các thực thể cha để thỏa mãn ràng buộc khóa ngoại
    await boardDataSource.saveBoard(
      const BoardModel(
        id: testBoardId,
        title: 'Bảng Bình Luận',
        ownerId: 'user-owner',
      ),
    );

    await cardDataSource.saveColumn(
      const ColumnModel(
        id: testColumnId,
        boardId: testBoardId,
        title: 'Cột Bình Luận',
        position: 1000.0,
      ),
    );

    await cardDataSource.saveCard(
      const CardModel(
        id: testCardId,
        columnId: testColumnId,
        boardId: testBoardId,
        title: 'Thẻ Thảo Luận',
        position: 100.0,
      ),
    );
  });

  tearDown(() async {
    // Đóng kết nối và giải phóng bộ nhớ CSDL sau mỗi ca kiểm thử
    await AppDatabase.instance.close();
  });

  group('Kiểm thử CRUD Bình luận (local_comments & local_profiles)', () {
    test('saveComment lưu bình luận và getComments lấy kèm thông tin người dùng qua JOIN', () async {
      // 1. Chuẩn bị: Bình luận có đầy đủ thông tin tác giả
      final comment = CommentModel(
        id: 'comment-1',
        cardId: testCardId,
        userId: 'user-commenter-1',
        content: 'Bình luận đầu tiên về tính năng này!',
        createdAt: DateTime.utc(2026, 10, 25, 9, 0, 0),
        userName: 'Phạm Thị Bình Luận',
        userAvatar: 'https://example.com/avatar_comm.png',
        userEmail: 'commenter@kanbanflow.vn',
      );

      // 2. Thực thi: Lưu bình luận vào SQLite
      await dataSource.saveComment(comment);
      final comments = await dataSource.getComments(testCardId);

      // 3. Kiểm chứng: Bình luận và thông tin tác giả được nạp đầy đủ
      expect(comments.length, equals(1));
      final retrieved = comments.first;
      expect(retrieved.id, equals('comment-1'));
      expect(retrieved.cardId, equals(testCardId));
      expect(retrieved.userId, equals('user-commenter-1'));
      expect(retrieved.content, equals('Bình luận đầu tiên về tính năng này!'));
      expect(retrieved.createdAt, equals(DateTime.utc(2026, 10, 25, 9, 0, 0)));
      expect(retrieved.userName, equals('Phạm Thị Bình Luận'));
      expect(
        retrieved.userAvatar,
        equals('https://example.com/avatar_comm.png'),
      );
      expect(retrieved.userEmail, equals('commenter@kanbanflow.vn'));

      // Kiểm tra bảng local_profiles đã tự động chứa profile của tác giả
      final profiles = await db.query(
        AppDatabase.tableProfiles,
        where: 'id = ?',
        whereArgs: ['user-commenter-1'],
      );
      expect(profiles.length, equals(1));
      expect(profiles.first['full_name'], equals('Phạm Thị Bình Luận'));
    });

    test('saveComments lưu hàng loạt và getComments sắp xếp theo created_at tăng dần (ASC)', () async {
      // 1. Chuẩn bị: Tạo 3 bình luận với thời gian khác nhau
      final c1 = CommentModel(
        id: 'comm-t3',
        cardId: testCardId,
        userId: 'user-1',
        content: 'Bình luận muộn nhất',
        createdAt: DateTime.utc(2026, 10, 25, 10, 0, 0),
      );
      final c2 = CommentModel(
        id: 'comm-t1',
        cardId: testCardId,
        userId: 'user-2',
        content: 'Bình luận sớm nhất',
        createdAt: DateTime.utc(2026, 10, 25, 8, 0, 0),
      );
      final c3 = CommentModel(
        id: 'comm-t2',
        cardId: testCardId,
        userId: 'user-1',
        content: 'Bình luận ở giữa',
        createdAt: DateTime.utc(2026, 10, 25, 9, 0, 0),
      );

      // 2. Thực thi: Lưu danh sách bình luận
      await dataSource.saveComments(testCardId, [c1, c2, c3]);
      final retrieved = await dataSource.getComments(testCardId);

      // 3. Kiểm chứng: Danh sách trả về được sắp xếp theo created_at tăng dần
      expect(retrieved.length, equals(3));
      expect(retrieved[0].id, equals('comm-t1'));
      expect(retrieved[1].id, equals('comm-t2'));
      expect(retrieved[2].id, equals('comm-t3'));
    });

    test('Cập nhật nội dung bình luận qua saveComment', () async {
      final comment = CommentModel(
        id: 'comm-update-test',
        cardId: testCardId,
        userId: 'user-1',
        content: 'Nội dung ban đầu',
        createdAt: DateTime.utc(2026, 10, 25, 8, 0, 0),
      );
      await dataSource.saveComment(comment);

      await dataSource.saveComment(
        comment.copyWith(content: 'Nội dung đã chỉnh sửa'),
      );

      final comments = await dataSource.getComments(testCardId);
      final updated = comments.firstWhere((c) => c.id == 'comm-update-test');
      expect(updated.content, equals('Nội dung đã chỉnh sửa'));
    });

    test('deleteComment xóa thành công bình luận khỏi SQLite', () async {
      final comment = CommentModel(
        id: 'comm-to-delete',
        cardId: testCardId,
        userId: 'user-1',
        content: 'Bình luận cần xóa',
        createdAt: DateTime.utc(2026, 10, 25, 8, 0, 0),
      );
      await dataSource.saveComment(comment);
      expect((await dataSource.getComments(testCardId)).length, equals(1));

      // Xóa bình luận
      await dataSource.deleteComment('comm-to-delete');
      expect((await dataSource.getComments(testCardId)).isEmpty, isTrue);
    });

    test(
      'getComments trả về danh sách rỗng khi thẻ không có bình luận',
      () async {
        final comments = await dataSource.getComments('card-no-comments');
        expect(comments, isEmpty);
      },
    );
  });

  group(
    'Kiểm thử Ràng buộc Xóa Lan truyền (CASCADE từ thẻ xuống bình luận)',
    () {
      test(
        'Xóa thẻ cha sẽ tự động xóa sạch toàn bộ bình luận thuộc thẻ đó',
        () async {
          // 1. Chuẩn bị: Thêm 2 bình luận vào thẻ
          await dataSource.saveComments(testCardId, [
            CommentModel(
              id: 'comm-cas-1',
              cardId: testCardId,
              userId: 'user-1',
              content: 'Bình luận lan truyền 1',
              createdAt: DateTime.utc(2026, 10, 25, 8, 0, 0),
            ),
            CommentModel(
              id: 'comm-cas-2',
              cardId: testCardId,
              userId: 'user-2',
              content: 'Bình luận lan truyền 2',
              createdAt: DateTime.utc(2026, 10, 25, 8, 30, 0),
            ),
          ]);

          expect((await dataSource.getComments(testCardId)).length, equals(2));

          // 2. Thực thi: Xóa thẻ cha
          await cardDataSource.deleteCard(testCardId);

          // 3. Kiểm chứng: Toàn bộ bình luận của thẻ bị cascade xóa sạch
          expect((await dataSource.getComments(testCardId)).isEmpty, isTrue);
          final rawComments = await db.query(
            AppDatabase.tableComments,
            where: 'card_id = ?',
            whereArgs: [testCardId],
          );
          expect(rawComments, isEmpty);
        },
      );
    },
  );
}

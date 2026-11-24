import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
// Bộ quan sát dùng cùng thư viện SQLite do FFI cung cấp, chỉ phục vụ kiểm thử.
// ignore: depend_on_referenced_packages
import 'package:sqflite_common/sqflite_logger.dart';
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
  late Database db;
  late CardLocalDataSource cards;
  final calls = <String>[];
  CardModel card(String id) => CardModel(
    id: id,
    boardId: 'b',
    columnId: 'col',
    title: 'Thẻ $id',
    position: 1,
  );

  setUp(() async {
    sqfliteFfiInit();
    // Chỉ dùng API quan sát thử nghiệm để đếm lượt gọi, không đưa vào ứng dụng.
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
    cards = CardLocalDataSource(database: db);
    await BoardLocalDataSource(database: db)
        .saveBoard(const BoardModel(id: 'b', title: 'Bảng thử', ownerId: 'u'));
    await cards.saveColumn(
      const ColumnModel(id: 'col', boardId: 'b', title: 'Cột thử', position: 1),
    );
    calls.clear();
  });
  tearDown(() => AppDatabase.instance.close());

  test('Ghi 500 thẻ không tạo hàng nghìn lượt gọi SQLite riêng', () async {
    await cards.saveCards('b', List.generate(500, (i) => card('c$i')));
    final writes = calls.length;
    debugPrint('Lượt gọi SQLite để ghi 500 thẻ: $writes');
    expect((await cards.getCards('b')).length, 500);
    // Đo lượt qua cầu nối, không dùng ngưỡng thời gian phụ thuộc máy chạy test.
    expect(writes, lessThanOrEqualTo(10));
  });

  test(
    'Ghi lại snapshot giữ quan hệ thẻ, nhãn dùng chung và hồ sơ đã biết',
    () async {
      const label = LabelModel(
        id: 'l',
        boardId: 'b',
        name: 'Nhãn',
        colorHex: '#123456',
      );
      final first = card('c1').copyWith(
        labels: [label],
        subtasks: const [
          SubtaskModel(id: 's', cardId: 'c1', title: 'Việc phụ', position: 1),
        ],
        assignees: const [
          {'id': 'u', 'name': 'Tên đã lưu', 'avatar': 'ảnh-đã-lưu'},
        ],
      );
      final second = card('c2').copyWith(labels: [label]);
      await cards.saveCards('b', [first, second]);
      await db.insert('local_comments', {
        'id': 'comment',
        'card_id': 'c1',
        'user_id': 'u',
        'content': 'Nội dung',
        'created_at': '2026-11-07T00:00:00Z',
      });
      await cards.saveCards('b', [
        first.copyWith(
          title: 'Tên mới',
          assignees: const [
            {'id': 'u'},
          ],
        ),
        second,
      ]);
      final saved = (await cards.getCardById('c1'))!;
      expect(saved.title, 'Tên mới');
      expect(saved.subtasks.single.id, 's');
      expect(saved.labels.single.id, 'l');
      expect(saved.assignees.single['name'], 'Tên đã lưu');
      expect(saved.assignees.single['avatar'], 'ảnh-đã-lưu');
      expect((await cards.getCardById('c2'))!.labels.single.id, 'l');
      expect((await db.query('local_comments')).single['content'], 'Nội dung');
      expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    },
  );

  test('Một thẻ vi phạm khóa ngoại hoàn tác toàn bộ lượt ghi', () async {
    await cards.saveCard(card('c1'));
    await expectLater(
      cards.saveCards('b', [
        card('c1').copyWith(title: 'Không được lưu'),
        card('c2'),
        card('bad').copyWith(columnId: 'không-tồn-tại'),
      ]),
      throwsA(isA<DatabaseException>()),
    );
    expect((await cards.getCardById('c1'))!.title, 'Thẻ c1');
    expect(await cards.getCardById('c2'), isNull);
    expect(await cards.getCardById('bad'), isNull);
  });
}

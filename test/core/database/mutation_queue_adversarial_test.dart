import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:taks_management_kanban/core/database/app_database.dart';
import 'package:taks_management_kanban/features/board/data/sync/mutation_queue_local_data_source.dart';
import 'package:taks_management_kanban/features/board/data/sync/mutation_types.dart';

void main() {
  // Khởi tạo SQLite FFI engine cho môi trường kiểm thử đối kháng headless
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late Database db;
  late MutationQueueLocalDataSource dataSource;

  setUp(() async {
    // Mở cơ sở dữ liệu in-memory độc lập cho từng kịch bản kiểm thử đối kháng
    db = await AppDatabase.instance.openAppDatabase(path: inMemoryDatabasePath);
    dataSource = MutationQueueLocalDataSource(database: db);
  });

  tearDown(() async {
    // Đóng và giải phóng vùng nhớ CSDL sau mỗi kịch bản
    await AppDatabase.instance.close();
  });

  group('Nhóm 1: Chuỗi thao tác phức tạp đan xen (Complex Interleaved Mutations)', () {
    test('TC_ADV_QUEUE_001: Chuỗi tạo rồi xóa offline: create -> move -> update -> update -> delete -> Hàng đợi sạch 100% không sót request rác', () async {
      // 1. Arrange: Định danh thẻ tạo ngoại tuyến
      const entityId = 'card-adv-interleaved-001';

      // 2. Act: Thực hiện chuỗi đan xen phức tạp
      // Bước 1: Tạo thẻ offline
      await dataSource.enqueueMutation(
        entityId: entityId,
        type: MutationType.createCard,
        payload: {
          'title': 'Thẻ ban đầu',
          'column_id': 'col-1',
          'position': 1000.0,
        },
      );

      // Bước 2: Kéo thẻ sang cột khác
      await dataSource.enqueueMutation(
        entityId: entityId,
        type: MutationType.moveCard,
        payload: {'column_id': 'col-2', 'position': 2000.0},
      );

      // Bước 3: Sửa tiêu đề thẻ
      await dataSource.enqueueMutation(
        entityId: entityId,
        type: MutationType.updateCard,
        payload: {'title': 'Thẻ đã đổi tên lần 1'},
      );

      // Bước 4: Sửa tiếp mô tả và hạn chót
      await dataSource.enqueueMutation(
        entityId: entityId,
        type: MutationType.updateCard,
        payload: {
          'description': 'Mô tả chi tiết bổ sung',
          'due_date': '2026-11-30T10:00:00.000Z',
        },
      );

      // Xác nhận trước khi xóa: chỉ tồn tại duy nhất 1 dòng createCard
      final beforeDelete = await dataSource.getPendingMutations();
      expect(beforeDelete.length, equals(1));
      expect(beforeDelete.first.mutationType, equals('createCard'));
      expect(
        beforeDelete.first.payloadMap['title'],
        equals('Thẻ đã đổi tên lần 1'),
      );
      expect(beforeDelete.first.payloadMap['column_id'], equals('col-2'));
      expect(beforeDelete.first.payloadMap['position'], equals(2000.0));
      expect(
        beforeDelete.first.payloadMap['description'],
        equals('Mô tả chi tiết bổ sung'),
      );

      // Bước 5: Người dùng bấm xóa thẻ khi vẫn offline
      await dataSource.enqueueMutation(
        entityId: entityId,
        type: MutationType.deleteCard,
        payload: {},
      );

      // 3. Assert: Toàn bộ hàng đợi sạch 100%, 0 bản ghi mồ côi
      final afterDelete = await dataSource.getPendingMutations();
      expect(afterDelete, isEmpty);
      expect(await dataSource.getPendingCount(), equals(0));

      final rawRows = await db.query(
        AppDatabase.tablePendingMutations,
        where: 'entity_id = ?',
        whereArgs: [entityId],
      );
      expect(rawRows, isEmpty);
    });

    test('TC_ADV_QUEUE_002: Chuỗi phức tạp trên thực thể máy chủ: move -> update -> move -> update -> delete -> Chỉ còn duy nhất 1 dòng deleteCard', () async {
      // 1. Arrange: Thẻ đã tồn tại trên máy chủ (không có createCard pending)
      const entityId = 'card-server-interleaved-002';

      // 2. Act: Thực hiện chuỗi đan xen kéo và sửa rồi xóa
      await dataSource.enqueueMutation(
        entityId: entityId,
        type: MutationType.moveCard,
        payload: {'column_id': 'col-1', 'position': 1000.0},
      );
      await dataSource.enqueueMutation(
        entityId: entityId,
        type: MutationType.updateCard,
        payload: {'title': 'Sửa tiêu đề 1'},
      );
      await dataSource.enqueueMutation(
        entityId: entityId,
        type: MutationType.moveCard,
        payload: {'column_id': 'col-3', 'position': 3000.0},
      );
      await dataSource.enqueueMutation(
        entityId: entityId,
        type: MutationType.updateCard,
        payload: {'description': 'Sửa mô tả 2'},
      );

      // Trước khi xóa: kiểm tra có 2 dòng (1 moveCard đã cập nhật và 1 updateCard đã merge)
      final beforeDelete = await dataSource.getPendingMutations();
      expect(beforeDelete.length, equals(2));

      // Thực hiện xóa thẻ
      await dataSource.enqueueMutation(
        entityId: entityId,
        type: MutationType.deleteCard,
        payload: {},
      );

      // 3. Assert: 2 dòng cũ bị hủy bỏ hoàn toàn, chỉ còn đúng 1 dòng deleteCard
      final afterDelete = await dataSource.getPendingMutations();
      expect(afterDelete.length, equals(1));
      expect(afterDelete.first.entityId, equals(entityId));
      expect(afterDelete.first.mutationType, equals('deleteCard'));
      expect(await dataSource.getPendingCount(), equals(1));

      final rawRows = await db.query(
        AppDatabase.tablePendingMutations,
        where: 'entity_id = ?',
        whereArgs: [entityId],
      );
      expect(rawRows.length, equals(1));
      expect(rawRows.first['mutation_type'], equals('deleteCard'));
    });

    test('TC_ADV_QUEUE_003: Chuỗi tạo offline kèm nhiều lần kéo và sửa xen kẽ không xóa -> Giữ đúng 1 dòng createCard tích hợp toàn diện', () async {
      // 1. Arrange
      const entityId = 'card-offline-lifecycle-003';

      // 2. Act: create -> move -> update -> move -> update
      await dataSource.enqueueMutation(
        entityId: entityId,
        type: MutationType.createCard,
        payload: {'title': 'Bản thảo', 'column_id': 'col-1', 'position': 100.0},
      );
      await dataSource.enqueueMutation(
        entityId: entityId,
        type: MutationType.moveCard,
        payload: {'column_id': 'col-2', 'position': 500.0},
      );
      await dataSource.enqueueMutation(
        entityId: entityId,
        type: MutationType.updateCard,
        payload: {'title': 'Tiêu đề chính thức', 'priority': 'HIGH'},
      );
      await dataSource.enqueueMutation(
        entityId: entityId,
        type: MutationType.moveCard,
        payload: {'column_id': 'col-4', 'position': 999.0},
      );
      await dataSource.enqueueMutation(
        entityId: entityId,
        type: MutationType.updateCard,
        payload: {'description': 'Mô tả hoàn chỉnh', 'is_completed': false},
      );

      // 3. Assert: Chỉ có 1 bản ghi createCard duy nhất với payload cuối cùng
      final list = await dataSource.getPendingMutations();
      expect(list.length, equals(1));
      expect(list.first.entityId, equals(entityId));
      expect(list.first.mutationType, equals('createCard'));

      final payload = list.first.payloadMap;
      expect(payload['title'], equals('Tiêu đề chính thức'));
      expect(payload['column_id'], equals('col-4'));
      expect(payload['position'], equals(999.0));
      expect(payload['priority'], equals('HIGH'));
      expect(payload['description'], equals('Mô tả hoàn chỉnh'));
      expect(payload['is_completed'], equals(false));

      // Kiểm tra trong CSDL vật lý không có dòng nào khác
      final rawCount =
          Sqflite.firstIntValue(
            await db.rawQuery(
              'SELECT COUNT(*) FROM ${AppDatabase.tablePendingMutations} WHERE entity_id = ?;',
              [entityId],
            ),
          ) ??
          0;
      expect(rawCount, equals(1));
    });
  });

  group('Nhóm 2: Thử nghiệm kéo thẻ 10 lần liên tiếp giữa nhiều cột (10 Consecutive Move Compaction Stress)', () {
    test('TC_ADV_QUEUE_004: Kéo thẻ máy chủ 10 lần liên tiếp qua 5 cột khác nhau -> Duy trì duy nhất 1 dòng moveCard với vị trí thứ 10', () async {
      // 1. Arrange: Thẻ trên máy chủ
      const entityId = 'card-server-drag-10-times';
      final columns = ['col-A', 'col-B', 'col-C', 'col-D', 'col-E'];

      // 2. Act: Thực hiện kéo thẻ 10 lần liên tiếp qua các cột luân phiên
      for (var i = 1; i <= 10; i++) {
        final targetCol = columns[(i - 1) % columns.length];
        final targetPos = (i * 1000.0);
        await dataSource.enqueueMutation(
          entityId: entityId,
          type: MutationType.moveCard,
          payload: {
            'column_id': targetCol,
            'position': targetPos,
            'move_index': i,
          },
        );
      }

      // 3. Assert: Hàng đợi SQLite chỉ chứa duy nhất 1 dòng mang thông số lần thứ 10
      final list = await dataSource.getPendingMutations();
      expect(list.length, equals(1));
      expect(list.first.entityId, equals(entityId));
      expect(list.first.mutationType, equals('moveCard'));

      final payload = list.first.payloadMap;
      // Lần thứ 10: index 10, (10-1) % 5 = 4 -> col-E, position = 10000.0
      expect(payload['column_id'], equals('col-E'));
      expect(payload['position'], equals(10000.0));
      expect(payload['move_index'], equals(10));

      // Kiểm tra CSDL vật lý
      final rawRows = await db.query(
        AppDatabase.tablePendingMutations,
        where: 'entity_id = ?',
        whereArgs: [entityId],
      );
      expect(rawRows.length, equals(1));
    });

    test('TC_ADV_QUEUE_005: Kéo thẻ tạo offline 10 lần liên tiếp -> Duy trì duy nhất 1 dòng createCard với thông số cột thứ 10', () async {
      // 1. Arrange: Thẻ tạo offline
      const entityId = 'card-offline-drag-10-times';
      await dataSource.enqueueMutation(
        entityId: entityId,
        type: MutationType.createCard,
        payload: {
          'title': 'Thẻ di chuyển liên tục',
          'column_id': 'col-init',
          'position': 0.0,
        },
      );

      final columns = ['col-1', 'col-2', 'col-3', 'col-4', 'col-5'];

      // 2. Act: Kéo thẻ 10 lần
      for (var i = 1; i <= 10; i++) {
        final targetCol = columns[(i - 1) % columns.length];
        final targetPos = (i * 250.0);
        await dataSource.enqueueMutation(
          entityId: entityId,
          type: MutationType.moveCard,
          payload: {'column_id': targetCol, 'position': targetPos},
        );
      }

      // 3. Assert: Vẫn là 1 dòng createCard duy nhất, cột và vị trí khớp lần kéo thứ 10
      final list = await dataSource.getPendingMutations();
      expect(list.length, equals(1));
      expect(list.first.entityId, equals(entityId));
      expect(list.first.mutationType, equals('createCard'));

      final payload = list.first.payloadMap;
      expect(payload['title'], equals('Thẻ di chuyển liên tục'));
      expect(payload['column_id'], equals('col-5'));
      expect(payload['position'], equals(2500.0));
    });
  });

  group('Nhóm 3: Thử nghiệm gộp thuộc tính với key JSON lồng nhau, payload rỗng & tiếng Việt', () {
    test('TC_ADV_QUEUE_006: Gộp thuộc tính khi payload ban đầu có dữ liệu, payload cập nhật rỗng {} -> Không mất dữ liệu cũ, không lỗi', () async {
      // 1. Arrange
      const entityId = 'card-empty-payload-test';
      await dataSource.enqueueMutation(
        entityId: entityId,
        type: MutationType.updateCard,
        payload: {'title': 'Tiêu đề gốc', 'position': 1234.0},
      );

      // 2. Act: Gửi payload rỗng {}
      await dataSource.enqueueMutation(
        entityId: entityId,
        type: MutationType.updateCard,
        payload: {},
      );

      // 3. Assert: Dữ liệu ban đầu được bảo toàn nguyên vẹn
      final list = await dataSource.getPendingMutations();
      expect(list.length, equals(1));
      final payload = list.first.payloadMap;
      expect(payload['title'], equals('Tiêu đề gốc'));
      expect(payload['position'], equals(1234.0));
    });

    test('TC_ADV_QUEUE_007: Gộp thuộc tính khi payload ban đầu rỗng {}, payload cập nhật có dữ liệu -> Thuộc tính mới được thêm thành công', () async {
      // 1. Arrange
      const entityId = 'card-initial-empty-payload';
      await dataSource.enqueueMutation(
        entityId: entityId,
        type: MutationType.updateCard,
        payload: {},
      );

      // 2. Act: Cập nhật có dữ liệu
      await dataSource.enqueueMutation(
        entityId: entityId,
        type: MutationType.updateCard,
        payload: {'title': 'Tiêu đề bổ sung sau', 'is_completed': true},
      );

      // 3. Assert
      final list = await dataSource.getPendingMutations();
      expect(list.length, equals(1));
      final payload = list.first.payloadMap;
      expect(payload['title'], equals('Tiêu đề bổ sung sau'));
      expect(payload['is_completed'], equals(true));
    });

    test('TC_ADV_QUEUE_008: Gộp thuộc tính với key JSON lồng nhau (nested map/list) và các kiểu dữ liệu phong phú (bool, double, null, map, list)', () async {
      // 1. Arrange
      const entityId = 'card-rich-json-payload';
      await dataSource.enqueueMutation(
        entityId: entityId,
        type: MutationType.createCard,
        payload: {
          'title': 'Thẻ cấu trúc dữ liệu phong phú',
          'tags': ['quan_trong', 'khan_cap'],
          'metadata': {
            'author_info': {'name': 'Nguyễn Văn A', 'role': 'Lead'},
            'version': 1,
          },
          'is_flagged': true,
          'numeric_score': 98.75,
          'note': null,
        },
      );

      // 2. Act: Cập nhật lồng nhau và ghi đè
      await dataSource.enqueueMutation(
        entityId: entityId,
        type: MutationType.updateCard,
        payload: {
          'metadata': {
            'author_info': {'name': 'Nguyễn Văn A', 'role': 'Architect'},
            'version': 2,
          },
          'tags': ['quan_trong', 'khan_cap', 'da_thanh_tra'],
          'numeric_score': 100.0,
        },
      );

      // 3. Assert: Cấu trúc lồng nhau được giải mã và lưu trữ toàn vẹn
      final list = await dataSource.getPendingMutations();
      expect(list.length, equals(1));
      final payload = list.first.payloadMap;
      expect(payload['title'], equals('Thẻ cấu trúc dữ liệu phong phú'));
      expect(payload['is_flagged'], equals(true));
      expect(payload['numeric_score'], equals(100.0));
      expect(
        payload['tags'],
        equals(['quan_trong', 'khan_cap', 'da_thanh_tra']),
      );

      final metadata = payload['metadata'] as Map<String, dynamic>;
      expect(metadata['version'], equals(2));
      final authorInfo = metadata['author_info'] as Map<String, dynamic>;
      expect(authorInfo['role'], equals('Architect'));
    });

    test('TC_ADV_QUEUE_009: Chuỗi ký tự tiếng Việt có dấu 100% chuẩn ngữ pháp kèm ký tự đặc biệt -> Không bị hỏng UTF-8 hay JSON', () async {
      // 1. Arrange
      const entityId = 'card-vietnamese-encoding-test';
      const vietnameseTitle =
          'Công việc: Kiểm định đối kháng Hệ thống Hàng đợi Ngoại tuyến';
      const vietnameseDesc =
          'Mô tả có dấu: "Đã kiểm tra kỹ lưỡng" & các ký tự đặc biệt: <>&\'" \n\t/\\ 100% tiếng Việt';

      // 2. Act
      await dataSource.enqueueMutation(
        entityId: entityId,
        type: MutationType.createCard,
        payload: {'title': vietnameseTitle, 'description': vietnameseDesc},
      );

      // 3. Assert
      final list = await dataSource.getPendingMutations();
      expect(list.length, equals(1));
      final payload = list.first.payloadMap;
      expect(payload['title'], equals(vietnameseTitle));
      expect(payload['description'], equals(vietnameseDesc));

      // Kiểm tra truy vấn raw SQL
      final rawRow = (await db.query(
        AppDatabase.tablePendingMutations,
        where: 'entity_id = ?',
        whereArgs: [entityId],
      )).first;
      final rawPayload = rawRow['payload'] as String;
      final decoded = jsonDecode(rawPayload) as Map<String, dynamic>;
      expect(decoded['title'], equals(vietnameseTitle));
    });
  });

  group('Nhóm 4: Tính cô lập đa thực thể & Xác nhận không có bản ghi mồ côi (Multi-Entity & Zero Orphan Records)', () {
    test('TC_ADV_QUEUE_010: Thao tác đồng thời trên 5 thực thể độc lập với các kịch bản đối lập -> Không nhiễm chéo dữ liệu, 0 bản ghi mồ côi', () async {
      // 1. Arrange: 5 thực thể
      const id1 = 'card-entity-1'; // create -> delete (mong đợi: 0 dòng)
      const id2 = 'card-entity-2'; // move 10 lần (mong đợi: 1 dòng move)
      const id3 = 'card-entity-3'; // update 5 lần (mong đợi: 1 dòng update)
      const id4 =
          'card-entity-4'; // create -> update 3 lần (mong đợi: 1 dòng create)
      const id5 =
          'card-entity-5'; // update 2 lần -> delete (mong đợi: 1 dòng delete)

      // 2. Act
      // Entity 1
      await dataSource.enqueueMutation(
        entityId: id1,
        type: MutationType.createCard,
        payload: {'title': 'E1'},
      );
      await dataSource.enqueueMutation(
        entityId: id1,
        type: MutationType.deleteCard,
        payload: {},
      );

      // Entity 2
      for (var i = 1; i <= 10; i++) {
        await dataSource.enqueueMutation(
          entityId: id2,
          type: MutationType.moveCard,
          payload: {'position': i * 100.0, 'column_id': 'col-$i'},
        );
      }

      // Entity 3
      for (var i = 1; i <= 5; i++) {
        await dataSource.enqueueMutation(
          entityId: id3,
          type: MutationType.updateCard,
          payload: {'field_$i': 'value_$i'},
        );
      }

      // Entity 4
      await dataSource.enqueueMutation(
        entityId: id4,
        type: MutationType.createCard,
        payload: {'title': 'E4 Init'},
      );
      await dataSource.enqueueMutation(
        entityId: id4,
        type: MutationType.updateCard,
        payload: {'title': 'E4 Up1'},
      );
      await dataSource.enqueueMutation(
        entityId: id4,
        type: MutationType.updateCard,
        payload: {'desc': 'E4 Up2'},
      );
      await dataSource.enqueueMutation(
        entityId: id4,
        type: MutationType.updateCard,
        payload: {'due': '2026-12-01'},
      );

      // Entity 5
      await dataSource.enqueueMutation(
        entityId: id5,
        type: MutationType.updateCard,
        payload: {'title': 'E5 Init'},
      );
      await dataSource.enqueueMutation(
        entityId: id5,
        type: MutationType.updateCard,
        payload: {'title': 'E5 Up'},
      );
      await dataSource.enqueueMutation(
        entityId: id5,
        type: MutationType.deleteCard,
        payload: {},
      );

      // 3. Assert: Kiểm tra từng thực thể và toàn bộ bảng
      final allRows = await db.query(AppDatabase.tablePendingMutations);
      // Kỳ vọng tổng cộng đúng 4 dòng: id2, id3, id4, id5
      expect(allRows.length, equals(4));

      // Kiểm tra Entity 1: sạch 0 dòng
      final rows1 = allRows.where((r) => r['entity_id'] == id1).toList();
      expect(rows1, isEmpty);

      // Kiểm tra Entity 2: 1 dòng moveCard
      final rows2 = allRows.where((r) => r['entity_id'] == id2).toList();
      expect(rows2.length, equals(1));
      expect(rows2.first['mutation_type'], equals('moveCard'));
      final p2 = jsonDecode(rows2.first['payload'] as String);
      expect(p2['position'], equals(1000.0));
      expect(p2['column_id'], equals('col-10'));

      // Kiểm tra Entity 3: 1 dòng updateCard có đầy đủ 5 trường
      final rows3 = allRows.where((r) => r['entity_id'] == id3).toList();
      expect(rows3.length, equals(1));
      expect(rows3.first['mutation_type'], equals('updateCard'));
      final p3 = jsonDecode(rows3.first['payload'] as String);
      expect(p3.length, equals(5));

      // Kiểm tra Entity 4: 1 dòng createCard
      final rows4 = allRows.where((r) => r['entity_id'] == id4).toList();
      expect(rows4.length, equals(1));
      expect(rows4.first['mutation_type'], equals('createCard'));
      final p4 = jsonDecode(rows4.first['payload'] as String);
      expect(p4['title'], equals('E4 Up1'));
      expect(p4['desc'], equals('E4 Up2'));
      expect(p4['due'], equals('2026-12-01'));

      // Kiểm tra Entity 5: 1 dòng deleteCard
      final rows5 = allRows.where((r) => r['entity_id'] == id5).toList();
      expect(rows5.length, equals(1));
      expect(rows5.first['mutation_type'], equals('deleteCard'));

      // Không có bất kỳ entityId lạ nào khác (zero orphan records)
      final distinctEntities = allRows.map((r) => r['entity_id']).toSet();
      expect(distinctEntities, equals({id2, id3, id4, id5}));
    });

    test('TC_ADV_QUEUE_011: Cô lập trạng thái syncing: Đột biến mới không ghi đè hoặc xóa bản ghi đang syncing của cùng entity', () async {
      // 1. Arrange: Bản ghi đang syncing
      const entityId = 'card-isolation-syncing-test';
      await dataSource.enqueueMutation(
        entityId: entityId,
        type: MutationType.updateCard,
        payload: {'title': 'Đang đồng bộ lên máy chủ'},
      );

      final initial = await dataSource.getPendingMutations();
      final syncingId = initial.first.id;
      await dataSource.markAsSyncing([syncingId]);

      // 2. Act: Người dùng tiếp tục sửa thẻ khi lệnh cũ vẫn đang syncing
      await dataSource.enqueueMutation(
        entityId: entityId,
        type: MutationType.updateCard,
        payload: {'title': 'Sửa mới trong lúc đang đồng bộ'},
      );

      // 3. Assert: Bản ghi syncing được bảo toàn nguyên vẹn; bản ghi pending mới được thêm vào
      final rawRows = await db.query(
        AppDatabase.tablePendingMutations,
        where: 'entity_id = ?',
        whereArgs: [entityId],
      );
      expect(rawRows.length, equals(2));

      final syncingRow = rawRows.firstWhere((r) => r['status'] == 'syncing');
      expect(syncingRow['id'], equals(syncingId));
      expect(
        jsonDecode(syncingRow['payload'] as String)['title'],
        equals('Đang đồng bộ lên máy chủ'),
      );

      final pendingRow = rawRows.firstWhere((r) => r['status'] == 'pending');
      expect(pendingRow['id'], isNot(equals(syncingId)));
      expect(
        jsonDecode(pendingRow['payload'] as String)['title'],
        equals('Sửa mới trong lúc đang đồng bộ'),
      );
    });
  });

  group('Nhóm 5: Kiểm thử đồng thời & chống tranh chấp dữ liệu (Concurrency & Race Condition Resistance)', () {
    test('TC_ADV_QUEUE_012: 20 thao tác update đồng thời qua Future.wait trên cùng 1 thực thể -> Không bị khóa chết (deadlock), hợp nhất an toàn thành 1 dòng', () async {
      // 1. Arrange
      const entityId = 'card-concurrent-same-entity';

      // 2. Act: Bắn đồng thời 20 lệnh update với các key khác nhau
      final futures = List.generate(20, (i) {
        return dataSource.enqueueMutation(
          entityId: entityId,
          type: MutationType.updateCard,
          payload: {'field_$i': i},
        );
      });

      await Future.wait(futures);

      // 3. Assert: Không ném ngoại lệ deadlock, chỉ có duy nhất 1 dòng updateCard trong CSDL
      final list = await dataSource.getPendingMutations();
      expect(list.length, equals(1));
      expect(list.first.entityId, equals(entityId));
      expect(list.first.mutationType, equals('updateCard'));

      // Kiểm tra toàn bộ 20 trường đã được hợp nhất vào payload
      final payload = list.first.payloadMap;
      for (var i = 0; i < 20; i++) {
        expect(payload['field_$i'], equals(i));
      }

      final rawCount =
          Sqflite.firstIntValue(
            await db.rawQuery(
              'SELECT COUNT(*) FROM ${AppDatabase.tablePendingMutations} WHERE entity_id = ?;',
              [entityId],
            ),
          ) ??
          0;
      expect(rawCount, equals(1));
    });

    test('TC_ADV_QUEUE_013: 20 thao tác đồng thời qua Future.wait trên 20 thực thể khác nhau -> Ghi nhận chính xác 20 dòng không mất mát', () async {
      // 1. Arrange & Act: Bắn đồng thời 20 lệnh create cho 20 entityId độc lập
      final futures = List.generate(20, (i) {
        return dataSource.enqueueMutation(
          entityId: 'card-concurrent-entity-$i',
          type: MutationType.createCard,
          payload: {'index': i, 'title': 'Thẻ đồng thời $i'},
        );
      });

      await Future.wait(futures);

      // 2. Assert: Đủ 20 bản ghi, không bản ghi nào bị mất mát
      final count = await dataSource.getPendingCount();
      expect(count, equals(20));

      final list = await dataSource.getPendingMutations(limit: 50);
      expect(list.length, equals(20));

      final entityIds = list.map((m) => m.entityId).toSet();
      expect(entityIds.length, equals(20));
    });
  });

  group('Nhóm 6: Thao tác mở rộng Cột, Nhiệm vụ con, Bình luận & Phục hồi lỗi (Extended Entities & Fault Recovery)', () {
    test('TC_ADV_QUEUE_014: Vòng đời Cột offline: createColumn -> moveColumn 5 lần -> updateColumn -> deleteColumn -> Hàng đợi sạch 100%', () async {
      const colId = 'col-adv-lifecycle-014';

      await dataSource.enqueueMutation(
        entityId: colId,
        type: MutationType.createColumn,
        payload: {'title': 'Cột ban đầu', 'position': 1000.0},
      );

      for (var i = 1; i <= 5; i++) {
        await dataSource.enqueueMutation(
          entityId: colId,
          type: MutationType.moveColumn,
          payload: {'position': i * 2000.0},
        );
      }

      await dataSource.enqueueMutation(
        entityId: colId,
        type: MutationType.updateColumn,
        payload: {'title': 'Cột Đã Đổi Tên'},
      );

      final beforeDel = await dataSource.getPendingMutations();
      expect(beforeDel.length, equals(1));
      expect(beforeDel.first.mutationType, equals('createColumn'));
      expect(beforeDel.first.payloadMap['title'], equals('Cột Đã Đổi Tên'));
      expect(beforeDel.first.payloadMap['position'], equals(10000.0));

      await dataSource.enqueueMutation(
        entityId: colId,
        type: MutationType.deleteColumn,
        payload: {},
      );

      expect(await dataSource.getPendingCount(), equals(0));
      expect(await dataSource.getPendingMutations(), isEmpty);
    });

    test('TC_ADV_QUEUE_015: Vòng đời Subtask offline: createSubtask -> updateSubtask -> deleteSubtask -> Hàng đợi sạch 100%', () async {
      const subtaskId = 'subtask-adv-lifecycle-015';

      await dataSource.enqueueMutation(
        entityId: subtaskId,
        type: MutationType.createSubtask,
        payload: {'title': 'Nhiệm vụ con ban đầu', 'is_completed': false},
      );
      await dataSource.enqueueMutation(
        entityId: subtaskId,
        type: MutationType.updateSubtask,
        payload: {'is_completed': true},
      );
      await dataSource.enqueueMutation(
        entityId: subtaskId,
        type: MutationType.deleteSubtask,
        payload: {},
      );

      expect(await dataSource.getPendingCount(), equals(0));
      expect(await dataSource.getPendingMutations(), isEmpty);
    });

    test('TC_ADV_QUEUE_016: Vòng đời Comment offline: createComment -> deleteComment -> Hàng đợi sạch 100%', () async {
      const commentId = 'comment-adv-lifecycle-016';

      await dataSource.enqueueMutation(
        entityId: commentId,
        type: MutationType.createComment,
        payload: {'content': 'Bình luận thử nghiệm'},
      );
      expect(await dataSource.getPendingCount(), equals(1));

      await dataSource.enqueueMutation(
        entityId: commentId,
        type: MutationType.deleteComment,
        payload: {},
      );

      expect(await dataSource.getPendingCount(), equals(0));
      expect(await dataSource.getPendingMutations(), isEmpty);
    });

    test('TC_ADV_QUEUE_017: Khả năng phục hồi khi payload trong SQLite bị hỏng (malformed JSON) -> Không văng exception, ghi đè an toàn', () async {
      const entityId = 'card-malformed-payload-test';

      // Chèn trực tiếp bản ghi có payload bị hỏng vào SQLite
      await db.insert(AppDatabase.tablePendingMutations, {
        'id': 'mut-corrupted-json',
        'entity_id': entityId,
        'mutation_type': 'updateCard',
        'payload': '{{malformed json string without closing braces',
        'status': 'pending',
        'created_at': DateTime.now().toUtc().toIso8601String(),
        'retry_count': 0,
      });

      // Kiểm tra đọc payloadMap không throw
      final pendingList = await dataSource.getPendingMutations();
      expect(pendingList.length, equals(1));
      expect(pendingList.first.payloadMap, equals(<String, dynamic>{}));

      // Khi có đột biến update mới đến: không bị crash, ghi đè payload mới an toàn
      await dataSource.enqueueMutation(
        entityId: entityId,
        type: MutationType.updateCard,
        payload: {'title': 'Khôi phục từ payload hỏng'},
      );

      final recoveredList = await dataSource.getPendingMutations();
      expect(recoveredList.length, equals(1));
      expect(
        recoveredList.first.payloadMap['title'],
        equals('Khôi phục từ payload hỏng'),
      );
    });

    test('TC_ADV_QUEUE_018: markAsSyncing có tính chọn lọc cao: chỉ đổi status của pending, bỏ qua failed hoặc đã syncing', () async {
      // Chuẩn bị 3 bản ghi: 1 pending, 1 failed, 1 syncing
      const idPending = 'mut-test-pending';
      const idFailed = 'mut-test-failed';
      const idSyncing = 'mut-test-syncing';

      final nowStr = DateTime.now().toUtc().toIso8601String();
      await db.insert(AppDatabase.tablePendingMutations, {
        'id': idPending,
        'entity_id': 'card-p',
        'mutation_type': 'updateCard',
        'payload': '{}',
        'status': 'pending',
        'created_at': nowStr,
        'retry_count': 0,
      });
      await db.insert(AppDatabase.tablePendingMutations, {
        'id': idFailed,
        'entity_id': 'card-f',
        'mutation_type': 'updateCard',
        'payload': '{}',
        'status': 'failed',
        'created_at': nowStr,
        'retry_count': 3,
      });
      await db.insert(AppDatabase.tablePendingMutations, {
        'id': idSyncing,
        'entity_id': 'card-s',
        'mutation_type': 'updateCard',
        'payload': '{}',
        'status': 'syncing',
        'created_at': nowStr,
        'retry_count': 0,
      });

      // Gọi markAsSyncing với cả 3 ID
      await dataSource.markAsSyncing([
        idPending,
        idFailed,
        idSyncing,
        'non-existent-id',
      ]);

      // Bản ghi pending chuyển sang syncing
      final checkPending = (await db.query(
        AppDatabase.tablePendingMutations,
        where: 'id = ?',
        whereArgs: [idPending],
      )).first;
      expect(checkPending['status'], equals('syncing'));

      // Bản ghi failed giữ nguyên failed
      final checkFailed = (await db.query(
        AppDatabase.tablePendingMutations,
        where: 'id = ?',
        whereArgs: [idFailed],
      )).first;
      expect(checkFailed['status'], equals('failed'));

      // Bản ghi syncing giữ nguyên syncing
      final checkSyncing = (await db.query(
        AppDatabase.tablePendingMutations,
        where: 'id = ?',
        whereArgs: [idSyncing],
      )).first;
      expect(checkSyncing['status'], equals('syncing'));
    });
  });
}

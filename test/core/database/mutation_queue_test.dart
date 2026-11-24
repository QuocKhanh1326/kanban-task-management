import 'dart:convert';
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:taks_management_kanban/core/database/app_database.dart';
import 'package:taks_management_kanban/features/board/data/sync/mutation_queue_local_data_source.dart';
import 'package:taks_management_kanban/features/board/data/sync/mutation_types.dart';

void main() {
  // Khởi tạo SQLite FFI engine cho môi trường kiểm thử headless
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late Database db;
  late MutationQueueLocalDataSource dataSource;

  setUp(() async {
    // Mở cơ sở dữ liệu in-memory độc lập cho từng kịch bản kiểm thử
    db = await AppDatabase.instance.openAppDatabase(path: inMemoryDatabasePath);
    dataSource = MutationQueueLocalDataSource(database: db);
  });

  tearDown(() async {
    // Đóng và giải phóng vùng nhớ CSDL sau mỗi kịch bản
    await AppDatabase.instance.close();
  });

  test('RA08: Giữ lý do lỗi để người dùng thử lại có chủ ý', () async {
    await dataSource.enqueueMutation(
      entityId: 'card',
      type: MutationType.updateCard,
      payload: {'title': 'Thẻ'},
    );
    final mutation = (await dataSource.getPendingMutations()).single;
    await dataSource.markAsFailed(
      mutation.id,
      maxRetries: 1,
      errorMessage: 'Bạn không còn quyền sửa bảng.',
    );
    expect(
      (await dataSource.getFailures())['card'],
      'Bạn không còn quyền sửa bảng.',
    );
  });

  test('RA08: Hai lần ghi lỗi đồng thời không mất số lần thử', () async {
    await dataSource.enqueueMutation(
      entityId: 'card',
      type: MutationType.updateCard,
      payload: {'title': 'Thẻ'},
    );
    final mutation = (await dataSource.getPendingMutations()).single;
    await Future.wait([
      dataSource.markAsFailed(mutation.id),
      dataSource.markAsFailed(mutation.id),
    ]);
    expect((await dataSource.getPendingMutations()).single.retryCount, 2);
  });

  test('OFF-04: Không gửi thẻ trước lệnh tạo cột cha', () async {
    await dataSource.enqueueMutation(
      entityId: 'column-parent',
      type: MutationType.createColumn,
      payload: {'board_id': 'board-1'},
    );
    await dataSource.enqueueMutation(
      entityId: 'card-child',
      type: MutationType.createCard,
      payload: {'column_id': 'column-parent'},
    );
    final child = (await dataSource.getPendingMutations()).last;
    var sent = false;
    await dataSource.dispatch(child, () async {
      sent = true;
      return true;
    });
    expect(sent, isFalse);
    expect(await dataSource.getPendingCount(), 2);
  });

  test('OFF-04: Lệnh tạo lỗi vẫn chặn cập nhật cùng thực thể', () async {
    await dataSource.enqueueMutation(
      entityId: 'card-1',
      type: MutationType.createCard,
      payload: {'title': 'Mới'},
    );
    final create = (await dataSource.getPendingMutations()).single;
    await dataSource.markAsFailed(create.id, maxRetries: 1);
    await dataSource.enqueueMutation(
      entityId: 'card-1',
      type: MutationType.updateCard,
      payload: {'title': 'Sửa'},
    );
    final update = (await dataSource.getPendingMutations()).single;
    var sent = false;
    await dataSource.dispatch(update, () async {
      sent = true;
      return true;
    });
    expect(sent, isFalse);
    expect(await dataSource.protectedEntityIds(), contains('card-1'));
  });

  test(
    'OFF-04: Phục hồi không nhận lại lệnh đang được gửi trong tiến trình',
    () async {
      await dataSource.enqueueMutation(
        entityId: 'card-live',
        type: MutationType.updateCard,
        payload: {'title': 'Mới'},
      );
      final mutation = (await dataSource.getPendingMutations()).single;
      final sending = Completer<void>();
      final release = Completer<void>();
      final running = dataSource.dispatch(mutation, () async {
        sending.complete();
        await release.future;
        return true;
      });
      await sending.future;
      await dataSource.resetSyncingToPending();
      final recovered = await dataSource.getPendingMutations();
      release.complete();
      await running;
      expect(recovered, isEmpty);
    },
  );

  test(
    'OFF-04: Sửa lại lệnh di chuyển lỗi thay thế ý định cũ và được gửi lại',
    () async {
      await dataSource.enqueueMutation(
        entityId: 'card',
        type: MutationType.moveCard,
        payload: {'column_id': 'old-target', 'position': 1},
      );
      final original = (await dataSource.getPendingMutations()).single;
      await dataSource.failIfUnchanged(original, 'Cột đã bị xóa');
      await dataSource.enqueueMutation(
        entityId: 'card',
        type: MutationType.moveCard,
        payload: {'column_id': 'new-target', 'position': 2},
      );
      expect(await dataSource.getFailures(), isEmpty);
      expect(
        (await dataSource.getPendingMutations()).single.payloadMap['column_id'],
        'new-target',
      );
    },
  );

  group('Kiểm thử Hàng đợi Đột biến & Động cơ Gộp lệnh (TC_QUEUE_001 -> TC_QUEUE_007)', () {
    test('TC_QUEUE_001: Thêm mutation cơ bản và truy vấn danh sách getPendingMutations theo thứ tự thời gian created_at ASC (FIFO)', () async {
      // 1. Arrange: Chuẩn bị 3 mốc thời gian tăng dần T1 < T2 < T3
      final t1 = DateTime.utc(2026, 10, 25, 8, 0, 0);
      final t2 = DateTime.utc(2026, 10, 25, 8, 1, 0);
      final t3 = DateTime.utc(2026, 10, 25, 8, 2, 0);

      // 2. Act: Thêm 3 đột biến cho 3 thẻ khác nhau tại 3 thời điểm
      await dataSource.enqueueMutation(
        entityId: 'card-1',
        type: MutationType.createCard,
        payload: {'title': 'Thẻ số 1', 'column_id': 'col-1'},
        createdAt: t1,
      );
      await dataSource.enqueueMutation(
        entityId: 'card-2',
        type: MutationType.updateCard,
        payload: {'title': 'Thẻ số 2 cập nhật'},
        createdAt: t2,
      );
      await dataSource.enqueueMutation(
        entityId: 'card-3',
        type: MutationType.deleteCard,
        payload: {},
        createdAt: t3,
      );

      final list = await dataSource.getPendingMutations(limit: 50);
      final count = await dataSource.getPendingCount();

      // 3. Assert: Kiểm tra số lượng, thứ tự thời gian và tính toàn vẹn thuộc tính
      expect(count, equals(3));
      expect(list.length, equals(3));

      expect(list[0].entityId, equals('card-1'));
      expect(list[0].mutationType, equals('createCard'));
      expect(list[0].createdAt, equals(t1));
      expect(list[0].status, equals('pending'));
      expect(list[0].retryCount, equals(0));
      expect(list[0].payloadMap['title'], equals('Thẻ số 1'));

      expect(list[1].entityId, equals('card-2'));
      expect(list[1].mutationType, equals('updateCard'));
      expect(list[1].createdAt, equals(t2));

      expect(list[2].entityId, equals('card-3'));
      expect(list[2].mutationType, equals('deleteCard'));
      expect(list[2].createdAt, equals(t3));

      // Kiểm thử tham số limit
      final limited = await dataSource.getPendingMutations(limit: 2);
      expect(limited.length, equals(2));
      expect(limited[0].entityId, equals('card-1'));
      expect(limited[1].entityId, equals('card-2'));
    });

    test('TC_QUEUE_002: Compaction kéo thẻ liên tiếp (5 lần moveCard) -> Duy trì duy nhất 1 dòng pending với vị trí cuối cùng', () async {
      // 1. Arrange: Định danh thẻ cần di chuyển
      const entityId = 'card-move-test-101';

      // 2. Act: Thực hiện 5 lần kéo thẻ liên tiếp qua các cột và vị trí khác nhau
      await dataSource.enqueueMutation(
        entityId: entityId,
        type: MutationType.moveCard,
        payload: {'column_id': 'col-1', 'position': 1000.0},
      );
      await dataSource.enqueueMutation(
        entityId: entityId,
        type: MutationType.moveCard,
        payload: {'column_id': 'col-1', 'position': 2500.0},
      );
      await dataSource.enqueueMutation(
        entityId: entityId,
        type: MutationType.moveCard,
        payload: {'column_id': 'col-2', 'position': 500.0},
      );
      await dataSource.enqueueMutation(
        entityId: entityId,
        type: MutationType.moveCard,
        payload: {'column_id': 'col-2', 'position': 1500.0},
      );
      await dataSource.enqueueMutation(
        entityId: entityId,
        type: MutationType.moveCard,
        payload: {'column_id': 'col-3', 'position': 4000.0},
      );

      // 3. Assert: Hàng đợi SQLite chỉ duy trì đúng 1 dòng duy nhất mang vị trí lần thứ 5
      final list = await dataSource.getPendingMutations();
      expect(list.length, equals(1));
      expect(list.first.entityId, equals(entityId));
      expect(list.first.mutationType, equals('moveCard'));

      final payload = list.first.payloadMap;
      expect(payload['column_id'], equals('col-3'));
      expect(payload['position'], equals(4000.0));

      // Kiểm tra trực tiếp bảng vật lý
      final rawRows = await db.query(
        AppDatabase.tablePendingMutations,
        where: 'entity_id = ?',
        whereArgs: [entityId],
      );
      expect(rawRows.length, equals(1));
      expect(await dataSource.getPendingCount(), equals(1));
    });

    test('TC_QUEUE_003: Compaction tạo rồi sửa offline (createCard sau đó updateCard) -> Chỉ còn 1 dòng createCard với payload hợp nhất đầy đủ', () async {
      // 1. Arrange: Thẻ mới sinh định danh ngoại tuyến
      const entityId = 'card-offline-created-202';

      // 2. Act: Tạo thẻ offline, sau đó cập nhật tiêu đề, rồi thêm mô tả và hạn chót
      await dataSource.enqueueMutation(
        entityId: entityId,
        type: MutationType.createCard,
        payload: {
          'title': 'Tiêu đề ban đầu',
          'column_id': 'col-1',
          'position': 1000.0,
          'description': 'Mô tả ban đầu',
        },
      );

      await dataSource.enqueueMutation(
        entityId: entityId,
        type: MutationType.updateCard,
        payload: {'title': 'Tiêu đề đã được sửa đổi'},
      );

      await dataSource.enqueueMutation(
        entityId: entityId,
        type: MutationType.updateCard,
        payload: {
          'description': 'Mô tả chi tiết cập nhật',
          'due_date': '2026-11-01T12:00:00.000Z',
        },
      );

      // Thử nghiệm thêm cả thao tác di chuyển vào dòng createCard pending
      await dataSource.enqueueMutation(
        entityId: entityId,
        type: MutationType.moveCard,
        payload: {'column_id': 'col-2', 'position': 2500.0},
      );

      // 3. Assert: Chỉ còn đúng 1 dòng createCard duy nhất, các trường được cập nhật đầy đủ
      final list = await dataSource.getPendingMutations();
      expect(list.length, equals(1));
      expect(list.first.entityId, equals(entityId));
      expect(list.first.mutationType, equals('createCard'));

      final payload = list.first.payloadMap;
      expect(payload['title'], equals('Tiêu đề đã được sửa đổi'));
      expect(payload['description'], equals('Mô tả chi tiết cập nhật'));
      expect(payload['due_date'], equals('2026-11-01T12:00:00.000Z'));
      expect(payload['column_id'], equals('col-2'));
      expect(payload['position'], equals(2500.0));

      // Khẳng định không có bất kỳ dòng updateCard hay moveCard nào phát sinh
      final updateRows = await db.query(
        AppDatabase.tablePendingMutations,
        where: 'mutation_type != ?',
        whereArgs: ['createCard'],
      );
      expect(updateRows, isEmpty);
    });

    test('TC_QUEUE_004: Compaction tạo rồi xóa offline (createCard sau đó deleteCard) -> Hàng đợi sạch 0 bản ghi, triệt tiêu 100% request rác', () async {
      // 1. Arrange: Thẻ tạo offline rồi xóa ngay
      const entityId = 'card-temp-zero-waste-303';

      // 2. Act: Tạo thẻ -> sửa thẻ -> kéo thẻ -> xóa thẻ
      await dataSource.enqueueMutation(
        entityId: entityId,
        type: MutationType.createCard,
        payload: {'title': 'Thẻ tạo nhầm'},
      );
      await dataSource.enqueueMutation(
        entityId: entityId,
        type: MutationType.updateCard,
        payload: {'title': 'Thẻ sửa nhầm'},
      );
      await dataSource.enqueueMutation(
        entityId: entityId,
        type: MutationType.moveCard,
        payload: {'column_id': 'col-2', 'position': 1500.0},
      );
      await dataSource.enqueueMutation(
        entityId: entityId,
        type: MutationType.deleteCard,
        payload: {},
      );

      // 3. Assert: Hàng đợi hoàn toàn sạch sẽ, không có bất kỳ dòng nào của thẻ này
      final list = await dataSource.getPendingMutations();
      expect(list, isEmpty);
      expect(await dataSource.getPendingCount(), equals(0));

      final rawRows = await db.query(
        AppDatabase.tablePendingMutations,
        where: 'entity_id = ?',
        whereArgs: [entityId],
      );
      expect(rawRows, isEmpty);
    });

    test('TC_QUEUE_005: Compaction sửa rồi xóa trên thực thể server (2 lần updateCard sau đó deleteCard) -> Chỉ còn đúng 1 dòng deleteCard', () async {
      // 1. Arrange: Thẻ đã tồn tại trên server (không có dòng createCard pending)
      const entityId = 'card-server-exist-404';

      // 2. Act: Thực hiện 2 lần sửa và 1 lần kéo thẻ, sau đó xóa thẻ
      await dataSource.enqueueMutation(
        entityId: entityId,
        type: MutationType.updateCard,
        payload: {'title': 'Cập nhật tiêu đề trước khi xóa'},
      );
      await dataSource.enqueueMutation(
        entityId: entityId,
        type: MutationType.moveCard,
        payload: {'column_id': 'col-3', 'position': 3000.0},
      );
      await dataSource.enqueueMutation(
        entityId: entityId,
        type: MutationType.updateCard,
        payload: {'is_completed': true},
      );
      await dataSource.enqueueMutation(
        entityId: entityId,
        type: MutationType.deleteCard,
        payload: {},
      );

      // 3. Assert: Các lệnh sửa/kéo trung gian bị xóa sạch, chỉ lưu lại duy nhất 1 dòng deleteCard
      final list = await dataSource.getPendingMutations();
      expect(list.length, equals(1));
      expect(list.first.entityId, equals(entityId));
      expect(list.first.mutationType, equals('deleteCard'));
      expect(await dataSource.getPendingCount(), equals(1));

      final rawRows = await db.query(
        AppDatabase.tablePendingMutations,
        where: 'entity_id = ?',
        whereArgs: [entityId],
      );
      expect(rawRows.length, equals(1));
      expect(rawRows.first['mutation_type'], equals('deleteCard'));
    });

    test('TC_QUEUE_006: Vòng đời trạng thái: pending -> syncing -> completed và markAsFailed tăng retry_count chuyển sang failed khi vượt maxRetries', () async {
      // 1. Arrange: Chuẩn bị 2 bản ghi đột biến
      await dataSource.enqueueMutation(
        entityId: 'card-sync-success',
        type: MutationType.updateCard,
        payload: {'title': 'Thẻ thành công'},
      );
      await dataSource.enqueueMutation(
        entityId: 'card-sync-failure',
        type: MutationType.updateCard,
        payload: {'title': 'Thẻ thất bại'},
      );

      final initialList = await dataSource.getPendingMutations();
      expect(initialList.length, equals(2));
      final idSuccess = initialList[0].id;
      final idFailure = initialList[1].id;

      // 2. Act & Assert: Chuyển sang syncing
      await dataSource.markAsSyncing([idSuccess, idFailure]);

      final syncingRows = await db.query(
        AppDatabase.tablePendingMutations,
        where: 'status = ?',
        whereArgs: ['syncing'],
      );
      expect(syncingRows.length, equals(2));
      // getPendingMutations chỉ lấy trạng thái pending nên lúc này trả về rỗng
      expect(await dataSource.getPendingMutations(), isEmpty);

      // 3. Act & Assert: idSuccess hoàn tất -> bị xóa khỏi bảng
      await dataSource.markAsCompleted(idSuccess);
      final checkSuccess = await db.query(
        AppDatabase.tablePendingMutations,
        where: 'id = ?',
        whereArgs: [idSuccess],
      );
      expect(checkSuccess, isEmpty);

      // 4. Act & Assert: idFailure thất bại lần 1 (maxRetries = 3) -> retry_count = 1, status về pending
      await dataSource.markAsFailed(
        idFailure,
        errorMessage: 'Lỗi mạng tạm thời',
        maxRetries: 3,
      );
      var failureRow = (await db.query(
        AppDatabase.tablePendingMutations,
        where: 'id = ?',
        whereArgs: [idFailure],
      )).first;
      expect(failureRow['retry_count'], equals(1));
      expect(failureRow['status'], equals('pending'));

      // Thất bại lần 2
      await dataSource.markAsFailed(
        idFailure,
        errorMessage: 'Lỗi mạng lần 2',
        maxRetries: 3,
      );
      failureRow = (await db.query(
        AppDatabase.tablePendingMutations,
        where: 'id = ?',
        whereArgs: [idFailure],
      )).first;
      expect(failureRow['retry_count'], equals(2));
      expect(failureRow['status'], equals('pending'));

      // Thất bại lần 3: Chạm mốc maxRetries = 3 -> status chuyển thành failed
      await dataSource.markAsFailed(
        idFailure,
        errorMessage: 'Lỗi máy chủ nghiêm trọng',
        maxRetries: 3,
      );
      failureRow = (await db.query(
        AppDatabase.tablePendingMutations,
        where: 'id = ?',
        whereArgs: [idFailure],
      )).first;
      expect(failureRow['retry_count'], equals(3));
      expect(failureRow['status'], equals('failed'));
    });

    test('TC_QUEUE_007: Khôi phục ngắt mạng: resetSyncingToPending chuyển tất cả bản ghi syncing về lại pending', () async {
      // 1. Arrange: Chèn dữ liệu với các trạng thái hỗn hợp
      final nowStr = DateTime.now().toUtc().toIso8601String();
      await db.insert(AppDatabase.tablePendingMutations, {
        'id': 'mut-sync-1',
        'entity_id': 'card-1',
        'mutation_type': 'updateCard',
        'payload': jsonEncode({'title': 'Đang đồng bộ 1'}),
        'status': 'syncing',
        'created_at': nowStr,
        'retry_count': 0,
      });
      await db.insert(AppDatabase.tablePendingMutations, {
        'id': 'mut-sync-2',
        'entity_id': 'card-2',
        'mutation_type': 'moveCard',
        'payload': jsonEncode({'position': 2000.0}),
        'status': 'syncing',
        'created_at': nowStr,
        'retry_count': 1,
      });
      await db.insert(AppDatabase.tablePendingMutations, {
        'id': 'mut-pending-3',
        'entity_id': 'card-3',
        'mutation_type': 'createCard',
        'payload': jsonEncode({'title': 'Chờ đồng bộ'}),
        'status': 'pending',
        'created_at': nowStr,
        'retry_count': 0,
      });
      await db.insert(AppDatabase.tablePendingMutations, {
        'id': 'mut-failed-4',
        'entity_id': 'card-4',
        'mutation_type': 'deleteCard',
        'payload': '{}',
        'status': 'failed',
        'created_at': nowStr,
        'retry_count': 3,
      });

      // 2. Act: Thực hiện khôi phục trạng thái sau khi rớt mạng hoặc khởi động lại
      await dataSource.resetSyncingToPending();

      // 3. Assert: 2 dòng syncing chuyển thành pending; dòng pending sẵn có giữ nguyên; dòng failed giữ nguyên
      final pendingRows = await db.query(
        AppDatabase.tablePendingMutations,
        where: 'status = ?',
        whereArgs: ['pending'],
      );
      expect(pendingRows.length, equals(3));

      final syncingRows = await db.query(
        AppDatabase.tablePendingMutations,
        where: 'status = ?',
        whereArgs: ['syncing'],
      );
      expect(syncingRows, isEmpty);

      final failedRows = await db.query(
        AppDatabase.tablePendingMutations,
        where: 'status = ?',
        whereArgs: ['failed'],
      );
      expect(failedRows.length, equals(1));
      expect(failedRows.first['id'], equals('mut-failed-4'));
    });

    test('Kiểm thử clearQueue xóa sạch toàn bộ hàng đợi', () async {
      await dataSource.enqueueMutation(
        entityId: 'card-clear-1',
        type: MutationType.createCard,
        payload: {'title': 'Thẻ 1'},
      );
      await dataSource.enqueueMutation(
        entityId: 'card-clear-2',
        type: MutationType.createCard,
        payload: {'title': 'Thẻ 2'},
      );
      expect(await dataSource.getPendingCount(), equals(2));

      await dataSource.clearQueue();
      expect(await dataSource.getPendingCount(), equals(0));
      expect(await dataSource.getPendingMutations(), isEmpty);
    });

    test(
      'Compaction thao tác Cột: moveColumn liên tiếp được gộp vào 1 dòng',
      () async {
        const colId = 'column-test-col';
        await dataSource.enqueueMutation(
          entityId: colId,
          type: MutationType.moveColumn,
          payload: {'position': 1000.0},
        );
        await dataSource.enqueueMutation(
          entityId: colId,
          type: MutationType.moveColumn,
          payload: {'position': 3000.0},
        );

        final list = await dataSource.getPendingMutations();
        expect(list.length, equals(1));
        expect(list.first.entityId, equals(colId));
        expect(list.first.mutationType, equals('moveColumn'));
        expect(list.first.payloadMap['position'], equals(3000.0));
      },
    );

    test('Compaction thao tác Subtask: createSubtask rồi updateSubtask được hợp nhất', () async {
      const subtaskId = 'subtask-compaction-test';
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

      final list = await dataSource.getPendingMutations();
      expect(list.length, equals(1));
      expect(list.first.entityId, equals(subtaskId));
      expect(list.first.mutationType, equals('createSubtask'));
      expect(list.first.payloadMap['title'], equals('Nhiệm vụ con ban đầu'));
      expect(list.first.payloadMap['is_completed'], equals(true));
    });
  });
}

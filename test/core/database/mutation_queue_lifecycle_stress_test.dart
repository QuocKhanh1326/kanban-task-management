import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart' show Sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:taks_management_kanban/core/database/app_database.dart';
import 'package:taks_management_kanban/features/board/data/sync/mutation_queue_local_data_source.dart';
import 'package:taks_management_kanban/features/board/data/sync/mutation_types.dart';
import 'package:taks_management_kanban/features/board/data/models/board_model.dart';
import 'package:taks_management_kanban/features/board/data/models/column_model.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late Database db;
  late MutationQueueLocalDataSource dataSource;

  setUp(() async {
    db = await AppDatabase.instance.openAppDatabase(path: inMemoryDatabasePath);
    dataSource = MutationQueueLocalDataSource(database: db);
  });

  tearDown(() async {
    await AppDatabase.instance.close();
  });

  group('Adversarial Lifecycle & Edge-Case Stress Testing', () {
    // -------------------------------------------------------------------------
    // 1. markAsFailed Edge Cases & Stress
    // -------------------------------------------------------------------------
    group('markAsFailed Edge Cases', () {
      test(
        'Tăng retry_count từ 0 đến maxRetries = 3 chuẩn xác từng bước',
        () async {
          await dataSource.enqueueMutation(
            entityId: 'entity-fail-1',
            type: MutationType.updateCard,
            payload: {'title': 'Thất bại tuần tự'},
          );
          final list = await dataSource.getPendingMutations();
          final id = list.first.id;

          // Bắt đầu: retry_count = 0, status = pending
          expect(list.first.retryCount, equals(0));
          expect(list.first.status, equals('pending'));

          // Lần 1: retry_count = 1, status = pending
          await dataSource.markAsFailed(
            id,
            errorMessage: 'Lỗi 1',
            maxRetries: 3,
          );
          var rows = await db.query(
            AppDatabase.tablePendingMutations,
            where: 'id = ?',
            whereArgs: [id],
          );
          expect(rows.first['retry_count'], equals(1));
          expect(rows.first['status'], equals('pending'));

          // Lần 2: retry_count = 2, status = pending
          await dataSource.markAsFailed(
            id,
            errorMessage: 'Lỗi 2',
            maxRetries: 3,
          );
          rows = await db.query(
            AppDatabase.tablePendingMutations,
            where: 'id = ?',
            whereArgs: [id],
          );
          expect(rows.first['retry_count'], equals(2));
          expect(rows.first['status'], equals('pending'));

          // Lần 3: retry_count = 3 >= maxRetries (3) -> status = failed
          await dataSource.markAsFailed(
            id,
            errorMessage: 'Lỗi 3',
            maxRetries: 3,
          );
          rows = await db.query(
            AppDatabase.tablePendingMutations,
            where: 'id = ?',
            whereArgs: [id],
          );
          expect(rows.first['retry_count'], equals(3));
          expect(rows.first['status'], equals('failed'));

          // getPendingMutations không còn trả về bản ghi này
          final pending = await dataSource.getPendingMutations();
          expect(pending, isEmpty);
        },
      );

      test(
        'Tùy biến maxRetries = 1 (thất bại ngay lần thử đầu tiên)',
        () async {
          await dataSource.enqueueMutation(
            entityId: 'entity-fail-custom-1',
            type: MutationType.createCard,
            payload: {'title': 'Thất bại ngay lập tức'},
          );
          final id = (await dataSource.getPendingMutations()).first.id;

          await dataSource.markAsFailed(id, maxRetries: 1);
          final rows = await db.query(
            AppDatabase.tablePendingMutations,
            where: 'id = ?',
            whereArgs: [id],
          );
          expect(rows.first['retry_count'], equals(1));
          expect(rows.first['status'], equals('failed'));
        },
      );

      test(
        'Tùy biến maxRetries = 5 (cần đúng 5 lần thử mới chuyển sang failed)',
        () async {
          await dataSource.enqueueMutation(
            entityId: 'entity-fail-custom-5',
            type: MutationType.updateCard,
            payload: {'title': 'Thử lại 5 lần'},
          );
          final id = (await dataSource.getPendingMutations()).first.id;

          for (int i = 1; i <= 4; i++) {
            await dataSource.markAsFailed(id, maxRetries: 5);
            final rows = await db.query(
              AppDatabase.tablePendingMutations,
              where: 'id = ?',
              whereArgs: [id],
            );
            expect(rows.first['retry_count'], equals(i));
            expect(
              rows.first['status'],
              equals('pending'),
              reason: 'Tại lần $i vẫn phải là pending',
            );
          }

          // Lần 5: Chuyển sang failed
          await dataSource.markAsFailed(id, maxRetries: 5);
          final rows = await db.query(
            AppDatabase.tablePendingMutations,
            where: 'id = ?',
            whereArgs: [id],
          );
          expect(rows.first['retry_count'], equals(5));
          expect(rows.first['status'], equals('failed'));
        },
      );

      test(
        'Gọi markAsFailed khi id không tồn tại không ném ra ngoại lệ',
        () async {
          await expectLater(
            dataSource.markAsFailed('non-existent-id-999', maxRetries: 3),
            completes,
          );
        },
      );

      test(
        'Gọi markAsFailed tiếp tục khi đã ở trạng thái failed vẫn an toàn',
        () async {
          await dataSource.enqueueMutation(
            entityId: 'entity-already-failed',
            type: MutationType.deleteCard,
            payload: {},
          );
          final id = (await dataSource.getPendingMutations()).first.id;

          // Đẩy lên failed với maxRetries = 1
          await dataSource.markAsFailed(id, maxRetries: 1);
          var rows = await db.query(
            AppDatabase.tablePendingMutations,
            where: 'id = ?',
            whereArgs: [id],
          );
          expect(rows.first['status'], equals('failed'));
          expect(rows.first['retry_count'], equals(1));

          // Gọi thêm lần nữa
          await dataSource.markAsFailed(id, maxRetries: 1);
          rows = await db.query(
            AppDatabase.tablePendingMutations,
            where: 'id = ?',
            whereArgs: [id],
          );
          expect(rows.first['status'], equals('failed'));
          expect(rows.first['retry_count'], equals(2));
        },
      );
    });

    // -------------------------------------------------------------------------
    // 2. resetSyncingToPending Edge Cases & Stress
    // -------------------------------------------------------------------------
    group('resetSyncingToPending Edge Cases', () {
      test('Đan xen pending, syncing, failed: Chỉ syncing được chuyển về pending, các trạng thái khác giữ nguyên', () async {
        final now = DateTime.utc(2026, 10, 25, 10, 0, 0);

        // Chèn 3 bản ghi syncing
        for (int i = 1; i <= 3; i++) {
          await db.insert(AppDatabase.tablePendingMutations, {
            'id': 'syncing-$i',
            'entity_id': 'card-syncing-$i',
            'mutation_type': 'updateCard',
            'payload': jsonEncode({'idx': i}),
            'status': 'syncing',
            'created_at': now.add(Duration(minutes: i)).toIso8601String(),
            'retry_count': 1,
          });
        }

        // Chèn 2 bản ghi pending
        for (int i = 1; i <= 2; i++) {
          await db.insert(AppDatabase.tablePendingMutations, {
            'id': 'pending-$i',
            'entity_id': 'card-pending-$i',
            'mutation_type': 'createCard',
            'payload': jsonEncode({'idx': i}),
            'status': 'pending',
            'created_at': now.add(Duration(minutes: 10 + i)).toIso8601String(),
            'retry_count': 0,
          });
        }

        // Chèn 3 bản ghi failed
        for (int i = 1; i <= 3; i++) {
          await db.insert(AppDatabase.tablePendingMutations, {
            'id': 'failed-$i',
            'entity_id': 'card-failed-$i',
            'mutation_type': 'deleteCard',
            'payload': '{}',
            'status': 'failed',
            'created_at': now.add(Duration(minutes: 20 + i)).toIso8601String(),
            'retry_count': 3,
          });
        }

        // Kiểm tra trước khi reset
        expect(
          (await db.query(
            AppDatabase.tablePendingMutations,
            where: 'status = ?',
            whereArgs: ['syncing'],
          )).length,
          equals(3),
        );
        expect(
          (await db.query(
            AppDatabase.tablePendingMutations,
            where: 'status = ?',
            whereArgs: ['pending'],
          )).length,
          equals(2),
        );
        expect(
          (await db.query(
            AppDatabase.tablePendingMutations,
            where: 'status = ?',
            whereArgs: ['failed'],
          )).length,
          equals(3),
        );

        // Act: Khôi phục
        await dataSource.resetSyncingToPending();

        // Assert:
        // 1. Toàn bộ 3 syncing đã chuyển thành pending -> tổng pending bây giờ là 2 + 3 = 5
        final pendingRows = await db.query(
          AppDatabase.tablePendingMutations,
          where: 'status = ?',
          whereArgs: ['pending'],
          orderBy: 'id ASC',
        );
        expect(pendingRows.length, equals(5));
        final pendingIds = pendingRows.map((r) => r['id']).toSet();
        expect(
          pendingIds,
          containsAll([
            'syncing-1',
            'syncing-2',
            'syncing-3',
            'pending-1',
            'pending-2',
          ]),
        );

        // 2. Không còn bản ghi nào ở trạng thái syncing
        final syncingRows = await db.query(
          AppDatabase.tablePendingMutations,
          where: 'status = ?',
          whereArgs: ['syncing'],
        );
        expect(syncingRows, isEmpty);

        // 3. 3 bản ghi failed giữ nguyên 100%
        final failedRows = await db.query(
          AppDatabase.tablePendingMutations,
          where: 'status = ?',
          whereArgs: ['failed'],
          orderBy: 'id ASC',
        );
        expect(failedRows.length, equals(3));
        expect(
          failedRows.map((r) => r['id']).toList(),
          equals(['failed-1', 'failed-2', 'failed-3']),
        );
      });

      test('Gọi resetSyncingToPending khi không có bản ghi syncing nào (hoặc hàng đợi rỗng) vẫn an toàn', () async {
        // Hàng đợi rỗng
        await expectLater(dataSource.resetSyncingToPending(), completes);

        // Hàng đợi chỉ có pending và failed
        await dataSource.enqueueMutation(
          entityId: 'c1',
          type: MutationType.createCard,
          payload: {'title': 'Thẻ'},
        );
        await expectLater(dataSource.resetSyncingToPending(), completes);
        expect(await dataSource.getPendingCount(), equals(1));
      });
    });

    // -------------------------------------------------------------------------
    // 3. getPendingMutations Limit & FIFO Sorting Stress
    // -------------------------------------------------------------------------
    group('getPendingMutations Limit & FIFO Sorting Stress', () {
      test('Kiểm chứng giới hạn limit 10, 50, 100 và thứ tự nghiêm ngặt FIFO created_at ASC', () async {
        final baseTime = DateTime.utc(2026, 10, 25, 0, 0, 0);
        const totalMutations = 120;

        // Chèn 120 mutations với mốc thời gian tăng dần từng giây
        for (int i = 0; i < totalMutations; i++) {
          await dataSource.enqueueMutation(
            entityId: 'card-batch-$i',
            type: MutationType.createCard,
            payload: {'index': i, 'title': 'Thẻ số $i'},
            createdAt: baseTime.add(Duration(seconds: i)),
          );
        }

        expect(await dataSource.getPendingCount(), equals(totalMutations));

        // Test limit = 10
        final list10 = await dataSource.getPendingMutations(limit: 10);
        expect(list10.length, equals(10));
        for (int i = 0; i < 10; i++) {
          expect(list10[i].entityId, equals('card-batch-$i'));
          expect(list10[i].payloadMap['index'], equals(i));
        }

        // Test limit = 50 (mặc định)
        final list50 = await dataSource.getPendingMutations(limit: 50);
        expect(list50.length, equals(50));
        for (int i = 0; i < 50; i++) {
          expect(list50[i].entityId, equals('card-batch-$i'));
          expect(list50[i].payloadMap['index'], equals(i));
        }

        // Test limit = 100
        final list100 = await dataSource.getPendingMutations(limit: 100);
        expect(list100.length, equals(100));
        for (int i = 0; i < 100; i++) {
          expect(list100[i].entityId, equals('card-batch-$i'));
          expect(list100[i].payloadMap['index'], equals(i));
        }

        // Kiểm tra thứ tự đơn điệu tăng dần nghiêm ngặt (FIFO monotonic order)
        for (int i = 0; i < list100.length - 1; i++) {
          expect(
            list100[i].createdAt.isBefore(list100[i + 1].createdAt),
            isTrue,
            reason: 'Phần tử $i phải có created_at đứng trước phần tử ${i + 1}',
          );
        }
      });

      test('Kiểm chứng độ chính xác mili-giây (Sub-second timestamp precision) bảo toàn thứ tự FIFO', () async {
        final baseTime = DateTime.utc(2026, 10, 25, 12, 0, 0, 100);

        // Chèn 5 mutations cách nhau 50 mili-giây
        for (int i = 0; i < 5; i++) {
          await dataSource.enqueueMutation(
            entityId: 'card-subsecond-$i',
            type: MutationType.createCard,
            payload: {'sub_index': i},
            createdAt: baseTime.add(Duration(milliseconds: i * 50)),
          );
        }

        final list = await dataSource.getPendingMutations();
        expect(list.length, equals(5));
        for (int i = 0; i < 5; i++) {
          expect(list[i].entityId, equals('card-subsecond-$i'));
          expect(list[i].payloadMap['sub_index'], equals(i));
        }
      });
    });

    // -------------------------------------------------------------------------
    // 4. clearQueue Table Isolation & Zero Side-Effects
    // -------------------------------------------------------------------------
    group('clearQueue Table Isolation & Zero Side-Effects', () {
      test('clearQueue xóa sạch 100% hàng đợi mà không ảnh hưởng bất kỳ bảng nào khác (boards, columns, v.v.)', () async {
        final now = DateTime.utc(2026, 10, 25, 12, 0, 0);

        // 1. Arrange: Chuẩn bị dữ liệu ở bảng boards và columns
        const board = BoardModel(
          id: 'board-isolation-test',
          title: 'Bảng Thử Nghiệm Cô Lập',
          ownerId: 'user-1',
        );
        await db.insert(AppDatabase.tableBoards, board.toLocalMap());

        const col = ColumnModel(
          id: 'col-isolation-test',
          boardId: 'board-isolation-test',
          title: 'Cột Thử Nghiệm',
          position: 1000.0,
        );
        await db.insert(AppDatabase.tableColumns, col.toLocalMap());

        // Chèn dữ liệu vào bảng hàng đợi (hỗn hợp trạng thái)
        await dataSource.enqueueMutation(
          entityId: 'card-q1',
          type: MutationType.createCard,
          payload: {'title': 'Card 1'},
          createdAt: now,
        );
        await dataSource.enqueueMutation(
          entityId: 'card-q2',
          type: MutationType.createCard,
          payload: {'title': 'Card 2'},
          createdAt: now.add(const Duration(seconds: 1)),
        );

        // Đánh dấu 1 cái sang syncing và 1 cái sang failed
        final items = await dataSource.getPendingMutations();
        await dataSource.markAsSyncing([items[0].id]);
        await dataSource.markAsFailed(items[1].id, maxRetries: 1);

        // Chèn thêm 1 cái pending
        await dataSource.enqueueMutation(
          entityId: 'card-q3',
          type: MutationType.updateCard,
          payload: {'title': 'Card 3'},
          createdAt: now.add(const Duration(seconds: 2)),
        );

        // Xác nhận hàng đợi có 3 bản ghi
        final totalQueueRowsBefore = Sqflite.firstIntValue(
          await db.rawQuery(
            'SELECT COUNT(*) FROM ${AppDatabase.tablePendingMutations}',
          ),
        );
        expect(totalQueueRowsBefore, equals(3));

        // 2. Act: Gọi clearQueue
        await dataSource.clearQueue();

        // 3. Assert:
        // Hàng đợi local_pending_mutations sạch hoàn toàn 0 bản ghi
        final totalQueueRowsAfter = Sqflite.firstIntValue(
          await db.rawQuery(
            'SELECT COUNT(*) FROM ${AppDatabase.tablePendingMutations}',
          ),
        );
        expect(totalQueueRowsAfter, equals(0));
        expect(await dataSource.getPendingCount(), equals(0));
        expect(await dataSource.getPendingMutations(), isEmpty);

        // Bảng boards vẫn còn nguyên vẹn 100%
        final boardsAfter = await db.query(AppDatabase.tableBoards);
        expect(boardsAfter.length, equals(1));
        expect(boardsAfter.first['id'], equals('board-isolation-test'));
        expect(boardsAfter.first['title'], equals('Bảng Thử Nghiệm Cô Lập'));

        // Bảng columns vẫn còn nguyên vẹn 100%
        final columnsAfter = await db.query(AppDatabase.tableColumns);
        expect(columnsAfter.length, equals(1));
        expect(columnsAfter.first['id'], equals('col-isolation-test'));
        expect(columnsAfter.first['title'], equals('Cột Thử Nghiệm'));
      });
    });

    // -------------------------------------------------------------------------
    // 5. markAsSyncing & markAsCompleted Boundary Edge Cases
    // -------------------------------------------------------------------------
    group('markAsSyncing & markAsCompleted Boundary Edge Cases', () {
      test(
        'markAsSyncing với danh sách rỗng kết thúc an toàn, không sinh lỗi SQL',
        () async {
          await expectLater(dataSource.markAsSyncing([]), completes);
        },
      );

      test('markAsSyncing chỉ chuyển trạng thái pending sang syncing, bỏ qua các mutation đã failed', () async {
        await dataSource.enqueueMutation(
          entityId: 'card-test-filter',
          type: MutationType.createCard,
          payload: {'title': 'Thẻ kiểm thử'},
        );
        final list = await dataSource.getPendingMutations();
        final id = list.first.id;

        // Chuyển sang failed
        await dataSource.markAsFailed(id, maxRetries: 1);
        var row = (await db.query(
          AppDatabase.tablePendingMutations,
          where: 'id = ?',
          whereArgs: [id],
        )).first;
        expect(row['status'], equals('failed'));

        // Cố tình gọi markAsSyncing với ID đã failed
        await dataSource.markAsSyncing([id]);

        // Trạng thái vẫn phải là failed, không bị ghi đè lên syncing
        row = (await db.query(
          AppDatabase.tablePendingMutations,
          where: 'id = ?',
          whereArgs: [id],
        )).first;
        expect(row['status'], equals('failed'));
      });

      test('markAsCompleted xóa chính xác bản ghi chỉ định mà không ảnh hưởng các bản ghi khác', () async {
        await dataSource.enqueueMutation(
          entityId: 'card-complete-1',
          type: MutationType.createCard,
          payload: {'title': '1'},
        );
        await dataSource.enqueueMutation(
          entityId: 'card-complete-2',
          type: MutationType.createCard,
          payload: {'title': '2'},
        );

        final list = await dataSource.getPendingMutations();
        final id1 = list[0].id;
        final id2 = list[1].id;

        await dataSource.markAsCompleted(id1);

        final remaining = await dataSource.getPendingMutations();
        expect(remaining.length, equals(1));
        expect(remaining.first.id, equals(id2));

        // Gọi markAsCompleted với id không tồn tại
        await expectLater(dataSource.markAsCompleted('ghost-id'), completes);
      });
    });
  });
}

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:taks_management_kanban/core/database/app_database.dart';
import 'package:taks_management_kanban/features/board/data/sync/mutation_queue_local_data_source.dart';
import 'package:taks_management_kanban/features/board/data/sync/mutation_types.dart';
import 'package:taks_management_kanban/features/board/data/sync/offline_sync_worker.dart';

void main() {
  late Database db;
  late MutationQueueLocalDataSource queue;
  late OfflineSyncWorker worker;
  var account = 'A';
  setUpAll(sqfliteFfiInit);
  setUp(() async {
    db = await AppDatabase.instance.openAppDatabase(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    queue = MutationQueueLocalDataSource(database: db);
    account = 'A';
  });
  tearDown(() async {
    await worker.dispose();
    await db.close();
  });

  test('Gửi việc phụ mới tại ranh giới bảng khi còn đang đối soát', () async {
    final firstBoard = Completer<void>();
    final nextBoard = Completer<void>();
    final finish = Completer<void>();
    final sent = <MutationType?>[];
    worker = OfflineSyncWorker(
      queue: queue,
      accountId: () => account,
      isConnected: () async => true,
      send: (mutation) async => sent.add(mutation.type),
      reconcile: (drain) async {
        firstBoard.complete();
        await nextBoard.future;
        expect(await drain(), isTrue);
        await finish.future;
      },
    );
    final running = worker.sync();
    await firstBoard.future;
    try {
      await queue.enqueueMutation(
        entityId: 'subtask',
        type: MutationType.updateSubtask,
        payload: {'card_id': 'card', 'is_completed': false},
      );
      nextBoard.complete();
      for (var i = 0; i < 100 && sent.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(sent, [MutationType.updateSubtask]);
      expect(await queue.getPendingMutations(), isEmpty);
    } finally {
      if (!nextBoard.isCompleted) nextBoard.complete();
      finish.complete();
      await running;
    }
  });

  test(
    'Làm mới giao diện đợi một lượt đồng bộ, không đợi lượt nối tiếp',
    () async {
      final started = Completer<void>();
      final firstPass = Completer<void>();
      final nextStarted = Completer<void>();
      final nextPass = Completer<void>();
      var passes = 0;
      worker = OfflineSyncWorker(
        queue: queue,
        accountId: () => account,
        isConnected: () async => true,
        send: (_) async {},
        reconcile: (_) async {
          if (++passes == 1) {
            started.complete();
            await firstPass.future;
          } else {
            nextStarted.complete();
            await nextPass.future;
          }
        },
      );
      final running = worker.sync();
      await started.future;
      final refresh = worker.refresh();
      final queued = worker.sync();
      firstPass.complete();
      try {
        await refresh.timeout(const Duration(seconds: 1));
        await nextStarted.future;
        expect(passes, 2);
      } finally {
        nextPass.complete();
        await Future.wait([running, queued]);
      }
    },
  );

  test(
    'Nhiều yêu cầu làm mới cùng dùng lượt đang chạy, không thêm lượt',
    () async {
      final started = Completer<void>();
      final release = Completer<void>();
      var passes = 0;
      worker = OfflineSyncWorker(
        queue: queue,
        accountId: () => account,
        isConnected: () async => true,
        send: (_) async {},
        reconcile: (_) async {
          passes++;
          if (!started.isCompleted) started.complete();
          await release.future;
        },
      );
      final running = worker.sync();
      await started.future;
      final first = worker.refresh();
      final second = worker.refresh();
      release.complete();
      await Future.wait([running, first, second]);
      expect(passes, 1);
    },
  );

  test('RA08: Hủy worker cũ không bỏ quyền điều phối của worker mới', () async {
    final old = OfflineSyncWorker(
      queue: queue,
      accountId: () => 'A',
      isConnected: () async => false,
      send: (_) async {},
    )..start();
    worker = OfflineSyncWorker(
      queue: queue,
      accountId: () => 'B',
      isConnected: () async => false,
      send: (_) async {},
    )..start();
    await old.dispose();
    expect(MutationQueueLocalDataSource.workerAccount, 'B');
  });

  test(
    'OFF-04: Tạm dừng ứng dụng giữ queue, hoạt động lại tiếp tục gửi',
    () async {
      await queue.enqueueMutation(
        entityId: 'card',
        type: MutationType.updateCard,
        payload: {'title': 'Thẻ'},
      );
      var sent = 0;
      worker = OfflineSyncWorker(
        queue: queue,
        accountId: () => account,
        isConnected: () async => true,
        send: (_) async {
          sent++;
        },
      );
      worker.setActive(false);
      await worker.sync();
      expect(sent, 0);
      worker.setActive(true);
      await worker.sync();
      expect(sent, 1);
    },
  );

  test(
    'OFF-04: Gửi lại tự động có giới hạn, giữ queue khi mạng lỗi kéo dài',
    () async {
      await queue.enqueueMutation(
        entityId: 'card',
        type: MutationType.updateCard,
        payload: {'title': 'Thẻ'},
      );
      var attempts = 0;
      final fourth = Completer<void>();
      worker = OfflineSyncWorker(
        queue: queue,
        accountId: () => account,
        isConnected: () async => true,
        retryDelay: (_) => Duration.zero,
        send: (_) async {
          if (++attempts == 4) fourth.complete();
          throw TimeoutException('Mạng chưa phục hồi');
        },
      );
      worker.start();
      await fourth.future.timeout(const Duration(seconds: 3));
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(attempts, 4);
      expect(await queue.getPendingCount(), 1);
    },
  );

  test(
    'OFF-04: Khi worker hoạt động, đường trực tuyến không gửi riêng',
    () async {
      AppDatabase.instance.accountIdProvider = () => account;
      addTearDown(() {
        AppDatabase.instance.accountIdProvider = null;
      });
      await queue.enqueueMutation(
        entityId: 'card',
        type: MutationType.updateCard,
        payload: {'title': 'Thẻ'},
      );
      final mutation = (await queue.getPendingMutations()).single;
      final network = Completer<bool>();
      var direct = 0;
      worker = OfflineSyncWorker(
        queue: queue,
        accountId: () => account,
        isConnected: () => network.future,
        send: (_) async {},
      );
      worker.start();
      await queue.dispatch(mutation, () async {
        direct++;
        return true;
      });
      network.complete(true);
      await worker.sync();
      expect(direct, 0);
      expect(await queue.getPendingCount(), 0);
    },
  );

  test('OFF-04: Gửi hơn một lô và phục hồi lệnh đang gửi khi mở lại', () async {
    for (var i = 0; i < 65; i++) {
      await queue.enqueueMutation(
        entityId: 'card-$i',
        type: MutationType.updateCard,
        payload: {'title': 'Thẻ $i'},
      );
    }
    final first = (await queue.getPendingMutations()).first;
    await queue.markAsSyncing([first.id]);
    final sent = <String>[];
    worker = OfflineSyncWorker(
      queue: queue,
      accountId: () => account,
      isConnected: () async => true,
      send: (m) async {
        sent.add(m.entityId);
      },
    );
    await worker.sync();
    expect(sent.toSet().length, 65);
    expect(await queue.getPendingCount(), 0);
  });

  test(
    'OFF-04: Nhiều tín hiệu không gửi đồng thời hoặc xác nhận lệnh mới',
    () async {
      await queue.enqueueMutation(
        entityId: 'card',
        type: MutationType.updateCard,
        payload: {'title': 'Cũ'},
      );
      final started = Completer<void>();
      final release = Completer<void>();
      var active = 0;
      var peak = 0;
      final titles = <String>[];
      worker = OfflineSyncWorker(
        queue: queue,
        accountId: () => account,
        isConnected: () async => true,
        send: (m) async {
          active++;
          if (active > peak) peak = active;
          titles.add(m.payloadMap['title'] as String);
          if (titles.length == 1) {
            started.complete();
            await release.future;
          }
          active--;
        },
      );
      final running = worker.sync();
      await started.future;
      await queue.enqueueMutation(
        entityId: 'card',
        type: MutationType.updateCard,
        payload: {'title': 'Mới'},
      );
      final second = worker.sync();
      release.complete();
      await Future.wait([running, second]);
      expect(peak, 1);
      expect(titles, ['Cũ', 'Mới']);
      expect(await queue.getPendingCount(), 0);
    },
  );

  test(
    'OFF-04: Lỗi quyền được giữ có lý do, lệnh độc lập vẫn tiến triển',
    () async {
      for (final id in ['denied', 'allowed']) {
        await queue.enqueueMutation(
          entityId: id,
          type: MutationType.updateCard,
          payload: {'title': 'Thẻ'},
        );
      }
      worker = OfflineSyncWorker(
        queue: queue,
        accountId: () => account,
        isConnected: () async => true,
        send: (m) async {
          if (m.entityId == 'denied') {
            throw const PostgrestException(
              message: 'Không có quyền',
              code: '42501',
            );
          }
        },
      );
      await worker.sync();
      expect(await queue.getPendingCount(), 0);
      expect(await queue.protectedEntityIds(), {'denied'});
      expect((await queue.getFailures()).keys, ['denied']);
    },
  );

  test('OFF-04: Mạng không truy cập được giữ lệnh chờ', () async {
    await queue.enqueueMutation(
      entityId: 'card',
      type: MutationType.updateCard,
      payload: {'title': 'Thẻ'},
    );
    worker = OfflineSyncWorker(
      queue: queue,
      accountId: () => account,
      isConnected: () async => true,
      send: (_) async => throw TimeoutException('Hết thời gian'),
    );
    await worker.sync();
    expect(await queue.getPendingCount(), 1);
    expect(await queue.getFailures(), isEmpty);
  });

  test(
    'OFF-04: Đổi tài khoản giữa yêu cầu giữ ACK cũ và dừng lượt gửi',
    () async {
      await queue.enqueueMutation(
        entityId: 'card',
        type: MutationType.updateCard,
        payload: {'title': 'Thẻ'},
      );
      worker = OfflineSyncWorker(
        queue: queue,
        accountId: () => account,
        isConnected: () async => true,
        send: (_) async {
          account = 'B';
        },
      );
      await worker.sync();
      expect(await queue.getPendingCount(), 1);
    },
  );

  test('OFF-04: Lệnh con ở đầu queue không chặn tạo cha nằm sau', () async {
    await queue.enqueueMutation(
      entityId: 'card',
      type: MutationType.createCard,
      payload: {'column_id': 'column'},
    );
    await queue.enqueueMutation(
      entityId: 'column',
      type: MutationType.createColumn,
      payload: {'title': 'Cột'},
    );
    final sent = <String>[];
    worker = OfflineSyncWorker(
      queue: queue,
      accountId: () => account,
      isConnected: () async => true,
      send: (m) async {
        sent.add(m.entityId);
      },
    );
    await worker.sync();
    expect(sent, ['column', 'card']);
  });
}

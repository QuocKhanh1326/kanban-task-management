import 'package:taks_management_kanban/features/board/domain/entities/card_assignee.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
// ignore: depend_on_referenced_packages
import 'package:http/testing.dart';
import 'package:mocktail/mocktail.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:taks_management_kanban/core/database/app_database.dart';
import 'package:taks_management_kanban/features/board/data/sync/mutation_queue_local_data_source.dart';
import 'package:taks_management_kanban/features/board/data/sync/mutation_types.dart';
import 'package:taks_management_kanban/core/database/sync_metadata_local_data_source.dart';
import 'package:taks_management_kanban/core/services/network_info_service.dart';
import 'package:taks_management_kanban/features/board/data/sync/offline_sync_worker.dart';
import 'package:taks_management_kanban/core/services/uuid_service.dart';
import 'package:taks_management_kanban/features/board/data/datasources/board_local_data_source.dart';
import 'package:taks_management_kanban/features/board/data/datasources/board_remote_data_source.dart';
import 'package:taks_management_kanban/features/board/data/datasources/card_local_data_source.dart';
import 'package:taks_management_kanban/features/board/data/datasources/card_remote_data_source.dart';
import 'package:taks_management_kanban/features/board/data/datasources/offline_mutation_remote_data_source.dart';
import 'package:taks_management_kanban/features/board/data/models/board_model.dart';
import 'package:taks_management_kanban/features/board/data/models/card_model.dart';
import 'package:taks_management_kanban/features/board/data/models/column_model.dart';
import 'package:taks_management_kanban/features/board/data/models/label_model.dart';
import 'package:taks_management_kanban/features/board/data/models/subtask_model.dart';
import 'package:taks_management_kanban/features/board/data/repositories/board_repository_impl.dart';
import 'package:taks_management_kanban/features/board/data/repositories/card_repository_impl.dart';
import 'package:taks_management_kanban/features/board/data/repositories/offline_cache_reconciler.dart';
import 'package:taks_management_kanban/features/comment/data/datasources/comment_local_data_source.dart';
import 'package:taks_management_kanban/features/comment/data/datasources/comment_remote_data_source.dart';
import 'package:taks_management_kanban/features/comment/data/repositories/comment_repository.dart';

class _BoardRemote extends Mock implements BoardRemoteDataSource {}

class _CardRemote extends Mock implements CardRemoteDataSource {}

class _CommentRemote extends Mock implements CommentRemoteDataSource {}

class _OfflineNetwork extends NetworkInfoService {
  @override
  Future<bool> get isConnected async => false;
}

void main() {
  const account = 'qa-account';
  const boardId = 'qa-board';
  const columnId = 'qa-column';
  const otherColumnId = 'qa-column-other';
  late Database db;
  late String path;
  late Directory directory;
  late BoardLocalDataSource boardLocal;
  late CardLocalDataSource cardLocal;
  late CommentLocalDataSource commentLocal;
  late MutationQueueLocalDataSource queue;
  late CardRepositoryImpl cards;
  late BoardRepositoryImpl boards;
  late CommentRepositoryImpl comments;
  OfflineSyncWorker? worker;
  SupabaseClient? client;
  final results = <String, dynamic>{
    'environment': {
      'os': Platform.operatingSystem,
      'os_version': Platform.operatingSystemVersion,
      'dart': Platform.version,
      'processors': Platform.numberOfProcessors,
      'runner': 'Flutter tester / SQLite FFI',
      'network': 'giả lập',
    },
    'measurements': <String, dynamic>{},
  };
  final measurements = results['measurements'] as Map<String, dynamic>;

  Future<void> open(String filename) async {
    db = await AppDatabase.instance.openAppDatabase(
      path: filename,
      factory: databaseFactoryFfi,
    );
    boardLocal = BoardLocalDataSource(database: db);
    cardLocal = CardLocalDataSource(database: db);
    commentLocal = CommentLocalDataSource(database: db);
    queue = MutationQueueLocalDataSource(database: db);
    final metadata = SyncMetadataLocalDataSource(database: db);
    cards = CardRepositoryImpl(
      remoteDataSource: _CardRemote(),
      localDataSource: cardLocal,
      mutationQueue: queue,
      syncMetadata: metadata,
      networkInfo: _OfflineNetwork(),
    );
    boards = BoardRepositoryImpl(
      remoteDataSource: _BoardRemote(),
      localDataSource: boardLocal,
      cardLocalDataSource: cardLocal,
      mutationQueue: queue,
      syncMetadata: metadata,
      networkInfo: _OfflineNetwork(),
    );
    comments = CommentRepositoryImpl(
      remoteDataSource: _CommentRemote(),
      localDataSource: commentLocal,
      mutationQueue: queue,
      syncMetadata: metadata,
      networkInfo: _OfflineNetwork(),
    );
  }

  setUpAll(sqfliteFfiInit);
  setUp(() async {
    worker = null;
    client = null;
    AppDatabase.instance.accountIdProvider = () => account;
    directory = await Directory(
      p.join(
        Directory.current.path,
        'build',
        'offline_preflight',
        UuidService.generate(),
      ),
    ).create(recursive: true);
    path = p.join(directory.path, 'offline.db');
    await open(path);
    await boardLocal.saveBoard(
      const BoardModel(
        id: boardId,
        title: 'Bảng kiểm chứng ngoại tuyến',
        ownerId: account,
      ),
    );
    await cardLocal.saveColumns(boardId, const [
      ColumnModel(
        id: columnId,
        boardId: boardId,
        title: 'Cần làm',
        position: 65536,
      ),
      ColumnModel(
        id: otherColumnId,
        boardId: boardId,
        title: 'Đang làm',
        position: 131072,
      ),
    ]);
  });
  tearDown(() async {
    await worker?.dispose();
    await client?.dispose();
    await AppDatabase.instance.close();
    AppDatabase.instance.accountIdProvider = null;
  });
  tearDownAll(() async {
    results['recorded_at_utc'] = DateTime.now().toUtc().toIso8601String();
    final output = File(
      p.join(
        Directory.current.path,
        'build',
        'offline_preflight',
        'metrics.json',
      ),
    );
    await output.writeAsString(
      const JsonEncoder.withIndent('  ').convert(results),
    );
    // Giữ tệp SQLite trong build để có thể kiểm tra lại, không tự xóa dữ liệu thử.
    // ignore: avoid_print
    print('OFF-05: số đo máy chủ tại ${output.path}');
  });

  test('OFF-05: Xóa bị từ chối phục hồi bản máy chủ, giữ lỗi và bảo vệ bản sửa mới', () async {
    const card = CardModel(
      id: 'denied-delete',
      boardId: boardId,
      columnId: columnId,
      title: 'Máy chủ giữ lại',
      position: 65536,
    );
    await cardLocal.saveCard(card);
    await cards.deleteCard(card.id);
    await queue.failIfUnchanged(
      (await queue.getPendingMutations()).single,
      'Không có quyền xóa',
    );
    client = SupabaseClient(
      'https://example.supabase.co',
      'anon',
      httpClient: MockClient((request) async {
        final cursor =
            request.url.queryParameters['id']?.startsWith('gt.') == true;
        final rows = cursor
            ? <Map<String, dynamic>>[]
            : switch (request.url.pathSegments.last) {
                'boards' => [
                  {'id': boardId, 'owner_id': account, 'title': 'Bảng'},
                ],
                'columns' => [
                  {
                    'id': columnId,
                    'board_id': boardId,
                    'title': 'Cột',
                    'position': 65536,
                  },
                ],
                'cards' => [
                  {
                    'id': card.id,
                    'board_id': boardId,
                    'column_id': columnId,
                    'title': 'Máy chủ giữ lại',
                    'position': 65536,
                  },
                ],
                _ => <Map<String, dynamic>>[],
              };
        return http.Response(
          jsonEncode(rows),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    final reconcile = OfflineCacheReconciler(client!, database: db);
    await reconcile.reconcile();
    final restored = await cardLocal.getCardById(card.id);
    expect(restored?.title, 'Máy chủ giữ lại');
    expect((await queue.getFailures()).keys, [card.id]);
    await cardLocal.saveCard(restored!.copyWith(title: 'Bản sửa chưa gửi'));
    await queue.enqueueMutation(
      entityId: card.id,
      type: MutationType.updateCard,
      payload: {'title': 'Bản sửa chưa gửi'},
    );
    await reconcile.reconcile();
    expect((await cardLocal.getCardById(card.id))!.title, 'Bản sửa chưa gửi');
  });

  test('OFF-05: Thẻ, việc phụ, nhãn, phân công và bình luận còn nguyên sau đóng/mở tệp', () async {
    final card = await cards.createCard(
      boardId: boardId,
      columnId: columnId,
      title: 'Bản đầu',
      position: 65536,
    );
    await cards.updateCard(
      card.copyWith(
        title: 'Bản đã sửa',
        isCompleted: true,
        priority: 'HIGH',
        subtasks: [
          SubtaskModel(
            id: 'qa-subtask',
            cardId: card.id,
            title: 'Việc phụ',
            position: 65536,
          ).toEntity(),
        ],
        labels: [
          const LabelModel(
            id: 'qa-label',
            boardId: boardId,
            name: 'Quan trọng',
            colorHex: '#6366F1',
          ).toEntity(),
        ],
        assignees: [CardAssignee(id: account, name: 'Người kiểm chứng')],
      ),
    );
    final comment = await comments.addComment(card.id, 'Nội dung khi mất mạng');
    await cards.updateCardPosition(
      cardId: card.id,
      targetColumnId: otherColumnId,
      newPosition: 131072,
    );
    final before = await queue.getPendingMutations();
    await AppDatabase.instance.close();
    await open(path);
    final restored = (await cards.fetchCards(boardId)).single;
    expect(restored.id, card.id);
    expect(restored.title, 'Bản đã sửa');
    expect(restored.isCompleted, isTrue);
    expect(restored.priority, 'HIGH');
    expect(restored.columnId, otherColumnId);
    expect(restored.subtasks.single.id, 'qa-subtask');
    expect(restored.labels.single.id, 'qa-label');
    expect(restored.assignees.single.id, account);
    expect((await comments.getComments(card.id)).single.id, comment.id);
    expect(restored.commentsCount, 1);
    expect(await queue.getPendingMutations(), before);
    expect((await db.rawQuery('PRAGMA foreign_key_check')), isEmpty);
  });

  test('OFF-05: Ảnh tệp tại thời điểm syncing phục hồi sau mất ACK mà không tạo UUID mới', () async {
    final column = await boards.createColumn(
      boardId: boardId,
      title: 'Cột mới',
      position: 196608,
    );
    final mutation = (await queue.getPendingMutations()).single;
    final started = Completer<void>();
    final release = Completer<void>();
    var posts = 0;
    client = SupabaseClient(
      'https://example.supabase.co',
      'anon',
      httpClient: MockClient((request) async {
        if (request.method == 'POST') {
          posts++;
          started.complete();
          await release.future;
          throw TimeoutException('Máy chủ đã ghi, thiết bị chưa nhận phản hồi');
        }
        return http.Response(
          jsonEncode({
            'id': column.id,
            'board_id': boardId,
            'title': 'Cột mới',
            'position': 196608,
          }),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    final source = OfflineMutationRemoteDataSource(client!);
    final sending = queue.dispatch(mutation, () => source.send(mutation));
    final failure = expectLater(sending, throwsA(isA<TimeoutException>()));
    await started.future;
    final snapshot = p.join(directory.path, 'interrupted.db');
    await File(path).copy(snapshot);
    release.complete();
    await failure;
    await AppDatabase.instance.close();
    await open(snapshot);
    final persisted = (await db.query(AppDatabase.tablePendingMutations))
        .single;
    expect(persisted['status'], 'syncing');
    expect(persisted['retry_count'], 1);
    worker = OfflineSyncWorker(
      queue: queue,
      send: source.send,
      accountId: () => account,
      isConnected: () async => true,
    );
    await worker!.sync();
    expect(posts, 1);
    expect(await queue.getPendingCount(), 0);
    expect(await queue.getFailures(), isEmpty);
    expect(
      (await cardLocal.getColumns(boardId))
          .where((c) => c.id == column.id)
          .length,
      1,
    );
  });

  test(
    'OFF-05: Kết nối lại và 500 tín hiệu mạng không tạo lượt gửi đồng thời',
    () async {
      await queue.enqueueMutation(
        entityId: 'qa-card',
        type: MutationType.updateCard,
        payload: {'title': 'Mới'},
      );
      var connected = false;
      var sends = 0;
      final network = StreamController<bool>.broadcast();
      final entered = Completer<void>();
      final release = Completer<void>();
      worker = OfflineSyncWorker(
        queue: queue,
        accountId: () => account,
        isConnected: () async => connected,
        connectivityChanges: network.stream,
        send: (_) async {
          sends++;
          entered.complete();
          await release.future;
        },
      );
      worker!.start();
      await worker!.sync();
      expect(sends, 0);
      connected = true;
      network.add(true);
      await entered.future;
      for (var i = 0; i < 500; i++) {
        network.add(true);
      }
      release.complete();
      await worker!.sync();
      expect(sends, 1);
      expect(await queue.getPendingCount(), 0);
      await worker!.dispose();
      worker = null;
      await network.close();
    },
  );

  test('OFF-05: Hơn 50 lệnh con bị chặn không làm đói lệnh độc lập', () async {
    await queue.enqueueMutation(
      entityId: 'failed-column',
      type: MutationType.createColumn,
      payload: {'board_id': boardId, 'title': 'Cột lỗi'},
    );
    await queue.failIfUnchanged(
      (await queue.getPendingMutations()).single,
      'Chưa có quyền tạo cột',
    );
    for (var i = 0; i < 60; i++) {
      await queue.enqueueMutation(
        entityId: 'blocked-$i',
        type: MutationType.createCard,
        payload: {'column_id': 'failed-column', 'title': 'Chờ cha'},
      );
    }
    await queue.enqueueMutation(
      entityId: 'independent',
      type: MutationType.updateCard,
      payload: {'title': 'Độc lập'},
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
    await worker!.sync();
    expect(sent, ['independent']);
    expect(await queue.getPendingCount(), 60);
    expect((await queue.getFailures()).keys, ['failed-column']);
  });

  test(
    'OFF-05: Lỗi quyền tồn tại sau mở lại và chỉ gửi khi người dùng thử lại',
    () async {
      await queue.enqueueMutation(
        entityId: 'denied',
        type: MutationType.updateCard,
        payload: {'title': 'Chưa gửi'},
      );
      worker = OfflineSyncWorker(
        queue: queue,
        accountId: () => account,
        isConnected: () async => true,
        send: (_) async {
          throw const PostgrestException(
            message: 'Không có quyền',
            code: '42501',
          );
        },
      );
      await worker!.sync();
      await worker!.dispose();
      worker = null;
      await AppDatabase.instance.close();
      await open(path);
      expect((await queue.getFailures()).keys, ['denied']);
      var sends = 0;
      worker = OfflineSyncWorker(
        queue: queue,
        accountId: () => account,
        isConnected: () async => true,
        send: (_) async {
          sends++;
        },
      );
      await worker!.sync();
      expect(sends, 0);
      await worker!.retryFailed();
      expect(sends, 1);
      expect(await queue.getFailures(), isEmpty);
      expect(await queue.protectedEntityIds(), isEmpty);
    },
  );

  test(
    'OFF-05: 500 lần kéo và 50 lần sửa vẫn gộp thành một lệnh tạo bền vững',
    () async {
      final card = await cards.createCard(
        boardId: boardId,
        columnId: columnId,
        title: 'Đầu',
        position: 65536,
      );
      for (var i = 1; i <= 500; i++) {
        await cards.updateCardPosition(
          cardId: card.id,
          targetColumnId: i.isEven ? otherColumnId : columnId,
          newPosition: i * 65536,
        );
        if (i % 10 == 0) {
          await cards.updateCard(
            (await cardLocal.getCardById(card.id))!
                .copyWith(title: 'Lần ${i ~/ 10}')
                .toEntity(),
          );
        }
      }
      await AppDatabase.instance.close();
      await open(path);
      final command = (await queue.getPendingMutations()).single;
      expect(command.type, MutationType.createCard);
      expect(command.entityId, card.id);
      expect(command.payloadMap['column_id'], otherColumnId);
      expect(command.payloadMap['position'], 32768000);
      expect(command.payloadMap['title'], 'Lần 50');
      expect((await cardLocal.getCardById(card.id))!.title, 'Lần 50');
      measurements['compaction'] = {'input': 551, 'stored': 1};
    },
  );

  for (final size in [50, 500, 1000]) {
    test('OFF-05: Đọc cache $size thẻ đủ quan hệ và ghi số đo FFI', () async {
      await cardLocal.saveCards(
        boardId,
        List.generate(size, (i) {
          final id = 'load-card-$i';
          return CardModel(
            id: id,
            boardId: boardId,
            columnId: i.isEven ? columnId : otherColumnId,
            title: 'Thẻ $i',
            position: (i + 1) * 65536,
            commentsCount: 4,
            attachmentsCount: 2,
            subtasks: [
              SubtaskModel(
                id: 'task-$i',
                cardId: id,
                title: 'Việc phụ',
                position: 65536,
              ),
            ],
            labels: [
              const LabelModel(
                id: 'load-label',
                boardId: boardId,
                name: 'Nhãn',
                colorHex: '#6366F1',
              ),
            ],
            assignees: [
              {'id': account, 'name': 'Người kiểm chứng'},
            ],
          );
        }),
      );
      await cards.fetchCards(boardId);
      final samples = <int>[];
      for (var i = 0; i < 7; i++) {
        final watch = Stopwatch()..start();
        final loaded = await cards.fetchCards(boardId);
        watch.stop();
        samples.add(watch.elapsedMicroseconds);
        expect(loaded.length, size);
        expect(
          loaded.every(
            (c) =>
                c.subtasks.length == 1 &&
                c.labels.length == 1 &&
                c.assignees.length == 1 &&
                c.commentsCount == 4 &&
                c.attachmentsCount == 2,
          ),
          isTrue,
        );
      }
      final sorted = [...samples]..sort();
      measurements['cache_$size'] = {
        'samples_us': samples,
        'median_us': sorted[3],
        'p95_us': sorted[6],
        'min_us': sorted.first,
        'max_us': sorted.last,
      };
    });
  }
  for (final size in [1, 50, 500]) {
    test(
      'OFF-05: Tiêu queue $size lệnh qua nhiều lô và ghi số đo không gồm mạng',
      () async {
        for (var i = 0; i < size; i++) {
          await queue.enqueueMutation(
            entityId: 'drain-$i',
            type: MutationType.updateCard,
            payload: {'title': 'Thẻ $i'},
          );
        }
        final sent = <String>{};
        worker = OfflineSyncWorker(
          queue: queue,
          accountId: () => account,
          isConnected: () async => true,
          send: (m) async {
            expect(sent.add(m.entityId), isTrue);
          },
        );
        final watch = Stopwatch()..start();
        await worker!.sync();
        watch.stop();
        expect(sent.length, size);
        expect(await queue.getPendingCount(), 0);
        expect(await queue.protectedEntityIds(), isEmpty);
        measurements['queue_$size'] = {
          'mutations': size,
          'duration_us': watch.elapsedMicroseconds,
          'transport': 'giả lập, không đo API hoặc Internet',
        };
      },
    );
  }
}

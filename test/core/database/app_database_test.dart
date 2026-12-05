import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
// Thời gian giả giúp kiểm tra giao dịch chậm mà không chờ thực tế.
// ignore: depend_on_referenced_packages
import 'package:fake_async/fake_async.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:taks_management_kanban/core/database/app_database.dart';
import 'package:taks_management_kanban/features/board/data/sync/mutation_queue_local_data_source.dart';
import 'package:taks_management_kanban/features/board/data/sync/mutation_types.dart';
import 'package:taks_management_kanban/features/board/data/datasources/board_local_data_source.dart';
import 'package:taks_management_kanban/features/board/data/datasources/card_local_data_source.dart';
import 'package:taks_management_kanban/core/errors/failures.dart';
import 'package:taks_management_kanban/features/board/data/sync/pending_mutation_model.dart';
import 'package:taks_management_kanban/core/database/models/sync_metadata_model.dart';
import 'package:taks_management_kanban/features/board/data/models/board_model.dart';
import 'package:taks_management_kanban/features/board/data/models/card_model.dart';
import 'package:taks_management_kanban/features/board/data/models/subtask_model.dart';

class _DiagnosticDatabase extends Mock implements Database {}

class _OpeningDatabaseFactory extends Mock implements DatabaseFactory {}

class _DiagnosticTransaction extends Fake implements Transaction {}

void main() {
  // Khởi tạo SQLite FFI engine cho môi trường kiểm thử headless
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late Database db;

  setUp(() async {
    // Mở cơ sở dữ liệu in-memory cô lập tuyệt đối cho từng ca kiểm thử
    db = await AppDatabase.instance.openAppDatabase(path: inMemoryDatabasePath);
  });

  tearDown(() async {
    // Đóng kết nối và giải phóng vùng nhớ in-memory
    await AppDatabase.instance.close();
  });

  test('Dấu sao: nâng SQLite 4 lên 5 giữ bảng và hàng đợi hiện có', () async {
    final legacy = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    try {
      await legacy.execute(
        'CREATE TABLE local_boards (id TEXT PRIMARY KEY, title TEXT)',
      );
      await legacy.execute(
        'CREATE TABLE local_pending_mutations (id TEXT PRIMARY KEY, payload TEXT)',
      );
      await legacy.insert('local_boards', {
        'id': 'b',
        'title': 'Bảng đang dùng',
      });
      await legacy.insert('local_pending_mutations', {
        'id': 'q',
        'payload': 'Ý định chưa gửi',
      });
      await AppDatabase.onUpgrade(legacy, 4, 5);
      final board = (await legacy.query('local_boards')).single;
      expect(board['title'], 'Bảng đang dùng');
      expect(board['is_starred'], 0);
      expect(
        (await legacy.query('local_pending_mutations')).single['payload'],
        'Ý định chưa gửi',
      );
    } finally {
      await legacy.close();
    }
  });

  for (final viaRoot in [false, true]) {
    test(
      'RA-03C: ${viaRoot ? 'Gốc ứng dụng' : 'Vùng tài khoản'} đóng chờ kết nối đang mở',
      () async {
        final store = AppDatabase.instance.forAccount('opening-close-$viaRoot');
        final factory = _OpeningDatabaseFactory();
        final connection = _DiagnosticDatabase();
        final started = Completer<void>();
        final finish = Completer<Database>();
        var isOpen = true;
        when(() => connection.isOpen).thenAnswer((_) => isOpen);
        when(() => connection.close()).thenAnswer((_) async => isOpen = false);
        when(() => factory.openDatabase(any(), options: any(named: 'options')))
            .thenAnswer((_) {
              if (!started.isCompleted) started.complete();
              return finish.future;
            });
        final opening = store.openAppDatabase(
          path: 'controlled.db',
          factory: factory,
        );
        await started.future;
        var closed = false;
        final closing = (viaRoot ? AppDatabase.instance.close() : store.close())
            .then((_) => closed = true);
        await Future<void>.delayed(Duration.zero);
        final closedBeforeOpeningFinished = closed;
        finish.complete(connection);
        await opening;
        await closing;

        expect(closedBeforeOpeningFinished, isFalse);
        expect(isOpen, isFalse);
        verify(() => connection.close()).called(1);
      },
    );
  }

  test(
    'RA-03C: Lỗi mở được trả về khi đóng và lần mở sau có thể thử lại',
    () async {
      final store = AppDatabase.instance.forAccount('opening-failure');
      final factory = _OpeningDatabaseFactory();
      final connection = _DiagnosticDatabase();
      final finish = Completer<Database>();
      final failure = StateError('Không mở được kết nối thử nghiệm.');
      var isOpen = true;
      when(() => connection.isOpen).thenAnswer((_) => isOpen);
      when(() => connection.close()).thenAnswer((_) async => isOpen = false);
      when(() => factory.openDatabase(any(), options: any(named: 'options')))
          .thenAnswer((_) => finish.future);
      final opening = store.openAppDatabase(
        path: 'controlled.db',
        factory: factory,
      );
      final openingResult = expectLater(opening, throwsA(same(failure)));
      final closingResult = expectLater(store.close(), throwsA(same(failure)));
      finish.completeError(failure);
      await Future.wait([openingResult, closingResult]);

      when(() => factory.openDatabase(any(), options: any(named: 'options')))
          .thenAnswer((_) async => connection);
      expect(
        await store.openAppDatabase(path: 'controlled.db', factory: factory),
        same(connection),
      );
      await store.close();
      expect(isOpen, isFalse);
    },
  );

  test('OFF-DB: Giao dịch chậm ghi nguồn gọi; hoàn tất hủy cảnh báo', () {
    final database = _DiagnosticDatabase();
    final transaction = _DiagnosticTransaction();
    when(() => database.transaction<void>(any())).thenAnswer((invocation) {
      return (invocation.positionalArguments.single
          as Future<void> Function(Transaction))(transaction);
    });
    final messages = <String>[];
    final previous = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {
      if (message != null) messages.add(message);
    };
    addTearDown(() => debugPrint = previous);
    fakeAsync((clock) {
      final finish = Completer<void>();
      AppDatabase.transaction<void>(database, (_) => finish.future);
      clock.flushMicrotasks();
      clock.elapse(const Duration(seconds: 6));
      expect(messages.join('\n'), contains('[SQLite]'));
      expect(messages.join('\n'), contains('app_database_test.dart'));
      finish.complete();
      clock.flushMicrotasks();
      messages.clear();
      AppDatabase.transaction<void>(database, (_) async {});
      clock.flushMicrotasks();
      clock.elapse(const Duration(seconds: 6));
      expect(messages, isEmpty);
      expect(clock.nonPeriodicTimerCount, 0);
    });
  });

  test(
    'OFF-DB: Nguồn mặc định không tự khóa sau phục hồi dữ liệu cũ',
    () async {
      final root = AppDatabase.instance;
      await db.insert(AppDatabase.tableBoards, {
        'id': 'legacy-lock',
        'title': 'Bảng cũ',
      });
      await db.insert(AppDatabase.tableColumns, {
        'id': 'legacy-column',
        'board_id': 'legacy-lock',
        'title': 'Cần làm',
        'position': 1,
      });
      await root
          .forAccount('lock-account')
          .openAppDatabase(path: inMemoryDatabasePath);
      root.accountIdProvider = () => 'lock-account';
      addTearDown(() => root.accountIdProvider = null);
      final target = await root.database;
      final boards = BoardLocalDataSource();
      final queue = MutationQueueLocalDataSource();
      await AppDatabase.inAccount(
        () => AppDatabase.transaction(target, (txn) async {
          final executor = await AppDatabase.executor(
            null,
            root,
          ).timeout(const Duration(seconds: 1));
          expect(identical(executor, txn), isTrue);
          expect((await boards.getBoards()).single.id, 'legacy-lock');
          await boards.saveBoard(
            const BoardModel(
              id: 'nested-write',
              title: 'Ghi cùng giao dịch',
              ownerId: 'lock-account',
            ),
          );
          const card = CardModel(
            id: 'nested-card',
            boardId: 'legacy-lock',
            columnId: 'legacy-column',
            title: 'Ghi cục bộ cùng hàng đợi',
            position: 1,
          );
          await queue.mutate(
            entityId: card.id,
            type: MutationType.createCard,
            payload: card.toLocalMap(),
            write: () => CardLocalDataSource().saveCard(card),
          );
          expect(await queue.getPendingCount(), 1);
        }),
      );
      expect(
        (await boards.getBoards()).map((b) => b.id),
        contains('nested-write'),
      );
      expect(
        (await CardLocalDataSource().getCardById('nested-card'))?.title,
        'Ghi cục bộ cùng hàng đợi',
      );
    },
  );

  test('OFF-DB: Giao dịch từ chối nguồn trỏ sang cơ sở dữ liệu khác', () async {
    final root = AppDatabase.instance;
    final other = root.forAccount('other-transaction');
    final otherDb = await other.openAppDatabase(path: inMemoryDatabasePath);
    await AppDatabase.transaction(db, (_) async {
      await expectLater(AppDatabase.executor(otherDb, root), throwsStateError);
      await expectLater(AppDatabase.executor(null, other), throwsStateError);
    });
  });

  test(
    'OFF-DB: Đổi tài khoản vẫn bị chặn trước khi dùng executor của giao dịch',
    () async {
      final root = AppDatabase.instance;
      var account = 'transaction-a';
      final target = await root
          .forAccount(account)
          .openAppDatabase(path: inMemoryDatabasePath);
      root.accountIdProvider = () => account;
      addTearDown(() => root.accountIdProvider = null);
      await AppDatabase.inAccount(
        () => AppDatabase.transaction(target, (_) async {
          account = 'transaction-b';
          try {
            await expectLater(
              AppDatabase.executor(null, root),
              throwsStateError,
            );
          } finally {
            account = 'transaction-a';
          }
        }),
      );
    },
  );

  test('OFF-03-B: Cache và queue được giữ riêng cho mỗi tài khoản', () async {
    final root = AppDatabase.instance;
    String? account = 'account-a';
    expect(() => root.accountIdProvider = (() => account), returnsNormally);
    addTearDown(() => root.accountIdProvider = null);
    final first = root.forAccount('account-a');
    final second = root.forAccount('account-b');
    await first.openAppDatabase(path: inMemoryDatabasePath);
    await second.openAppDatabase(path: inMemoryDatabasePath);
    final a = await AppDatabase.instance.database;
    await a.insert('local_boards', {'id': 'private-a', 'title': 'Bảng của A'});
    await a.insert('local_pending_mutations', {
      'id': 'pending-a',
      'entity_id': 'private-a',
      'mutation_type': 'updateCard',
      'payload': '{}',
      'status': 'pending',
      'created_at': '2026-01-01T00:00:00Z',
    });
    account = 'account-b';
    final b = await AppDatabase.instance.database;
    expect(await b.query('local_boards'), isEmpty);
    expect(await b.query('local_pending_mutations'), isEmpty);
    account = 'account-a';
    expect(
      (await (await AppDatabase.instance.database).query('local_boards'))
          .single['id'],
      'private-a',
    );
    expect(
      (await (await AppDatabase.instance.database).query(
        'local_pending_mutations',
      )).single['id'],
      'pending-a',
    );
  });

  test(
    'Cách A: Tự phục hồi một lần cho tài khoản đăng nhập đầu tiên',
    () async {
      final root = AppDatabase.instance;
      await db.insert('local_boards', {
        'id': 'legacy-board',
        'title': 'Dữ liệu cũ',
      });
      await db.insert('local_pending_mutations', {
        'id': 'legacy-pending',
        'entity_id': 'legacy-board',
        'mutation_type': 'updateCard',
        'payload': '{}',
        'status': 'pending',
        'created_at': '2026-01-01T00:00:00Z',
      });
      await root
          .forAccount('recovery-account')
          .openAppDatabase(path: inMemoryDatabasePath);
      String? account = 'recovery-account';
      root.accountIdProvider = () => account;
      addTearDown(() => root.accountIdProvider = null);
      final opened = await Future.wait([root.database, root.database]);
      expect(
        (await db.query('local_pending_mutations')).single['id'],
        'legacy-pending',
      );
      final restored = opened.first;
      expect(identical(opened.first, opened.last), isTrue);
      expect(
        (await restored.query('local_boards')).single['id'],
        'legacy-board',
      );
      expect(
        (await restored.query('local_pending_mutations')).single['id'],
        'legacy-pending',
      );
      await root.recoverLegacyData(confirmedAccountId: 'recovery-account');
      expect(await restored.query('local_boards'), hasLength(1));
      expect(await db.query('local_boards'), hasLength(1));
      await expectLater(
        root.recoverLegacyData(confirmedAccountId: 'wrong-account'),
        throwsA(isA<ValidationFailure>()),
      );
      await root
          .forAccount('next-account')
          .openAppDatabase(path: inMemoryDatabasePath);
      account = 'next-account';
      final next = await root.database;
      expect(await next.query('local_boards'), isEmpty);
      expect(await next.query('local_pending_mutations'), isEmpty);
      expect(
        (await db.query(
          'local_sync_metadata',
          where: 'entity_key = ?',
          whereArgs: ['legacy_owner:recovery-account'],
        )),
        hasLength(1),
      );
    },
  );

  test('Cách A: Chưa đăng nhập không nhận hoặc hiển thị dữ liệu cũ', () async {
    final root = AppDatabase.instance;
    await db.insert('local_boards', {'id': 'unclaimed', 'title': 'Dữ liệu cũ'});
    await root
        .forAccount('_signed_out')
        .openAppDatabase(path: inMemoryDatabasePath);
    root.accountIdProvider = () => null;
    addTearDown(() => root.accountIdProvider = null);
    expect(await (await root.database).query('local_boards'), isEmpty);
    expect(await db.query('local_sync_metadata'), isEmpty);
  });

  test(
    'Cách A: Phục hồi lỗi không chuyển dữ liệu sang tài khoản tiếp theo',
    () async {
      final root = AppDatabase.instance;
      await db.insert('local_boards', {
        'id': 'interrupted',
        'title': 'Cần phục hồi lại',
      });
      final target = await root
          .forAccount('migration-a')
          .openAppDatabase(path: inMemoryDatabasePath);
      await root
          .forAccount('migration-b')
          .openAppDatabase(path: inMemoryDatabasePath);
      await target.execute(
        "CREATE TRIGGER reject_import BEFORE INSERT ON local_boards "
        "BEGIN SELECT RAISE(ABORT, 'Không nhập được dữ liệu'); END;",
      );
      String? account = 'migration-a';
      root.accountIdProvider = () => account;
      addTearDown(() => root.accountIdProvider = null);
      await expectLater(root.database, throwsA(isA<DatabaseException>()));
      expect(await target.query('local_boards'), isEmpty);
      account = 'migration-b';
      expect(await (await root.database).query('local_boards'), isEmpty);
      account = 'migration-a';
      await target.execute('DROP TRIGGER reject_import');
      expect(
        (await (await root.database).query('local_boards')).single['id'],
        'interrupted',
      );
      expect((await db.query('local_boards')).single['id'], 'interrupted');
    },
  );

  test('Cách A: Không ghi đè khi vùng dữ liệu đích đã có dữ liệu', () async {
    final root = AppDatabase.instance;
    await db.insert('local_boards', {'id': 'old-board', 'title': 'Bản gốc'});
    final target = await root
        .forAccount('occupied-account')
        .openAppDatabase(path: inMemoryDatabasePath);
    await target.insert('local_boards', {
      'id': 'new-board',
      'title': 'Dữ liệu đang dùng',
    });
    root.accountIdProvider = () => 'occupied-account';
    addTearDown(() => root.accountIdProvider = null);
    await expectLater(root.database, throwsA(isA<ValidationFailure>()));
    expect((await target.query('local_boards')).single['id'], 'new-board');
    expect((await db.query('local_boards')).single['id'], 'old-board');
  });

  test('OFF-03-A: Nâng cấp schema cũ giữ thẻ và hàng đợi chưa gửi', () async {
    final legacy = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    addTearDown(legacy.close);
    await legacy.execute(
      'CREATE TABLE local_boards (id TEXT PRIMARY KEY, title TEXT)',
    );
    await legacy.execute(
      'CREATE TABLE local_columns (id TEXT PRIMARY KEY, board_id TEXT NOT NULL)',
    );
    await legacy.execute(
      'CREATE TABLE local_cards (id TEXT PRIMARY KEY, title TEXT, column_id TEXT, board_id TEXT)',
    );
    await legacy.execute(
      'CREATE TABLE local_subtasks (id TEXT PRIMARY KEY, card_id TEXT NOT NULL)',
    );
    await legacy.insert('local_subtasks', {
      'id': 'old-task',
      'card_id': 'old-card',
    });
    await legacy.execute(
      'CREATE TABLE local_sync_metadata (entity_key TEXT PRIMARY KEY, last_synced_at TEXT NOT NULL)',
    );
    await legacy.execute(
      'CREATE TABLE local_pending_mutations (id TEXT PRIMARY KEY, payload TEXT)',
    );
    await legacy.insert('local_cards', {
      'id': 'old-card',
      'title': 'Dữ liệu cũ',
      'column_id': 'old-column',
      'board_id': 'old-board',
    });
    await legacy.insert('local_columns', {
      'id': 'old-column',
      'board_id': 'old-board',
    });
    await legacy.insert('local_sync_metadata', {
      'entity_key': 'legacy_owner:account-a',
      'last_synced_at': '2026-01-01T00:00:00Z',
    });
    await legacy.insert('local_sync_metadata', {
      'entity_key': 'board_cards_old-board',
      'last_synced_at': '2099-01-01T00:00:00Z',
    });
    await legacy.insert('local_pending_mutations', {
      'id': 'old-mutation',
      'payload': '{}',
    });
    await AppDatabase.onUpgrade(legacy, 1, AppDatabase.databaseVersion);
    expect((await legacy.query('local_subtasks')).single, {
      'id': 'old-task',
      'card_id': 'old-card',
      'checklist_id': null,
    });
    expect((await legacy.query('local_cards')).single, {
      'id': 'old-card',
      'title': 'Dữ liệu cũ',
      'checklists_json': null,
      'priority': 'MEDIUM',
      'column_id': 'old-column',
      'board_id': 'old-board',
      'comments_count': 0,
      'attachments_count': 0,
    });
    expect(
      (await legacy.query('local_pending_mutations')).single['id'],
      'old-mutation',
    );
    expect(
      (await legacy.query('local_sync_metadata')).single['entity_key'],
      'legacy_owner:account-a',
    );
    await expectLater(
      legacy.update('local_cards', {'board_id': 'wrong-board'}),
      throwsA(isA<DatabaseException>()),
    );
  });

  // NHÓM 1: TC_DB_001 - Kích hoạt ràng buộc khóa ngoại
  group('TC_DB_001: Kích hoạt PRAGMA foreign_keys = ON;', () {
    test('Xác nhận cấu hình onConfigure kích hoạt PRAGMA foreign_keys trả về giá trị 1', () async {
      final result = await db.rawQuery('PRAGMA foreign_keys;');
      expect(result.isNotEmpty, isTrue);
      expect(result.first['foreign_keys'], equals(1));
    });
  });

  // NHÓM 2: TC_DB_002 - Kiểm chứng siêu dữ liệu DDL và chỉ mục
  group('TC_DB_002: Kiểm chứng siêu dữ liệu 14 bảng DDL và 7 Indexes', () {
    test(
      'Xác nhận toàn bộ 14 bảng CSDL tồn tại đầy đủ trong sqlite_master',
      () async {
        final tables = await db.rawQuery(
          "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'android_%';",
        );
        final tableNames = tables.map((r) => r['name'] as String).toSet();

        final expectedTables = {
          'local_profiles',
          'local_boards',
          'local_board_members',
          'local_columns',
          'local_cards',
          'local_card_assignees',
          'local_labels',
          'local_card_labels',
          'local_card_dependencies',
          'local_subtasks',
          'local_comments',
          'local_attachments',
          'local_sync_metadata',
          'local_pending_mutations',
        };

        expect(tableNames, containsAll(expectedTables));
        expect(tableNames.length, equals(14));
      },
    );

    test('Xác nhận toàn bộ 7 Indexes tối ưu hóa được tạo thành công', () async {
      final indexes = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'index' AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'sqlite_autoindex_%';",
      );
      final indexNames = indexes.map((r) => r['name'] as String).toSet();

      final expectedIndexes = {
        'idx_local_columns_board_pos',
        'idx_local_cards_column_pos',
        'idx_local_subtasks_card_pos',
        'idx_local_comments_card',
        'idx_local_pending_mutations_entity',
        'idx_local_pending_mutations_status',
        'idx_local_card_dependencies_board',
      };

      expect(indexNames, containsAll(expectedIndexes));
      expect(indexNames.length, equals(7));
    });
  });

  // NHÓM 3: TC_DB_003 - Kiểm thử toàn vẹn quan hệ và xóa tầng
  group(
    'TC_DB_003: Kiểm thử toàn vẹn quan hệ và xóa tầng ON DELETE CASCADE',
    () {
      test('Xóa thẻ Card tự động xóa tầng các nhiệm vụ con, bình luận và tệp đính kèm; giữ nguyên cột cha', () async {
        // 1. Chuẩn bị dữ liệu phân cấp từ người dùng, bảng, cột, thẻ đến các thực thể con
        await db.insert('local_profiles', {
          'id': 'u1',
          'email': 'user1@example.com',
          'full_name': 'Nguyen Van A',
        });
        await db.insert('local_boards', {
          'id': 'b1',
          'title': 'Bang 1',
          'owner_id': 'u1',
        });
        await db.insert('local_columns', {
          'id': 'col1',
          'board_id': 'b1',
          'title': 'Can lam',
          'position': 1000.0,
        });
        await db.insert('local_cards', {
          'id': 'c1',
          'column_id': 'col1',
          'board_id': 'b1',
          'title': 'The 1',
          'position': 1000.0,
        });
        await db.insert('local_subtasks', {
          'id': 's1',
          'card_id': 'c1',
          'title': 'Nhiem vu con 1',
          'position': 1000.0,
        });
        await db.insert('local_comments', {
          'id': 'cm1',
          'card_id': 'c1',
          'user_id': 'u1',
          'content': 'Binh luan thao luan',
          'created_at': DateTime.utc(2026, 10, 24, 8, 0, 0).toIso8601String(),
        });
        await db.insert('local_attachments', {
          'id': 'att1',
          'card_id': 'c1',
          'file_name': 'tai_lieu.pdf',
          'file_size': 2048,
          'file_type': 'application/pdf',
          'file_url': 'path/to/tai_lieu.pdf',
          'created_at': DateTime.utc(2026, 10, 24, 8, 10, 0).toIso8601String(),
        });

        // 2. Thực thi: Xóa thẻ card c1
        final rowsDeleted = await db.delete(
          'local_cards',
          where: 'id = ?',
          whereArgs: ['c1'],
        );
        expect(rowsDeleted, equals(1));

        // 3. Xác nhận: Toàn bộ bản ghi con của thẻ c1 bị xóa sạch sẽ
        final subtasks = await db.query(
          'local_subtasks',
          where: 'card_id = ?',
          whereArgs: ['c1'],
        );
        expect(subtasks, isEmpty);

        final comments = await db.query(
          'local_comments',
          where: 'card_id = ?',
          whereArgs: ['c1'],
        );
        expect(comments, isEmpty);

        final attachments = await db.query(
          'local_attachments',
          where: 'card_id = ?',
          whereArgs: ['c1'],
        );
        expect(attachments, isEmpty);

        // Cột cha vẫn được bảo toàn nguyên vẹn
        final columns = await db.query(
          'local_columns',
          where: 'id = ?',
          whereArgs: ['col1'],
        );
        expect(columns.length, equals(1));
      });

      test('Xóa Bảng Board tự động xóa toàn bộ columns, cards, subtasks; giữ nguyên hồ sơ độc lập', () async {
        await db.insert('local_profiles', {
          'id': 'u2',
          'email': 'user2@example.com',
          'full_name': 'Tran Thi B',
        });
        await db.insert('local_boards', {
          'id': 'b2',
          'title': 'Bang 2',
          'owner_id': 'u2',
        });
        await db.insert('local_columns', {
          'id': 'col2',
          'board_id': 'b2',
          'title': 'Dang lam',
          'position': 1000.0,
        });
        await db.insert('local_cards', {
          'id': 'c2',
          'column_id': 'col2',
          'board_id': 'b2',
          'title': 'The 2',
          'position': 1000.0,
        });
        await db.insert('local_subtasks', {
          'id': 's2',
          'card_id': 'c2',
          'title': 'Nhiem vu con 2',
          'position': 1000.0,
        });

        // Xóa bản ghi Board b2
        await db.delete('local_boards', where: 'id = ?', whereArgs: ['b2']);

        expect(
          await db.query(
            'local_columns',
            where: 'board_id = ?',
            whereArgs: ['b2'],
          ),
          isEmpty,
        );
        expect(
          await db.query(
            'local_cards',
            where: 'board_id = ?',
            whereArgs: ['b2'],
          ),
          isEmpty,
        );
        expect(
          await db.query('local_subtasks', where: 'id = ?', whereArgs: ['s2']),
          isEmpty,
        );

        // Hồ sơ u2 không bị xóa vì là thực thể độc lập
        final profiles = await db.query(
          'local_profiles',
          where: 'id = ?',
          whereArgs: ['u2'],
        );
        expect(profiles.length, equals(1));
      });

      test('Chặn hành vi chèn bản ghi vi phạm ràng buộc khóa ngoại (Foreign Key Violation)', () async {
        // Chèn cột với board_id không tồn tại trong hệ thống
        expect(
          () async => await db.insert('local_columns', {
            'id': 'col_invalid',
            'board_id': 'non_existent_board',
            'title': 'Cot loi',
            'position': 1000.0,
          }),
          throwsA(isA<DatabaseException>()),
        );
      });
    },
  );

  // NHÓM 4: TC_DB_004 - Kiểm thử Serialization toLocalMap / fromLocalMap
  group('TC_DB_004: Kiểm thử Serialization toLocalMap / fromLocalMap', () {
    test('BoardModel: Chuyển đổi chính xác bool sang INTEGER (1/0) và DateTime sang chuỗi ISO', () async {
      final testTime = DateTime.utc(2026, 10, 24, 8, 30, 0);
      final board = BoardModel(
        id: 'bm-1',
        title: 'Bảng Thử Nghiệm',
        description: 'Mô tả bảng',
        backgroundColor: '#6366F1',
        isPrivate: true,
        isArchived: false,
        ownerId: 'u1',
        createdAt: testTime,
        updatedAt: testTime,
      );

      final localMap = board.toLocalMap();
      expect(localMap['is_private'], equals(1));
      expect(localMap['is_archived'], equals(0));
      expect(localMap['created_at'], equals('2026-10-24T08:30:00.000Z'));

      await db.insert('local_profiles', {'id': 'u1', 'email': 'u1@test.com'});
      await db.insert('local_boards', localMap);

      final queryResult = await db.query(
        'local_boards',
        where: 'id = ?',
        whereArgs: ['bm-1'],
      );
      expect(queryResult.isNotEmpty, isTrue);

      final restored = BoardModel.fromLocalMap(queryResult.first);
      expect(restored.id, equals(board.id));
      expect(restored.title, equals(board.title));
      expect(restored.isPrivate, isTrue);
      expect(restored.isArchived, isFalse);
      expect(restored.createdAt, equals(testTime));
    });

    test('CardModel và SubtaskModel: Lưu trữ và phục hồi trạng thái isCompleted bool <-> 1/0', () async {
      await db.insert('local_profiles', {'id': 'u1', 'email': 'u1@test.com'});
      await db.insert('local_boards', {
        'id': 'b1',
        'title': 'B1',
        'owner_id': 'u1',
      });
      await db.insert('local_columns', {
        'id': 'col1',
        'board_id': 'b1',
        'title': 'Col',
        'position': 1000.0,
      });

      final card = CardModel(
        id: 'c-test',
        columnId: 'col1',
        boardId: 'b1',
        title: 'Thẻ kiểm thử serialization',
        position: 1500.0,
        isCompleted: true,
        startDate: DateTime.utc(2026, 10, 24),
        dueDate: DateTime.utc(2026, 10, 30),
      );

      final cardMap = card.toLocalMap();
      expect(cardMap['is_completed'], equals(1));
      await db.insert('local_cards', cardMap);

      final cardRows = await db.query(
        'local_cards',
        where: 'id = ?',
        whereArgs: ['c-test'],
      );
      final restoredCard = CardModel.fromLocalMap(cardRows.first);
      expect(restoredCard.isCompleted, isTrue);
      expect(restoredCard.position, equals(1500.0));

      final subtask = SubtaskModel(
        id: 'sub-test',
        cardId: 'c-test',
        title: 'Mục công việc con',
        position: 1000.0,
        isCompleted: false,
      );

      final subtaskMap = subtask.toLocalMap();
      expect(subtaskMap['is_completed'], equals(0));
      await db.insert('local_subtasks', subtaskMap);

      final subtaskRows = await db.query(
        'local_subtasks',
        where: 'id = ?',
        whereArgs: ['sub-test'],
      );
      final restoredSubtask = SubtaskModel.fromLocalMap(subtaskRows.first);
      expect(restoredSubtask.isCompleted, isFalse);
    });

    test('SyncMetadataModel và PendingMutationModel: Ghi nhận và truy vấn theo Index trạng thái đồng bộ', () async {
      final syncTime = DateTime.utc(2026, 10, 24, 9, 0, 0);

      // Kiểm thử SyncMetadataModel
      final metadata = SyncMetadataModel(
        entityKey: 'boards',
        lastSyncedAt: syncTime,
      );
      await db.insert('local_sync_metadata', metadata.toLocalMap());

      final syncRows = await db.query(
        'local_sync_metadata',
        where: 'entity_key = ?',
        whereArgs: ['boards'],
      );
      expect(syncRows.isNotEmpty, isTrue);
      final restoredMetadata = SyncMetadataModel.fromLocalMap(syncRows.first);
      expect(restoredMetadata.entityKey, equals('boards'));
      expect(restoredMetadata.lastSyncedAt, equals(syncTime));

      // Kiểm thử PendingMutationModel
      final mutation = PendingMutationModel(
        id: 'mut-1',
        entityId: 'c-test',
        mutationType: 'UPDATE',
        payload: '{"title": "Tieu de moi"}',
        status: 'pending',
        createdAt: syncTime,
        retryCount: 0,
      );
      await db.insert('local_pending_mutations', mutation.toLocalMap());

      // Truy vấn tối ưu với index trên (status, created_at)
      final pendingMutations = await db.query(
        'local_pending_mutations',
        where: 'status = ?',
        whereArgs: ['pending'],
        orderBy: 'created_at ASC',
      );
      expect(pendingMutations.length, equals(1));

      final restoredMutation = PendingMutationModel.fromLocalMap(
        pendingMutations.first,
      );
      expect(restoredMutation.id, equals('mut-1'));
      expect(restoredMutation.entityId, equals('c-test'));
      expect(restoredMutation.mutationType, equals('UPDATE'));
      expect(restoredMutation.status, equals('pending'));
      expect(restoredMutation.createdAt, equals(syncTime));
      expect(restoredMutation.retryCount, equals(0));
    });
  });
}

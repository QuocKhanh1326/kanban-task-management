import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../errors/failures.dart';

class AppDatabase {
  static const String databaseName = 'kanban_offline.db';
  static const int databaseVersion = 9;

  static final Object _transactionKey = Object();
  static final Object _accountKey = Object();

  static Future<T> inAccount<T>(Future<T> Function() action) async {
    checkSession();
    final account = instance.accountId;
    try {
      return await runZoned(action, zoneValues: {_accountKey: (id: account)});
    } finally {
      ensureAccount(account);
    }
  }

  static void checkSession() {
    final context = Zone.current[_accountKey] as ({String? id})?;
    if (context != null) ensureAccount(context.id);
  }

  static Future<DatabaseExecutor> executor(
    Database? database,
    AppDatabase appDatabase,
  ) async {
    checkSession();
    final context =
        Zone.current[_transactionKey]
            as ({Database database, Transaction transaction})?;
    if (context != null) {
      final store =
          appDatabase._account == null && appDatabase.accountIdProvider != null
          ? appDatabase.forAccount(appDatabase.accountId ?? '_signed_out')
          : appDatabase;
      final connection = database ?? store._database;
      if (!identical(connection, context.database)) {
        throw StateError('Các thao tác phải dùng cùng cơ sở dữ liệu.');
      }
      return context.transaction;
    }
    final db = database ?? await appDatabase.database;
    checkSession();
    return db;
  }

  static Future<T> transaction<T>(
    DatabaseExecutor executor,
    Future<T> Function(DatabaseExecutor) action,
  ) async {
    if (executor is Transaction) return action(executor);
    final database = executor as Database;
    return database.transaction(
      (txn) => runZoned(() async {
        Timer? diagnostic;
        assert(() {
          final origin = StackTrace.current;
          diagnostic = Timer(const Duration(seconds: 5), () {
            debugPrint(
              '[SQLite] Giao dịch chưa kết thúc sau 5 giây. Nguồn mở giao dịch:\n$origin',
            );
          });
          return true;
        }());
        try {
          final result = await action(txn);
          checkSession();
          return result;
        } finally {
          diagnostic?.cancel();
        }
      }, zoneValues: {_transactionKey: (database: database, transaction: txn)}),
    );
  }

  static const String tableProfiles = 'local_profiles';
  static const String tableBoards = 'local_boards';
  static const String tableBoardMembers = 'local_board_members';
  static const String tableColumns = 'local_columns';
  static const String tableCards = 'local_cards';
  static const String tableCardAssignees = 'local_card_assignees';
  static const String tableLabels = 'local_labels';
  static const String tableCardLabels = 'local_card_labels';
  static const String tableCardDependencies = 'local_card_dependencies';
  static const String tableSubtasks = 'local_subtasks';
  static const String tableComments = 'local_comments';
  static const String tableAttachments = 'local_attachments';
  static const String tableSyncMetadata = 'local_sync_metadata';
  static const String tablePendingMutations = 'local_pending_mutations';

  AppDatabase._internal([this._account]);
  static final AppDatabase instance = AppDatabase._internal();

  final String? _account;
  final Map<String, AppDatabase> _accounts = {};

  String? Function()? accountIdProvider;
  String? get accountId => accountIdProvider?.call();

  AppDatabase forAccount(String id) =>
      _accounts.putIfAbsent(id, () => AppDatabase._internal(id));

  static void ensureAccount(String? expected) {
    if (expected != instance.accountId) {
      throw StateError(
        'Phiên đăng nhập đã thay đổi. Vui lòng tải lại dữ liệu.',
      );
    }
  }

  static Future<T> guardAccount<T>(
    String? expected,
    Future<T> operation,
  ) async {
    final result = await operation;
    ensureAccount(expected);
    return result;
  }

  Database? _database;
  Future<Database>? _openingFuture;

  Future<Database> get database async {
    if (_account == null && accountIdProvider != null) {
      final account = accountId;
      if (account != null) {
        final legacy = await _legacyDatabase();
        ensureAccount(account);
        if (legacy != null && await _needsLegacyRecovery(legacy, account)) {
          await recoverLegacyData(confirmedAccountId: account);
        }
        ensureAccount(account);
      }
      return forAccount(account ?? '_signed_out').database;
    }
    return openAppDatabase();
  }

  Future<Database?> _legacyDatabase() async {
    if (_database?.isOpen == true) return _database;
    final path = p.join(await databaseFactory.getDatabasesPath(), databaseName);
    if (!await databaseFactory.databaseExists(path)) return null;
    return openAppDatabase(path: path);
  }

  Future<bool> _needsLegacyRecovery(Database legacy, String account) async {
    final owner = await legacy.query(
      tableSyncMetadata,
      where: 'entity_key LIKE ?',
      whereArgs: ['legacy_owner:%'],
      limit: 1,
    );
    final marker = 'legacy_owner:$account';
    if (owner.isNotEmpty && owner.single['entity_key'] != marker) return false;
    final target = await forAccount(account).database;
    final imported = await target.query(
      tableSyncMetadata,
      where: 'entity_key = ?',
      whereArgs: [marker],
      limit: 1,
    );
    if (imported.isNotEmpty) return false;
    for (final table in [tableBoards, tablePendingMutations]) {
      if ((await legacy.query(table, limit: 1)).isNotEmpty) return true;
    }
    return false;
  }

  Future<void> recoverLegacyData({required String confirmedAccountId}) async {
    if (confirmedAccountId.isEmpty || confirmedAccountId != accountId) {
      throw const ValidationFailure(
        'Tài khoản phục hồi không khớp phiên đăng nhập.',
      );
    }
    final legacy = await _legacyDatabase();
    if (legacy == null) return;
    final target = await forAccount(confirmedAccountId).database;
    final marker = 'legacy_owner:$confirmedAccountId';
    const tables = [
      tableProfiles,
      tableBoards,
      tableBoardMembers,
      tableColumns,
      tableCards,
      tableCardAssignees,
      tableLabels,
      tableCardLabels,
      tableSubtasks,
      tableComments,
      tableAttachments,
      tableSyncMetadata,
      tablePendingMutations,
    ];
    await legacy.transaction((source) async {
      final owners = await source.query(
        tableSyncMetadata,
        where: 'entity_key LIKE ?',
        whereArgs: ['legacy_owner:%'],
      );
      if (owners.any((row) => row['entity_key'] != marker)) {
        throw const ValidationFailure(
          'Tệp cũ đã được xác nhận thuộc tài khoản khác.',
        );
      }
      ensureAccount(confirmedAccountId);
      await source.insert(tableSyncMetadata, {
        'entity_key': marker,
        'last_synced_at': DateTime.now().toUtc().toIso8601String(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
    await legacy.transaction((source) async {
      final imported = await target.query(
        tableSyncMetadata,
        where: 'entity_key = ?',
        whereArgs: [marker],
      );
      if (imported.isEmpty) {
        await target.transaction((destination) async {
          for (final table in tables) {
            if ((await destination.query(table, limit: 1)).isNotEmpty) {
              throw const ValidationFailure(
                'Vùng dữ liệu đích đã có dữ liệu. Chưa thể tự động hợp nhất tệp cũ.',
              );
            }
          }
          for (final table in tables) {
            for (final row in await source.query(table)) {
              await destination.insert(table, row);
            }
          }
          ensureAccount(confirmedAccountId);
          await destination.insert(tableSyncMetadata, {
            'entity_key': marker,
            'last_synced_at': DateTime.now().toUtc().toIso8601String(),
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        });
      }
      ensureAccount(confirmedAccountId);
    });
  }

  Future<Database> openAppDatabase({
    String? path,
    DatabaseFactory? factory,
  }) async {
    final pending = _openingFuture;
    if (pending != null) {
      final opened = await pending;
      if (factory == null && (path == null || path == opened.path)) {
        return opened;
      }
      return openAppDatabase(path: path, factory: factory);
    }
    if (_database != null && _database!.isOpen) {
      if (path == null && factory == null) {
        return _database!;
      }
      await close();
      return openAppDatabase(path: path, factory: factory);
    }

    final opening = _openConnection(path: path, factory: factory);
    _openingFuture = opening;
    try {
      return await opening;
    } finally {
      _openingFuture = null;
    }
  }

  Future<Database> _openConnection({
    String? path,
    DatabaseFactory? factory,
  }) async {
    final effectiveFactory = factory ?? databaseFactory;
    final name = _account == null
        ? databaseName
        : 'kanban_${base64Url.encode(utf8.encode(_account)).replaceAll('=', '')}.db';
    final effectivePath =
        path ?? p.join(await effectiveFactory.getDatabasesPath(), name);

    final db = await effectiveFactory.openDatabase(
      effectivePath,
      options: OpenDatabaseOptions(
        singleInstance: effectivePath != inMemoryDatabasePath,
        version: databaseVersion,
        onConfigure: onConfigure,
        onCreate: onCreate,
        onUpgrade: onUpgrade,
      ),
    );

    _database = db;
    return db;
  }

  Future<void> close() async {
    try {
      if (_openingFuture != null) await _openingFuture;
    } finally {
      for (final account in _accounts.values) {
        await account.close();
      }
      if (_database != null) {
        if (_database!.isOpen) {
          await _database!.close();
        }
        _database = null;
      }
    }
  }

  static Future<void> onConfigure(Database db) async {
    await db.execute('PRAGMA foreign_keys = ON;');
  }

  static Future<void> onUpgrade(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 9) {
      await _createCardDependenciesTable(db);
    }
    if (oldVersion < 8) {
      await db.execute('ALTER TABLE $tableBoards ADD COLUMN server_member_previews TEXT');
    }
    if (oldVersion < 7) {
      for (final c in ['server_total_tasks', 'server_done_tasks', 'server_members_count']) {
        await db.execute('ALTER TABLE $tableBoards ADD COLUMN $c INTEGER');
      }
    }
    if (oldVersion < 6 && newVersion >= 6) {
      await db.execute('ALTER TABLE $tableCards ADD checklists_json TEXT');
      await db.execute('ALTER TABLE $tableSubtasks ADD checklist_id TEXT');
    }
    if (oldVersion < 5 && newVersion >= 5) {
      await db.execute(
        'ALTER TABLE $tableBoards ADD COLUMN is_starred INTEGER NOT NULL DEFAULT 0',
      );
    }
    if (oldVersion < 4) {
      await db.execute(
        'ALTER TABLE $tablePendingMutations ADD COLUMN last_error TEXT',
      );
    }
    if (oldVersion < 2) {
      await db.execute(
        "ALTER TABLE $tableCards ADD COLUMN priority TEXT NOT NULL DEFAULT 'MEDIUM';",
      );
    }
    if (oldVersion < 3) {
      await db.execute(
        'ALTER TABLE $tableCards ADD COLUMN comments_count INTEGER NOT NULL DEFAULT 0',
      );
      await db.execute(
        'ALTER TABLE $tableCards ADD COLUMN attachments_count INTEGER NOT NULL DEFAULT 0',
      );
      final invalid = await db.rawQuery(
        'SELECT c.id FROM $tableCards c '
        'JOIN $tableColumns col ON col.id = c.column_id '
        'WHERE c.board_id != col.board_id LIMIT 1',
      );
      if (invalid.isNotEmpty) {
        throw StateError(
          'Có thẻ liên kết sai bảng. Dữ liệu gốc được giữ để đối soát.',
        );
      }
      await _createCardBoardGuards(db);
      await db.delete(
        tableSyncMetadata,
        where:
            "entity_key = 'boards' OR entity_key LIKE 'board_cards_%' "
            "OR entity_key LIKE 'board_columns_%' OR entity_key LIKE 'card_comments_%'",
      );
    }
  }

  static Future<void> _createCardBoardGuards(Database db) async {
    for (final event in ['INSERT', 'UPDATE OF column_id, board_id']) {
      final name = event == 'INSERT' ? 'insert' : 'update';
      await db.execute('''CREATE TRIGGER IF NOT EXISTS local_cards_board_$name
        BEFORE $event ON $tableCards
        WHEN EXISTS (SELECT 1 FROM $tableColumns
          WHERE id = NEW.column_id AND board_id != NEW.board_id)
        BEGIN SELECT RAISE(ABORT, 'Cột không thuộc bảng của thẻ.'); END;''');
    }
    await db.execute('''CREATE TRIGGER IF NOT EXISTS local_columns_board_update
      BEFORE UPDATE OF board_id ON $tableColumns
      WHEN EXISTS (SELECT 1 FROM $tableCards
        WHERE column_id = OLD.id AND board_id != NEW.board_id)
      BEGIN SELECT RAISE(ABORT, 'Cột còn thẻ thuộc bảng hiện tại.'); END;''');
  }

  static Future<void> onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $tableProfiles (
        id TEXT PRIMARY KEY,
        email TEXT,
        full_name TEXT,
        avatar_url TEXT,
        bio TEXT,
        created_at TEXT,
        updated_at TEXT
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $tableBoards (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        description TEXT,
        background_color TEXT,
        background_image TEXT,
        is_private INTEGER NOT NULL DEFAULT 0,
        is_archived INTEGER NOT NULL DEFAULT 0,
        is_starred INTEGER NOT NULL DEFAULT 0,
        server_total_tasks INTEGER, server_done_tasks INTEGER, server_members_count INTEGER, server_member_previews TEXT,
        owner_id TEXT,
        created_at TEXT,
        updated_at TEXT
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $tableBoardMembers (
        id TEXT PRIMARY KEY,
        board_id TEXT NOT NULL REFERENCES $tableBoards(id) ON DELETE CASCADE,
        user_id TEXT NOT NULL REFERENCES $tableProfiles(id) ON DELETE CASCADE,
        role TEXT NOT NULL,
        joined_at TEXT
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $tableColumns (
        id TEXT PRIMARY KEY,
        board_id TEXT NOT NULL REFERENCES $tableBoards(id) ON DELETE CASCADE,
        title TEXT NOT NULL,
        position REAL NOT NULL,
        is_archived INTEGER NOT NULL DEFAULT 0,
        created_at TEXT,
        updated_at TEXT
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $tableCards (
        id TEXT PRIMARY KEY,
        column_id TEXT NOT NULL REFERENCES $tableColumns(id) ON DELETE CASCADE,
        board_id TEXT NOT NULL REFERENCES $tableBoards(id) ON DELETE CASCADE,
        title TEXT NOT NULL,
        description TEXT,
        position REAL NOT NULL,
        start_date TEXT,
        priority TEXT NOT NULL DEFAULT 'MEDIUM',
        comments_count INTEGER NOT NULL DEFAULT 0,
        attachments_count INTEGER NOT NULL DEFAULT 0,
        checklists_json TEXT,
        due_date TEXT,
        is_completed INTEGER NOT NULL DEFAULT 0,
        cover_url TEXT,
        created_by TEXT,
        created_at TEXT,
        updated_at TEXT
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $tableCardAssignees (
        id TEXT PRIMARY KEY,
        card_id TEXT NOT NULL REFERENCES $tableCards(id) ON DELETE CASCADE,
        user_id TEXT NOT NULL REFERENCES $tableProfiles(id) ON DELETE CASCADE,
        assigned_at TEXT
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $tableLabels (
        id TEXT PRIMARY KEY,
        board_id TEXT NOT NULL REFERENCES $tableBoards(id) ON DELETE CASCADE,
        name TEXT NOT NULL,
        color_hex TEXT NOT NULL,
        created_at TEXT
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $tableCardLabels (
        id TEXT PRIMARY KEY,
        card_id TEXT NOT NULL REFERENCES $tableCards(id) ON DELETE CASCADE,
        label_id TEXT NOT NULL REFERENCES $tableLabels(id) ON DELETE CASCADE
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $tableSubtasks (
        id TEXT PRIMARY KEY,
        card_id TEXT NOT NULL REFERENCES $tableCards(id) ON DELETE CASCADE,
        checklist_id TEXT,
        title TEXT NOT NULL,
        is_completed INTEGER NOT NULL DEFAULT 0,
        position REAL NOT NULL,
        created_at TEXT,
        updated_at TEXT
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $tableComments (
        id TEXT PRIMARY KEY,
        card_id TEXT NOT NULL REFERENCES $tableCards(id) ON DELETE CASCADE,
        user_id TEXT NOT NULL,
        content TEXT NOT NULL,
        created_at TEXT,
        updated_at TEXT
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $tableAttachments (
        id TEXT PRIMARY KEY,
        card_id TEXT NOT NULL REFERENCES $tableCards(id) ON DELETE CASCADE,
        uploaded_by TEXT,
        file_name TEXT NOT NULL,
        file_size INTEGER NOT NULL,
        file_type TEXT NOT NULL,
        file_url TEXT NOT NULL,
        created_at TEXT
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $tableSyncMetadata (
        entity_key TEXT PRIMARY KEY,
        last_synced_at TEXT NOT NULL
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $tablePendingMutations (
        id TEXT PRIMARY KEY,
        entity_id TEXT NOT NULL,
        mutation_type TEXT NOT NULL,
        payload TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'pending',
        created_at TEXT NOT NULL,
        retry_count INTEGER NOT NULL DEFAULT 0,
        last_error TEXT
      );
    ''');

    for (final ddl in [
      'CREATE INDEX IF NOT EXISTS idx_local_columns_board_pos ON $tableColumns(board_id, position);',
      'CREATE INDEX IF NOT EXISTS idx_local_cards_column_pos ON $tableCards(column_id, position);',
      'CREATE INDEX IF NOT EXISTS idx_local_subtasks_card_pos ON $tableSubtasks(card_id, position);',
      'CREATE INDEX IF NOT EXISTS idx_local_comments_card ON $tableComments(card_id);',
      'CREATE INDEX IF NOT EXISTS idx_local_pending_mutations_entity ON $tablePendingMutations(entity_id);',
      'CREATE INDEX IF NOT EXISTS idx_local_pending_mutations_status ON $tablePendingMutations(status, created_at);',
    ]) {
      await db.execute(ddl);
    }
    await _createCardDependenciesTable(db);
    await _createCardBoardGuards(db);
  }

  static Future<void> _createCardDependenciesTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $tableCardDependencies (
        id TEXT PRIMARY KEY,
        board_id TEXT NOT NULL REFERENCES $tableBoards(id) ON DELETE CASCADE,
        predecessor_card_id TEXT NOT NULL REFERENCES $tableCards(id) ON DELETE CASCADE,
        successor_card_id TEXT NOT NULL REFERENCES $tableCards(id) ON DELETE CASCADE,
        created_by TEXT,
        created_at TEXT,
        UNIQUE (predecessor_card_id, successor_card_id)
      );
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_local_card_dependencies_board ON $tableCardDependencies(board_id);',
    );
  }
}

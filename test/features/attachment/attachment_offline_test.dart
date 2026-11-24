import 'package:taks_management_kanban/features/attachment/domain/entities/attachment.dart';

import 'dart:io';
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:taks_management_kanban/core/database/app_database.dart';
import 'package:taks_management_kanban/features/attachment/data/datasources/attachment_remote_data_source.dart';
import 'package:taks_management_kanban/features/attachment/data/datasources/attachment_local_data_source.dart';
import 'package:taks_management_kanban/features/attachment/data/models/attachment_model.dart';
import 'package:taks_management_kanban/features/attachment/data/repositories/attachment_repository_impl.dart';

class _Remote extends Mock implements AttachmentRemoteDataSource {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Database db;
  late _Remote remote;
  late Directory directory;
  const channel = MethodChannel('dev.fluttercommunity.plus/connectivity');
  var online = true;
  final item = AttachmentModel(
    id: 'file-1',
    cardId: 'card-1',
    uploadedBy: 'owner',
    fileName: 'anh.png',
    fileUrl: 'board-1/card-1/anh.png',
    fileType: 'image/png',
    fileSize: 3,
    createdAt: DateTime.utc(2026),
  );
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });
  setUp(() async {
    directory = await Directory.systemTemp.createTemp(
      'kanban_attachment_cache_',
    );
    online = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          channel,
          (_) async => [online ? 'wifi' : 'none'],
        );
    db = await AppDatabase.instance.openAppDatabase(
      path: '${directory.path}/offline.db',
      factory: databaseFactoryFfi,
    );
    await db.insert('local_boards', {
      'id': 'board-1',
      'title': 'Bảng',
      'owner_id': 'owner',
    });
    await db.insert('local_columns', {
      'id': 'column-1',
      'board_id': 'board-1',
      'title': 'Cột',
      'position': 1,
    });
    await db.insert('local_cards', {
      'id': 'card-1',
      'board_id': 'board-1',
      'column_id': 'column-1',
      'title': 'Thẻ',
      'position': 1,
    });
    remote = _Remote();
    when(() => remote.getAttachments('card-1')).thenAnswer((_) async => [item]);
  });
  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    await AppDatabase.instance.close();
    await directory.delete(recursive: true);
  });

  test('OFF-FILE: Danh mục online lưu SQLite và đọc lại khi offline bằng Repository mới', () async {
    final first = AttachmentRepositoryImpl(remoteDataSource: remote);
    expect(
      (await first.getAttachments('card-1')).rightOrNull?.single.id,
      item.id,
    );
    expect((await db.query('local_attachments')).single['id'], item.id);
    online = false;
    when(() => remote.getAttachments('card-1'))
        .thenThrow(const SocketException('Mất mạng'));
    clearInteractions(remote);
    final reopened = AttachmentRepositoryImpl(remoteDataSource: remote);
    expect(
      (await reopened.getAttachments('card-1')).rightOrNull?.single.id,
      item.id,
    );
    verifyNever(() => remote.getAttachments(any()));
  });

  test('OFF-FILE: Nội dung đã tải được đọc lại trên đĩa khi offline, không gọi Storage', () async {
    final local = AttachmentLocalDataSource(
      database: db,
      cacheDirectory: directory,
    );
    final repository = AttachmentRepositoryImpl(
      remoteDataSource: remote,
      localDataSource: local,
    );
    await repository.getAttachments('card-1');
    when(() => remote.downloadAttachment(item.fileUrl))
        .thenAnswer((_) async => Uint8List.fromList([1, 2, 3]));
    final result = await repository.getAttachmentFile(item.toEntity());
    expect(result.isRight, isTrue);
    final downloaded = result.rightOrNull!;
    expect(await downloaded.readAsBytes(), [1, 2, 3]);
    online = false;
    clearInteractions(remote);
    await AppDatabase.instance.close();
    db = await AppDatabase.instance.openAppDatabase(
      path: '${directory.path}/offline.db',
      factory: databaseFactoryFfi,
    );
    final reopened = AttachmentRepositoryImpl(
      remoteDataSource: remote,
      localDataSource: AttachmentLocalDataSource(
        database: db,
        cacheDirectory: directory,
      ),
    );
    final cached = (await reopened.getAttachmentFile(item.toEntity()))
        .rightOrNull!;
    expect(await cached.readAsBytes(), [1, 2, 3]);
    verifyNever(() => remote.downloadAttachment(any()));
  });

  test('OFF-FILE: Cache được phát trước khi phản hồi mạng hoàn tất', () async {
    final repository = AttachmentRepositoryImpl(remoteDataSource: remote);
    await repository.getAttachments('card-1');
    final response = Completer<List<AttachmentModel>>();
    final started = Completer<void>();
    when(() => remote.getAttachments('card-1')).thenAnswer((_) {
      started.complete();
      return response.future;
    });
    final values = <List<Attachment>>[];
    final done = Completer<void>();
    final subscription = repository
        .watchAttachments('card-1')
        .listen(values.add, onDone: done.complete, onError: done.completeError);
    await started.future;
    expect(values.single.single.id, item.id);
    response.complete([]);
    await done.future;
    expect(values.last, isEmpty);
    expect(await db.query('local_attachments'), isEmpty);
    await subscription.cancel();
  });

  test(
    'OFF-FILE: Không đọc bản đĩa của tài khoản khác hoặc bảng đã bị thu hồi',
    () async {
      var account = 'file-owner-a';
      AppDatabase.instance.accountIdProvider = () => account;
      addTearDown(() => AppDatabase.instance.accountIdProvider = null);
      final repository = AttachmentRepositoryImpl(
        remoteDataSource: remote,
        localDataSource: AttachmentLocalDataSource(
          database: db,
          cacheDirectory: directory,
        ),
      );
      await repository.getAttachments('card-1');
      when(() => remote.downloadAttachment(item.fileUrl))
          .thenAnswer((_) async => Uint8List.fromList([1, 2, 3]));
      expect(
        (await repository.getAttachmentFile(item.toEntity())).isRight,
        isTrue,
      );
      online = false;
      account = 'file-owner-b';
      expect(
        (await repository.getAttachmentFile(item.toEntity())).isLeft,
        isTrue,
      );
      account = 'file-owner-a';
      await db.insert('local_sync_metadata', {
        'entity_key': 'revoked_board:board-1',
        'last_synced_at': DateTime.now().toUtc().toIso8601String(),
      });
      expect(
        (await repository.getAttachmentFile(item.toEntity())).isLeft,
        isTrue,
      );
      expect((await repository.getAttachments('card-1')).rightOrNull, isEmpty);
    },
  );

  test('OFF-FILE: Nội dung thiếu byte không được đánh dấu đã lưu', () async {
    final local = AttachmentLocalDataSource(
      database: db,
      cacheDirectory: directory,
    );
    final repository = AttachmentRepositoryImpl(
      remoteDataSource: remote,
      localDataSource: local,
    );
    await repository.getAttachments('card-1');
    when(() => remote.downloadAttachment(item.fileUrl))
        .thenAnswer((_) async => Uint8List.fromList([1, 2]));
    expect(
      (await repository.getAttachmentFile(item.toEntity())).isLeft,
      isTrue,
    );
    expect((await local.fileFor(item)).existsSync(), isFalse);
  });

  test('OFF-FILE: Nội dung đổi đường dẫn không dùng lại bản cũ cùng mã và kích thước', () async {
    final repository = AttachmentRepositoryImpl(
      remoteDataSource: remote,
      localDataSource: AttachmentLocalDataSource(
        database: db,
        cacheDirectory: directory,
      ),
    );
    await repository.getAttachments('card-1');
    when(() => remote.downloadAttachment(item.fileUrl))
        .thenAnswer((_) async => Uint8List.fromList([1, 2, 3]));
    await repository.getAttachmentFile(item.toEntity());
    final changed = AttachmentModel(
      id: item.id,
      cardId: item.cardId,
      uploadedBy: item.uploadedBy,
      fileName: item.fileName,
      fileUrl: 'board-1/card-1/new.png',
      fileType: item.fileType,
      fileSize: 3,
      createdAt: item.createdAt,
    );
    when(() => remote.getAttachments('card-1'))
        .thenAnswer((_) async => [changed]);
    when(() => remote.downloadAttachment(changed.fileUrl))
        .thenAnswer((_) async => Uint8List.fromList([3, 2, 1]));
    await repository.getAttachments('card-1');
    final cached = (await repository.getAttachmentFile(changed.toEntity()))
        .rightOrNull!;
    expect(await cached.readAsBytes(), [3, 2, 1]);
  });

  test(
    'OFF-FILE: Tải lên thành công lưu metadata và bản nội dung cục bộ',
    () async {
      registerFallbackValue(File(''));
      final file = File('${directory.path}/anh.png');
      await file.writeAsBytes([1, 2, 3]);
      when(
        () => remote.buildStoragePath(
          boardId: any(named: 'boardId'),
          cardId: any(named: 'cardId'),
          fileName: any(named: 'fileName'),
        ),
      ).thenReturn(item.fileUrl);
      when(
        () => remote.uploadToStorage(
          bucket: any(named: 'bucket'),
          path: any(named: 'path'),
          file: any(named: 'file'),
          mimeType: any(named: 'mimeType'),
        ),
      ).thenAnswer((_) async => item.fileUrl);
      when(
        () => remote.insertAttachmentRecord(
          cardId: any(named: 'cardId'),
          fileName: any(named: 'fileName'),
          fileUrl: any(named: 'fileUrl'),
          fileType: any(named: 'fileType'),
          fileSize: any(named: 'fileSize'),
        ),
      ).thenAnswer((_) async => item);
      final repository = AttachmentRepositoryImpl(
        remoteDataSource: remote,
        localDataSource: AttachmentLocalDataSource(
          database: db,
          cacheDirectory: directory,
        ),
      );
      expect(
        (await repository.uploadAttachment(
          boardId: 'board-1',
          cardId: 'card-1',
          file: file,
        )).isRight,
        isTrue,
      );
      expect((await db.query('local_attachments')).single['id'], item.id);
      online = false;
      expect(
        (await repository.getAttachmentFile(item.toEntity())).rightOrNull
            ?.existsSync(),
        isTrue,
      );
    },
  );
}

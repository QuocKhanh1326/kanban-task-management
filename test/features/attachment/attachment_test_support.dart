import 'dart:io';

import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:taks_management_kanban/core/database/app_database.dart';
import 'package:taks_management_kanban/core/services/network_info_service.dart';
import 'package:taks_management_kanban/features/attachment/data/datasources/attachment_remote_data_source.dart';
import 'package:taks_management_kanban/features/attachment/data/datasources/attachment_local_data_source.dart';
import 'package:taks_management_kanban/features/attachment/data/repositories/attachment_repository_impl.dart';

class _OnlineNetwork extends NetworkInfoService {
  @override
  Future<bool> get isConnected async => true;
}

Future<void> prepareAttachmentDatabase() async {
  sqfliteFfiInit();
  final db = await AppDatabase.instance.openAppDatabase(
    path: inMemoryDatabasePath,
    factory: databaseFactoryFfi,
  );
  await db.insert('local_boards', {
    'id': 'board-1',
    'title': 'Bảng',
    'owner_id': 'user-1',
  });
  await db.insert('local_columns', {
    'id': 'column-1',
    'board_id': 'board-1',
    'title': 'Cột',
    'position': 1,
  });
  for (final id in [
    'card-1',
    'c',
    'c1',
    '98d78901-abcd-ef01-2345-6789abcdef01',
  ]) {
    await db.insert('local_cards', {
      'id': id,
      'column_id': 'column-1',
      'board_id': 'board-1',
      'title': 'Thẻ',
      'position': 1,
    });
  }
}

AttachmentRepositoryImpl attachmentTestRepository(
  AttachmentRemoteDataSource remote,
  Directory cache,
) => AttachmentRepositoryImpl(
  remoteDataSource: remote,
  localDataSource: AttachmentLocalDataSource(cacheDirectory: cache),
  networkInfo: _OnlineNetwork(),
);

Future<void> closeAttachmentDatabase() => AppDatabase.instance.close();

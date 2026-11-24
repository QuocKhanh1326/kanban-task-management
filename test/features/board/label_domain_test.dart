import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:taks_management_kanban/core/database/app_database.dart';
import 'package:taks_management_kanban/features/board/data/datasources/board_local_data_source.dart';
import 'package:taks_management_kanban/features/board/data/models/board_model.dart';
import 'package:taks_management_kanban/features/board/data/sync/mutation_queue_local_data_source.dart';

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:taks_management_kanban/features/board/data/models/label_model.dart';
import 'package:taks_management_kanban/features/board/data/datasources/label_remote_data_source.dart';
import 'package:taks_management_kanban/features/board/data/repositories/label_repository_impl.dart';
import 'package:taks_management_kanban/core/errors/failures.dart';

class _Remote extends Mock implements LabelRemoteDataSource {}

void main() {
  test(
    'Nhãn mặc định: Lượt tải lỗi không giữ yêu cầu cũ khi thử lại',
    () async {
      final remote = _Remote();
      var fail = true;
      final rows = [
        for (final hex in LabelRepositoryImpl.defaultBoardColors)
          LabelModel(id: hex, boardId: 'retry-board', name: '', colorHex: hex),
      ];
      when(() => remote.getBoardLabels('retry-board')).thenAnswer((_) async {
        if (fail) throw StateError('Mất mạng');
        return rows;
      });
      final repo = LabelRepositoryImpl(remoteDataSource: remote);
      await expectLater(
        repo.fetchBoardLabels('retry-board'),
        throwsA(isA<ServerFailure>()),
      );
      fail = false;
      expect(
        (await repo.fetchBoardLabels('retry-board')).map((row) => row.id),
        rows.map((row) => row.id),
      );
    },
  );

  test(
    'Nhãn mặc định: Năm lượt tải đồng thời chỉ tạo một bộ sáu màu',
    () async {
      final remote = _Remote();
      final stored = <LabelModel>[];
      when(() => remote.getBoardLabels('concurrent-board'))
          .thenAnswer((_) async {
            final snapshot = List<LabelModel>.from(stored);
            await Future<void>.delayed(Duration.zero);
            return snapshot;
          });
      when(
        () => remote.createLabel(
          boardId: 'concurrent-board',
          name: '',
          colorHex: any(named: 'colorHex'),
        ),
      ).thenAnswer((call) async {
        final row = LabelModel(
          id: 'label-${stored.length}',
          boardId: 'concurrent-board',
          name: '',
          colorHex: call.namedArguments[#colorHex] as String,
        );
        stored.add(row);
        return row;
      });
      final results = await Future.wait([
        for (var i = 0; i < 5; i++)
          LabelRepositoryImpl(remoteDataSource: remote)
              .fetchBoardLabels('concurrent-board'),
      ]);
      expect(stored, hasLength(6));
      expect(stored.map((row) => row.colorHex).toSet(), hasLength(6));
      for (final rows in results) {
        expect(rows.map((row) => row.id), stored.map((row) => row.id));
      }
      await LabelRepositoryImpl(remoteDataSource: remote)
          .fetchBoardLabels('concurrent-board');
      expect(stored, hasLength(6));
    },
  );

  test('RA-05F: Hợp đồng nhãn thuộc domain, BLoC không nhập data', () {
    expect(
      File('lib/features/board/domain/repositories/label_repository.dart')
          .existsSync(),
      isTrue,
    );
    for (final name in ['label_bloc', 'label_state', 'label_event']) {
      final s = File('lib/features/board/presentation/bloc/$name.dart').readAsStringSync();
      expect(s.contains('../data/'), isFalse);
    }
  });
  test('RA-05F: Ánh xạ đủ năm trường và giữ hành vi giá trị', () {
    final time = DateTime.utc(2026);
    final dto = LabelModel(
      id: 'l',
      boardId: 'b',
      name: 'Nhãn thử',
      colorHex: '#123456',
      createdAt: time,
    );
    final entity = dto.toEntity();
    expect(entity, isNot(isA<LabelModel>()));
    expect(
      [
        entity.id,
        entity.boardId,
        entity.name,
        entity.colorHex,
        entity.createdAt,
      ],
      ['l', 'b', 'Nhãn thử', '#123456', time],
    );
    expect(entity.copyWith().hashCode, entity.hashCode);
    expect(entity.copyWith(name: 'Tên khác'), isNot(entity));
    expect(LabelModel.fromEntity(entity).toLocalMap(), dto.toLocalMap());
  });
  test('RA-05F: Repository không trả DTO khi đọc, tạo hoặc sửa', () async {
    sqfliteFfiInit();
    final db = await AppDatabase.instance.openAppDatabase(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    addTearDown(() => AppDatabase.instance.close());
    final local = BoardLocalDataSource(database: db);
    final queue = MutationQueueLocalDataSource(database: db);
    await local.saveBoard(
      const BoardModel(id: 'b', title: 'Bảng', ownerId: 'owner'),
    );
    final remote = _Remote();
    final rows = [
      for (final hex in LabelRepositoryImpl.defaultBoardColors)
        LabelModel(id: hex, boardId: 'b', name: '', colorHex: hex),
    ];
    when(() => remote.getBoardLabels('b')).thenAnswer((_) async => rows);
    when(
      () => remote.updateLabel(
        labelId: any(named: 'labelId'),
        name: 'Đổi tên',
        colorHex: '#123456',
      ),
    ).thenAnswer(
      (call) async => LabelModel(
        id: call.namedArguments[#labelId] as String,
        boardId: 'b',
        name: 'Đổi tên',
        colorHex: '#123456',
      ),
    );
    final repo = LabelRepositoryImpl(
      remoteDataSource: remote,
      localDataSource: local,
      mutationQueue: queue,
    );
    expect(
      (await repo.fetchBoardLabels('b')).every((row) => row is! LabelModel),
      isTrue,
    );
    final created = await repo.createLabel(
      boardId: 'b',
      name: 'Nhãn',
      colorHex: '#123456',
    );
    expect(created, isNot(isA<LabelModel>()));
    expect(created.id, matches(RegExp(r'^[0-9a-f-]{36}$')));
    await queue.markAsCompleted((await queue.getPendingMutations()).single.id);
    final updated = await repo.updateLabel(
      labelId: created.id,
      name: 'Đổi tên',
      colorHex: '#123456',
    );
    expect(updated, isNot(isA<LabelModel>()));
    expect(updated.name, 'Đổi tên');
  });
}

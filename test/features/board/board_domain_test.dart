import 'dart:io';

import 'package:taks_management_kanban/features/board/domain/entities/board.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/board_state.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:taks_management_kanban/features/board/data/models/board_model.dart';
import 'package:taks_management_kanban/features/board/data/models/column_model.dart';
import 'package:taks_management_kanban/features/board/data/models/board_member_model.dart';

void main() {
  test('Dashboard phát trạng thái mới khi chỉ bộ đếm công việc thay đổi', () {
    const board = Board(id: 'b', title: 'Bảng', ownerId: 'a');
    expect(
      BoardLoaded([board.copyWith(totalTasks: 1)]),
      isNot(BoardLoaded([board])),
    );
    expect(
      BoardLoaded([board.copyWith(doneTasks: 1)]),
      isNot(BoardLoaded([board])),
    );
  });

  test('RA-05A: Hợp đồng bảng nằm trong domain thuần Dart', () {
    final contract = File(
      'lib/features/board/domain/repositories/board_repository.dart',
    );
    expect(
      contract.existsSync(),
      isTrue,
      reason: 'Hợp đồng không thuộc tầng dữ liệu.',
    );
    final files = Directory('lib/features/board/domain')
        .listSync(recursive: true)
        .whereType<File>();
    for (final file in files) {
      final imports = RegExp(r'''(?:import|export)\s+['"]([^'"]+)['"]''')
          .allMatches(file.readAsStringSync());
      for (final match in imports) {
        final uri = match.group(1)!;
        expect(uri, isNot(contains('/data/')), reason: file.path);
        expect(uri, isNot(startsWith('package:')), reason: file.path);
      }
    }
  });

  test('RA-05A: BLoC bảng và cột không nhập DTO hoặc hợp đồng data', () {
    for (final name in [
      'board_bloc',
      'board_state',
      'board_event',
      'column_bloc',
      'column_state',
      'column_event',
    ]) {
      final file = File('lib/features/board/presentation/bloc/$name.dart');
      final source = file.readAsStringSync();
      expect(
        RegExp(r'''import\s+['"][^'"]*/data/''').hasMatch(source),
        isFalse,
        reason: file.path,
      );
    }
  });

  test('RA-05A: Ánh xạ bảng giữ đủ 15 trường và hành vi giá trị', () {
    final created = DateTime.utc(2026, 10, 1);
    final updated = DateTime.utc(2026, 10, 2);
    final dto = BoardModel(
      id: 'board-a',
      title: 'Bảng thử',
      description: 'Mô tả',
      backgroundColor: '#123456',
      backgroundImage: 'cover.jpg',
      isPrivate: true,
      isArchived: true,
      ownerId: 'owner-a',
      createdAt: created,
      updatedAt: updated,
      totalTasks: 8,
      doneTasks: 3,
      membersCount: 4,
      isStarred: true,
      category: 'Personal',
    );
    final board = dto.toEntity();
    expect(board, isNot(isA<BoardModel>()));
    expect(
      [
        board.id,
        board.title,
        board.description,
        board.backgroundColor,
        board.backgroundImage,
        board.isPrivate,
        board.isArchived,
        board.ownerId,
        board.createdAt,
        board.updatedAt,
        board.totalTasks,
        board.doneTasks,
        board.membersCount,
        board.isStarred,
        board.category,
      ],
      [
        'board-a',
        'Bảng thử',
        'Mô tả',
        '#123456',
        'cover.jpg',
        true,
        true,
        'owner-a',
        created,
        updated,
        8,
        3,
        4,
        true,
        'Personal',
      ],
    );
    expect(board.progress, 3 / 8);
    expect(board.copyWith(title: 'Đổi tên').title, 'Đổi tên');
    expect(board.copyWith(title: 'Đổi tên').ownerId, 'owner-a');
    expect(board.copyWith(description: 'Khác'), isNot(board));
    expect(board.copyWith(clearDescription: true).description, isNull);
    expect(board.copyWith(id: 'board-b'), isNot(board));
    expect(board.copyWith().hashCode, board.hashCode);
    expect(board.copyWith(totalTasks: 0).progress, 0);
    final roundtrip = BoardModel.fromEntity(board);
    expect(roundtrip.toLocalMap(), dto.toLocalMap());
    expect(
      [
        roundtrip.totalTasks,
        roundtrip.doneTasks,
        roundtrip.membersCount,
        roundtrip.isStarred,
        roundtrip.category,
      ],
      [8, 3, 4, true, 'Personal'],
    );
  });

  test('RA-05A: Ánh xạ cột giữ vị trí, bộ đếm và thời gian', () {
    final now = DateTime.utc(2026);
    final dto = ColumnModel(
      id: 'column-a',
      boardId: 'board-a',
      title: 'Đang làm',
      position: 123.5,
      isArchived: true,
      createdAt: now,
      updatedAt: now,
      cardsCount: 7,
    );
    final column = dto.toEntity();
    expect(column, isNot(isA<ColumnModel>()));
    expect(
      [
        column.id,
        column.boardId,
        column.title,
        column.position,
        column.isArchived,
        column.createdAt,
        column.updatedAt,
        column.cardsCount,
      ],
      ['column-a', 'board-a', 'Đang làm', 123.5, true, now, now, 7],
    );
    expect(column.copyWith(position: 200.0).position, 200);
    expect(column.copyWith(cardsCount: 9), column);
    expect(column.copyWith(isArchived: !column.isArchived), isNot(column));
    expect(column.copyWith().hashCode, column.hashCode);
  });

  test('RA-05A: Ánh xạ thành viên giữ hồ sơ và vai trò', () {
    final now = DateTime.utc(2026);
    final dto = BoardMemberModel(
      id: 'member-a',
      boardId: 'board-a',
      userId: 'user-a',
      role: 'OWNER',
      joinedAt: now,
      email: 'a@example.test',
      fullName: 'Tên thử',
      avatarUrl: 'avatar.jpg',
    );
    final member = dto.toEntity();
    expect(member, isNot(isA<BoardMemberModel>()));
    expect(
      [
        member.id,
        member.boardId,
        member.userId,
        member.role,
        member.joinedAt,
        member.email,
        member.fullName,
        member.avatarUrl,
      ],
      [
        'member-a',
        'board-a',
        'user-a',
        'OWNER',
        now,
        'a@example.test',
        'Tên thử',
        'avatar.jpg',
      ],
    );
    expect(member.name, 'Tên thử');
    expect(member.avatar, 'avatar.jpg');
    expect(member.copyWith(fullName: '').name, 'a@example.test');
    expect(member.copyWith(role: 'MEMBER'), isNot(member));
    expect(member.copyWith().hashCode, member.hashCode);
  });
}

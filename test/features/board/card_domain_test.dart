import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:taks_management_kanban/features/board/data/models/card_model.dart';
import 'package:taks_management_kanban/features/board/data/models/subtask_model.dart';
import 'package:taks_management_kanban/features/board/data/models/label_model.dart';
import 'package:taks_management_kanban/features/board/domain/entities/kanban_card.dart';
import 'package:taks_management_kanban/features/board/domain/entities/card_subtask.dart';
import 'package:taks_management_kanban/features/board/domain/entities/card_assignee.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board_label.dart';

void main() {
  test(
    'Đổi tên nhóm giữ nhóm khác; xóa nhóm loại cả mục mới đến từ đồng bộ',
    () {
      const base = KanbanCard(
        id: 'c',
        boardId: 'b',
        columnId: 'col',
        title: 'Thẻ',
        position: 1,
        checklists: [(id: 'list', title: 'Tên cũ')],
      );
      final current = base.copyWith(
        checklists: [...base.checklists, (id: 'other', title: 'Khác')],
        subtasks: const [
          CardSubtask(
            id: 'late',
            cardId: 'c',
            title: 'Mới',
            position: 1,
            checklistId: 'list',
          ),
        ],
      );
      final renamed = current.applyEdits(
        base.copyWith(checklists: [(id: 'list', title: 'Tên mới')]),
        base: base,
      );
      expect(renamed.checklists.first.title, 'Tên mới');
      expect(renamed.checklists.last.id, 'other');
      final removed = current.applyEdits(
        base.copyWith(checklists: []),
        base: base,
      );
      expect(removed.checklists.single.id, 'other');
      expect(removed.subtasks, isEmpty);
      final stale = base.appendSubtask(
        const CardSubtask(
          id: 'draft',
          cardId: 'c',
          title: 'Bản nháp',
          position: 1,
          checklistId: 'list',
        ),
      );
      final afterRemoteDelete = base
          .copyWith(checklists: [])
          .applyEdits(stale, base: base);
      expect(afterRemoteDelete.checklists, isEmpty);
      expect(afterRemoteDelete.subtasks, isEmpty);
    },
  );
  test('RA-06L: Ghép việc phụ mới từ bản nháp vào cuối dữ liệu mới nhất', () {
    const base = KanbanCard(
      id: 'c',
      boardId: 'b',
      columnId: 'col',
      title: 'Thẻ',
      position: 1,
    );
    final edited = base.appendSubtask(
      const CardSubtask(
        id: 'mine',
        cardId: 'c',
        title: 'Tôi thêm',
        position: 0,
      ),
    );
    final current = base.copyWith(
      subtasks: const [
        CardSubtask(
          id: 'other',
          cardId: 'c',
          title: 'Người khác thêm',
          position: 1e25,
          isCompleted: true,
        ),
      ],
    );
    final result = current.applyEdits(edited, base: base);
    expect(result.subtasks.map((t) => t.id), ['other', 'mine']);
    expect(result.subtasks.map((t) => t.position), [65536, 131072]);
    expect(result.completedSubtasksCount, 1);
  });

  test('RA-06L: Thêm việc phụ chuẩn hóa thứ tự mà không mất trạng thái', () {
    const card = KanbanCard(
      id: 'c',
      boardId: 'b',
      columnId: 'col',
      title: 'Thẻ',
      position: 1,
      subtasks: [
        CardSubtask(
          id: 'a',
          cardId: 'c',
          title: 'Đã làm',
          position: 1e25,
          isCompleted: true,
        ),
      ],
    );
    final result = card.appendSubtask(
      const CardSubtask(id: 'n', cardId: 'c', title: 'Mới', position: 0),
    );
    expect(result.subtasks.map((t) => t.id), ['a', 'n']);
    expect(result.subtasks.map((t) => t.position), [65536, 131072]);
    expect(result.subtasks.first.isCompleted, isTrue);
    expect(result.subtasksCount, 2);
    expect(result.completedSubtasksCount, 1);
    expect(card.subtasks.single.position, 1e25);
  });

  test(
    'RA-06G: Các đường mở thẻ dùng màn hình thật, không giữ sheet dữ liệu mẫu',
    () {
      expect(
        File('lib/features/board/presentation/widgets/card_detail_sheet.dart')
            .existsSync(),
        isFalse,
      );
      expect(
        File('lib/app/card_detail_route.dart').readAsStringSync(),
        contains('CardDetailScreen('),
      );
      for (final path in [
        'lib/features/board/presentation/widgets/kanban_column_view.dart',
        'lib/app/notification_navigator.dart',
      ]) {
        final source = File(path).readAsStringSync();
        expect(source, contains('context.read<CardDetailBuilder>()('));
        expect(source, isNot(contains('CardDetailSheet')));
        expect(source, isNot(contains('card_detail_sheet.dart')));
      }
    },
  );
  test('RA-06B: copyWith giữ snapshot quan hệ khi danh sách nhập tiếp tục thay đổi', () {
    const base = KanbanCard(
      id: 'c',
      boardId: 'b',
      columnId: 'col',
      title: 'Thẻ',
      position: 1,
    );
    final labels = <BoardLabel>[
      const BoardLabel(
        id: 'l',
        boardId: 'b',
        name: 'Nhãn',
        colorHex: '#123456',
      ),
    ];
    final tasks = <CardSubtask>[
      const CardSubtask(id: 't', cardId: 'c', title: 'Việc', position: 1),
    ];
    final people = <CardAssignee>[const CardAssignee(id: 'u')];
    final snapshot = base.copyWith(
      labels: labels,
      subtasks: tasks,
      assignees: people,
    );
    labels.clear();
    tasks.clear();
    people.clear();
    expect(snapshot.labels.single.id, 'l');
    expect(snapshot.subtasks.single.id, 't');
    expect(snapshot.assignees.single.id, 'u');
  });
  test(
    'RA-06B: DTO và entity giữ đủ trường, quan hệ và thời gian hai chiều',
    () {
      final stamp = DateTime.utc(2026, 10, 28, 9, 12, 13);
      final dto = CardModel(
        id: 'c',
        boardId: 'b',
        columnId: 'col',
        title: 'Thẻ',
        position: 123.5,
        description: 'Mô tả',
        startDate: stamp,
        dueDate: stamp.add(const Duration(days: 2)),
        isCompleted: true,
        coverUrl: 'Ảnh',
        createdBy: 'owner',
        createdAt: stamp,
        updatedAt: stamp,
        priority: 'HIGH',
        subtasksCount: 9,
        completedSubtasksCount: 3,
        commentsCount: 7,
        attachmentsCount: 4,
        labels: [
          LabelModel(
            id: 'l',
            boardId: 'b',
            name: 'Nhãn',
            colorHex: '#123456',
            createdAt: stamp,
          ),
        ],
        subtasks: [
          SubtaskModel(
            id: 't',
            cardId: 'c',
            title: 'Việc phụ',
            position: 5,
            isCompleted: true,
            createdAt: stamp,
            updatedAt: stamp,
          ),
        ],
        assignees: const [
          {'id': 'u', 'name': 'Người dùng', 'avatar': 'Ảnh đại diện'},
        ],
      );
      final entity = dto.toEntity();
      expect(
        entity.assignees.single,
        const CardAssignee(id: 'u', name: 'Người dùng', avatar: 'Ảnh đại diện'),
      );
      expect(entity.labels.single.createdAt, stamp);
      expect(entity.subtasks.single.updatedAt, stamp);
      final restored = CardModel.fromEntity(entity);
      expect(restored.toMap(), dto.toMap());
      expect(restored.toLocalMap(), dto.toLocalMap());
      expect(
        restored.labels.single.toLocalMap(),
        dto.labels.single.toLocalMap(),
      );
      expect(
        restored.subtasks.single.toLocalMap(),
        dto.subtasks.single.toLocalMap(),
      );
      expect(restored.assignees, dto.assignees);
      expect([restored.subtasksCount, restored.completedSubtasksCount], [9, 3]);
      const nullable = CardModel(
        id: 'null',
        boardId: 'b',
        columnId: 'col',
        title: '',
        position: 0,
        priority: null,
      );
      expect(CardModel.fromEntity(nullable.toEntity()).priority, isNull);
    },
  );

  test('RA-06B: Ghép bản nháp giữ trường máy chủ và quan hệ mới, không hồi sinh việc phụ đã xóa', () {
    const task = CardSubtask(id: 't', cardId: 'c', title: 'Cũ', position: 1);
    const deleted = CardSubtask(
      id: 'deleted',
      cardId: 'c',
      title: 'Đã xóa',
      position: 2,
    );
    const oldLabel = BoardLabel(
      id: 'old',
      boardId: 'b',
      name: 'Cũ',
      colorHex: '#123456',
    );
    const serverLabel = BoardLabel(
      id: 'server',
      boardId: 'b',
      name: 'Máy chủ',
      colorHex: '#234567',
    );
    const newLabel = BoardLabel(
      id: 'new',
      boardId: 'b',
      name: 'Mới',
      colorHex: '#345678',
    );
    const base = KanbanCard(
      id: 'c',
      boardId: 'b',
      columnId: 'col',
      title: 'Cũ',
      description: 'Cũ',
      position: 1,
      labels: [oldLabel],
      subtasks: [task, deleted],
      assignees: [CardAssignee(id: 'old')],
    );
    final server = base.copyWith(
      title: 'Máy chủ',
      description: 'Mô tả mới',
      position: 9,
      labels: [oldLabel, serverLabel],
      subtasks: [task.copyWith(title: 'Tên máy chủ')],
      assignees: const [
        CardAssignee(id: 'old'),
        CardAssignee(id: 'server'),
      ],
    );
    final draft = base.copyWith(
      title: 'Bản nháp',
      labels: [newLabel],
      subtasks: [
        task.copyWith(isCompleted: true),
        deleted.copyWith(isCompleted: true),
      ],
      assignees: const [CardAssignee(id: 'new')],
    );
    final merged = server.applyEdits(draft, base: base);
    expect(
      [merged.title, merged.description, merged.position],
      ['Bản nháp', 'Mô tả mới', 9],
    );
    expect(merged.labels.map((l) => l.id), ['server', 'new']);
    expect(merged.assignees.map((a) => a.id), ['server', 'new']);
    expect(merged.subtasks.single.title, 'Tên máy chủ');
    expect(merged.subtasks.single.isCompleted, isTrue);
    expect([merged.subtasksCount, merged.completedSubtasksCount], [1, 1]);
  });

  test(
    'RA-06B: Xóa trường nullable giữ null; bản nháp không đổi chủ/ID/thời gian',
    () {
      final stamp = DateTime.utc(2026, 10, 28);
      final base = KanbanCard(
        id: 'c',
        boardId: 'b',
        columnId: 'col',
        title: 'Thẻ',
        position: 1,
        description: 'Cũ',
        startDate: stamp,
        dueDate: stamp,
        coverUrl: 'Ảnh',
        createdBy: 'owner',
        createdAt: stamp,
        updatedAt: stamp,
        priority: null,
      );
      final draft = base.copyWith(
        id: 'khác',
        boardId: 'khác',
        createdBy: 'khác',
        createdAt: stamp.add(const Duration(days: 1)),
        updatedAt: stamp.add(const Duration(days: 1)),
        clearDescription: true,
        clearStartDate: true,
        clearDueDate: true,
        clearCoverUrl: true,
      );
      final merged = base.applyEdits(draft, base: base);
      expect([
        merged.description,
        merged.startDate,
        merged.dueDate,
        merged.coverUrl,
      ], everyElement(isNull));
      expect(
        [merged.id, merged.boardId, merged.createdBy],
        ['c', 'b', 'owner'],
      );
      expect([merged.createdAt, merged.updatedAt], [stamp, stamp]);
      expect(merged.priority, 'MEDIUM');
    },
  );

  test(
    'RA-06B: Biên DTO chuẩn hóa alias và định danh trống của người phụ trách',
    () {
      const dto = CardModel(
        id: 'c',
        boardId: 'b',
        columnId: 'col',
        title: 'Thẻ',
        position: 1,
        assignees: [
          {'user_id': 'u', 'full_name': 'Tên', 'avatar_url': 'Ảnh'},
          {'name': 'Thiếu ID'},
          {'id': null},
        ],
      );
      final people = dto.toEntity().assignees;
      expect(
        people.first,
        const CardAssignee(id: 'u', name: 'Tên', avatar: 'Ảnh'),
      );
      expect(people.skip(1).map((p) => p.id), ['', '']);
      expect(
        const CardAssignee(id: 'u') == const CardAssignee(id: 'u'),
        isTrue,
      );
    },
  );

  test('RA-06B: Hợp đồng thẻ và các kiểu quan hệ thuộc domain', () {
    for (final name in ['kanban_card', 'card_subtask', 'card_assignee']) {
      final file = File('lib/features/board/domain/entities/$name.dart');
      expect(file.existsSync(), isTrue);
      expect(file.readAsStringSync(), isNot(contains('data/')));
      expect(file.readAsStringSync(), isNot(contains('package:flutter/')));
    }
    final contract = File(
      'lib/features/board/domain/repositories/card_repository.dart',
    );
    expect(contract.existsSync(), isTrue);
    expect(contract.readAsStringSync(), isNot(contains('CardModel')));
    for (final file in [
      'presentation/bloc/card_bloc.dart',
      'presentation/bloc/card_event.dart',
      'presentation/bloc/card_state.dart',
      'presentation/screens/card_detail_screen.dart',
      'presentation/widgets/card_item_widget.dart',
    ]) {
      final source = File('lib/features/board/$file').readAsStringSync();
      expect(source, isNot(contains('models/card_model.dart')));
      expect(source, isNot(contains('models/subtask_model.dart')));
    }
  });
}

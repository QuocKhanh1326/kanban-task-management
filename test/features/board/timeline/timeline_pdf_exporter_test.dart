import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board_column.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board_member.dart';
import 'package:taks_management_kanban/features/board/domain/entities/card_assignee.dart';
import 'package:taks_management_kanban/features/board/domain/entities/card_dependency.dart';
import 'package:taks_management_kanban/features/board/domain/entities/kanban_card.dart';
import 'package:taks_management_kanban/features/board/presentation/services/timeline_pdf_exporter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('TimelinePdfExporter.buildPdfBytes tạo tệp PDF A4 hợp lệ cho bảng có phụ thuộc và xung đột', () async {
    final bytes = await TimelinePdfExporter.buildPdfBytes(
      board: const Board(
        id: 'b1',
        title: 'Phát triển App KBoard v2.0',
        ownerId: 'u1',
      ),
      columns: const [
        BoardColumn(id: 'col1', boardId: 'b1', title: 'Phân tích', position: 1000),
        BoardColumn(id: 'col2', boardId: 'b1', title: 'Thực hiện', position: 2000),
      ],
      cards: [
        KanbanCard(
          id: 'c1',
          columnId: 'col1',
          boardId: 'b1',
          title: 'Rà soát chính sách RLS Storage',
          position: 1000,
          startDate: DateTime(2026, 11, 20),
          dueDate: DateTime(2026, 11, 25),
          isCompleted: true,
          assignees: const [CardAssignee(id: 'u1', name: 'Quốc Khanh')],
        ),
        KanbanCard(
          id: 'c2',
          columnId: 'col2',
          boardId: 'b1',
          title: 'Xây dựng biểu đồ Tiến độ Gantt',
          position: 2000,
          startDate: DateTime(2026, 11, 23),
          dueDate: DateTime(2026, 12, 2),
          assignees: const [CardAssignee(id: 'u2', name: 'Minh Anh')],
        ),
        const KanbanCard(
          id: 'c3',
          columnId: 'col2',
          boardId: 'b1',
          title: 'Công việc chưa đặt ngày',
          position: 3000,
        ),
      ],
      dependencies: const [
        CardDependency(
          id: 'd1',
          boardId: 'b1',
          predecessorCardId: 'c1',
          successorCardId: 'c2',
        ),
      ],
      members: const [
        BoardMember(
          id: 'bm1',
          boardId: 'b1',
          userId: 'u1',
          role: 'OWNER',
          fullName: 'Quốc Khanh',
        ),
      ],
      exportedBy: 'Quốc Khanh',
      today: DateTime(2026, 11, 29),
    );

    expect(bytes, isNotEmpty);
    expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
  });

  test('TimelinePdfExporter.buildPdfBytes xử lý an toàn khi bảng chưa có thẻ nào', () async {
    final bytes = await TimelinePdfExporter.buildPdfBytes(
      board: const Board(id: 'b2', title: 'Bảng trống', ownerId: 'u1'),
      columns: const [],
      cards: const [],
      dependencies: const [],
      members: const [],
      today: DateTime(2026, 12, 5),
    );

    expect(bytes, isNotEmpty);
    expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
  });

  test('TimelinePdfExporter.buildFileName chuyển đúng tiêu đề tiếng Việt có dấu', () {
    const board = Board(
      id: 'b3',
      title: 'Phát triển App KBoard v2.0',
      ownerId: 'u1',
    );
    expect(
      TimelinePdfExporter.buildFileName(board, now: DateTime(2026, 12, 5)),
      'kboard-tiendo-phat-trien-app-kboard-v2-0-20261205.pdf',
    );
  });
}

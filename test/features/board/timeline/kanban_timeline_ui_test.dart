import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board_column.dart';
import 'package:taks_management_kanban/features/board/domain/entities/card_dependency.dart';
import 'package:taks_management_kanban/features/board/domain/entities/kanban_card.dart';
import 'package:taks_management_kanban/features/board/domain/repositories/board_member_repository.dart';
import 'package:taks_management_kanban/features/board/domain/repositories/card_dependency_repository.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/card_bloc.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/card_event.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/card_state.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/column_bloc.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/column_event.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/column_state.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/label_bloc.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/label_event.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/label_state.dart';
import 'package:taks_management_kanban/features/board/presentation/screens/board_detail_screen.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/card_dependencies_section.dart';

class _MockColumnBloc extends MockBloc<ColumnEvent, ColumnState>
    implements ColumnBloc {}

class _MockCardBloc extends MockBloc<CardEvent, CardState>
    implements CardBloc {}

class _MockLabelBloc extends MockBloc<LabelEvent, LabelState>
    implements LabelBloc {}

class _MockMemberRepo extends Mock implements BoardMemberRepository {}

class _FakeDependencyRepo implements CardDependencyRepository {
  List<CardDependency> items;

  _FakeDependencyRepo(this.items);

  @override
  List<CardDependency>? getCachedDependencies(String boardId) => items;

  @override
  Future<List<CardDependency>> getLocalDependencies(String boardId) async =>
      items;

  @override
  Future<List<CardDependency>> fetchDependencies(String boardId) async => items;

  @override
  Future<CardDependency> addDependency({
    required String boardId,
    required String predecessorCardId,
    required String successorCardId,
  }) async {
    final created = CardDependency(
      id: 'new-$predecessorCardId-$successorCardId',
      boardId: boardId,
      predecessorCardId: predecessorCardId,
      successorCardId: successorCardId,
    );
    items = [...items, created];
    return created;
  }

  @override
  Future<void> removeDependency({
    required String boardId,
    required String predecessorCardId,
    required String successorCardId,
  }) async {
    items = items
        .where(
          (e) =>
              !(e.predecessorCardId == predecessorCardId &&
                  e.successorCardId == successorCardId),
        )
        .toList();
  }
}

void main() {
  testWidgets(
    'BoardDetailScreen chuyển sang chế độ Tiến độ, thu gọn cột trái và mở thẻ chưa đặt ngày',
    (tester) async {
      final columnBloc = _MockColumnBloc();
      final cardBloc = _MockCardBloc();
      final labelBloc = _MockLabelBloc();
      final memberRepo = _MockMemberRepo();
      final depRepo = _FakeDependencyRepo([
        const CardDependency(
          id: 'd1',
          boardId: 'b1',
          predecessorCardId: 'c1',
          successorCardId: 'c2',
        ),
      ]);

      final columns = [
        const BoardColumn(
          id: 'col1',
          boardId: 'b1',
          title: 'Phân tích',
          position: 1024,
        ),
      ];
      final now = DateTime.now();
      final cards = [
        KanbanCard(
          id: 'c1',
          columnId: 'col1',
          boardId: 'b1',
          title: 'Khảo sát nghiệp vụ',
          position: 1024,
          startDate: now.subtract(const Duration(days: 2)),
          dueDate: now.add(const Duration(days: 2)),
        ),
        KanbanCard(
          id: 'c2',
          columnId: 'col1',
          boardId: 'b1',
          title: 'Thiết kế CSDL',
          position: 2048,
          startDate: now.add(const Duration(days: 1)),
          dueDate: now.add(const Duration(days: 4)),
        ),
        const KanbanCard(
          id: 'c3',
          columnId: 'col1',
          boardId: 'b1',
          title: 'Việc chưa có lịch',
          position: 3072,
        ),
      ];

      when(() => columnBloc.state).thenReturn(ColumnLoaded(columns));
      when(() => cardBloc.state).thenReturn(CardLoaded(cards));
      when(() => labelBloc.state).thenReturn(const LabelLoaded(labels: []));
      when(() => memberRepo.getCachedMembers('b1')).thenReturn(const []);
      when(() => memberRepo.getLocalMembers('b1')).thenAnswer((_) async => []);
      when(() => memberRepo.fetchBoardMembers('b1')).thenAnswer((_) async => []);

      await tester.pumpWidget(
        RepositoryProvider<CardDependencyRepository>.value(
          value: depRepo,
          child: MultiBlocProvider(
            providers: [
              BlocProvider<ColumnBloc>.value(value: columnBloc),
              BlocProvider<CardBloc>.value(value: cardBloc),
              BlocProvider<LabelBloc>.value(value: labelBloc),
            ],
            child: MaterialApp(
              home: BoardDetailScreen(
                board: const Board(
                  id: 'b1',
                  title: 'Dự án KBoard',
                  ownerId: 'u1',
                ),
                memberRepository: memberRepo,
                currentUserId: 'u1',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Bảng Kanban'), findsOneWidget);
      expect(find.text('Tiến độ'), findsOneWidget);
      expect(find.text('Xuất PDF'), findsNothing);

      await tester.tap(find.text('Tiến độ'));
      await tester.pumpAndSettle();

      expect(find.text('Xuất PDF'), findsOneWidget);
      expect(find.text('CÔNG VIỆC'), findsOneWidget);
      expect(find.text('Chưa lịch (1)'), findsOneWidget);
      expect(find.text('Khảo sát nghiệp vụ'), findsWidgets);

      await tester.tap(find.byIcon(Icons.chevron_left));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.chevron_right), findsOneWidget);
      expect(find.text('CÔNG VIỆC'), findsNothing);

      await tester.tap(find.text('Chưa lịch (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Thẻ chưa đặt ngày (1)'), findsOneWidget);
      expect(find.text('Việc chưa có lịch'), findsOneWidget);
    },
  );

  testWidgets(
    'CardDependenciesSection hiển thị xung đột lịch, thêm và gỡ phụ thuộc',
    (tester) async {
      final cardA = KanbanCard(
        id: 'c1',
        columnId: 'col1',
        boardId: 'b1',
        title: 'Thẻ A',
        position: 1024,
        startDate: DateTime(2026, 12, 1),
        dueDate: DateTime(2026, 12, 6),
      );
      final cardB = KanbanCard(
        id: 'c2',
        columnId: 'col1',
        boardId: 'b1',
        title: 'Thẻ B',
        position: 2048,
        startDate: DateTime(2026, 12, 4),
        dueDate: DateTime(2026, 12, 9),
      );
      final cardC = KanbanCard(
        id: 'c3',
        columnId: 'col1',
        boardId: 'b1',
        title: 'Thẻ C',
        position: 3072,
      );

      final depRepo = _FakeDependencyRepo([
        const CardDependency(
          id: 'd1',
          boardId: 'b1',
          predecessorCardId: 'c1',
          successorCardId: 'c2',
        ),
      ]);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: CardDependenciesSection(
                boardId: 'b1',
                card: cardB,
                boardCards: [cardA, cardB, cardC],
                canWrite: true,
                repository: depRepo,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('PHỤ THUỘC CÔNG VIỆC'), findsOneWidget);
      expect(find.text('Thẻ A'), findsOneWidget);
      expect(find.textContaining('Cảnh báo xung đột lịch'), findsOneWidget);

      await tester.tap(find.text('Thêm'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Thẻ C'));
      await tester.pumpAndSettle();
      expect(depRepo.items, hasLength(2));
      expect(find.text('Thẻ C'), findsOneWidget);

      await tester.tap(find.byTooltip('Gỡ phụ thuộc').first);
      await tester.pumpAndSettle();
      expect(depRepo.items, hasLength(1));
    },
  );
}

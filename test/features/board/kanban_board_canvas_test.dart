import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/card_bloc.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/card_event.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/card_state.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/column_bloc.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/column_event.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/column_state.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board_column.dart';
import 'package:taks_management_kanban/features/board/domain/entities/card_filter_criteria.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/kanban_board_canvas.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/kanban_card_slot.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/kanban_column_drag_slot.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/kanban_add_column_target.dart';
import 'package:taks_management_kanban/features/board/domain/entities/kanban_card.dart';
import 'package:taks_management_kanban/features/board/presentation/card_detail_builder.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/label_bloc.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/label_event.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/label_state.dart';

class _Columns extends MockBloc<ColumnEvent, ColumnState>
    implements ColumnBloc {}

class _Cards extends MockBloc<CardEvent, CardState> implements CardBloc {}

class _Labels extends MockBloc<LabelEvent, LabelState> implements LabelBloc {}

void main() {
  for (final hasCards in [true, false]) {
    testWidgets('Chờ kết quả thẻ đầu tiên trước khi hiện cột ($hasCards)', (
      tester,
    ) async {
      final columns = _Columns();
      final cards = _Cards();
      final states = StreamController<CardState>.broadcast();
      addTearDown(states.close);
      when(() => columns.state).thenReturn(
        const ColumnLoaded([
          BoardColumn(id: 'col', boardId: 'b', title: 'Cột chờ', position: 1),
        ]),
      );
      whenListen(cards, states.stream, initialState: const CardLoading());
      await tester.pumpWidget(
        MaterialApp(
          home: MultiBlocProvider(
            providers: [
              BlocProvider<ColumnBloc>.value(value: columns),
              BlocProvider<CardBloc>.value(value: cards),
            ],
            child: Scaffold(
              body: KanbanBoardCanvas(
                board: const Board(id: 'b', ownerId: 'u', title: 'Bảng'),
                members: const [],
                filterCriteria: const CardFilterCriteria(),
                onCreateColumn: () {},
                onDeleteColumn: (_) {},
              ),
            ),
          ),
        ),
      );
      expect(find.text('Cột chờ'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      if (!hasCards) {
        states.add(const CardFailureState('Không thể tải thẻ.'));
        await tester.pump();
        expect(find.text('Không thể tải thẻ.'), findsOneWidget);
        expect(find.text('Cột chờ'), findsNothing);
        expect(find.byType(CircularProgressIndicator), findsNothing);
      }

      states.add(
        CardLoaded([
          if (hasCards)
            const KanbanCard(
              id: 'card',
              columnId: 'col',
              boardId: 'b',
              title: 'Thẻ đã lưu',
              position: 1,
            ),
        ]),
      );
      await tester.pump();
      expect(find.text('Cột chờ'), findsOneWidget);
      expect(find.text('Thẻ đã lưu'), hasCards ? findsOneWidget : findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets(
    'Hai thiết bị: lưu từ chi tiết dùng mốc mới đã hiển thị, không mốc lúc mở thẻ',
    (tester) async {
      final columns = _Columns();
      final cards = _Cards();
      final labels = _Labels();
      final states = StreamController<CardState>.broadcast();
      const original = KanbanCard(
        id: 'c',
        boardId: 'b',
        columnId: 'col',
        title: 'Gốc',
        position: 1,
      );
      final remote = original.copyWith(title: 'Tiêu đề của A');
      whenListen(
        cards,
        states.stream,
        initialState: const CardLoaded([original]),
      );
      when(() => columns.state).thenReturn(
        const ColumnLoaded([
          BoardColumn(id: 'col', boardId: 'b', title: 'Cột', position: 1),
        ]),
      );
      when(() => labels.state).thenReturn(const LabelLoaded(labels: []));
      Widget detail({
        required card,
        required boardTitle,
        required columns,
        members,
        required onUpdateCard,
        required onDeleteCard,
        initialScrollToComments,
        targetCommentId,
        autoFocusComment,
        initialReplyUserName,
      }) => Scaffold(
        body: TextButton(
          onPressed: () =>
              onUpdateCard(remote.copyWith(description: 'Mô tả của B')),
          child: const Text('Lưu mô tả'),
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: MultiRepositoryProvider(
            providers: [
              RepositoryProvider<CardDetailBuilder>.value(value: detail),
            ],
            child: MultiBlocProvider(
              providers: [
                BlocProvider<ColumnBloc>.value(value: columns),
                BlocProvider<CardBloc>.value(value: cards),
                BlocProvider<LabelBloc>.value(value: labels),
              ],
              child: Scaffold(
                body: KanbanBoardCanvas(
                  board: const Board(id: 'b', ownerId: 'u', title: 'Bảng'),
                  members: const [],
                  filterCriteria: const CardFilterCriteria(),
                  onCreateColumn: () {},
                  onDeleteColumn: (_) {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Gốc'));
      await tester.pumpAndSettle();
      states.add(CardLoaded([remote]));
      await tester.pump();
      await tester.tap(find.text('Lưu mô tả'));
      await tester.pump();
      final event =
          verify(() => cards.add(captureAny())).captured.single as CardUpdated;
      expect(event.base, remote);
      expect(event.card.description, 'Mô tả của B');
      await tester.pumpWidget(const SizedBox());
      await states.close();
      await cards.close();
      await columns.close();
      await labels.close();
    },
  );
  setUpAll(() {
    registerFallbackValue(const ColumnFetchRequested('b'));
    registerFallbackValue(const CardsFetchRequested('b'));
  });

  testWidgets('U18: chuyển thẻ chỉ dựng lại danh sách của các cột đổi', (
    tester,
  ) async {
    final columns = _Columns();
    final cards = _Cards();
    final states = StreamController<CardState>.broadcast();
    const moved = KanbanCard(
      id: 'moved',
      boardId: 'b',
      columnId: 'a',
      title: 'Thẻ được chuyển',
      position: 1,
    );
    const untouched = KanbanCard(
      id: 'untouched',
      boardId: 'b',
      columnId: 'c',
      title: 'Thẻ ở cột khác',
      position: 1,
    );
    when(() => columns.state).thenReturn(
      const ColumnLoaded([
        BoardColumn(id: 'a', boardId: 'b', title: 'Cột A', position: 1),
        BoardColumn(id: 'b', boardId: 'b', title: 'Cột B', position: 2),
        BoardColumn(id: 'c', boardId: 'b', title: 'Cột C', position: 3),
      ]),
    );
    whenListen(
      cards,
      states.stream,
      initialState: const CardLoaded([moved, untouched]),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: MultiBlocProvider(
          providers: [
            BlocProvider<ColumnBloc>.value(value: columns),
            BlocProvider<CardBloc>.value(value: cards),
          ],
          child: Scaffold(
            body: KanbanBoardCanvas(
              board: const Board(id: 'b', ownerId: 'u', title: 'Bảng'),
              members: const [],
              filterCriteria: const CardFilterCriteria(),
              onCreateColumn: () {},
              onDeleteColumn: (_) {},
            ),
          ),
        ),
      ),
    );
    final movedSlot = find.byKey(const ValueKey('slot_moved'));
    final unrelatedSlot = find.byKey(const ValueKey('slot_untouched'));
    final before = tester.widget<KanbanCardSlot>(unrelatedSlot);
    states.add(CardLoaded([moved.copyWith(columnId: 'b'), untouched]));
    await tester.pump();
    expect(tester.widget<KanbanCardSlot>(movedSlot).card.columnId, 'b');
    expect(tester.widget<KanbanCardSlot>(unrelatedSlot), same(before));
    await tester.pumpWidget(const SizedBox());
    await states.close();
    await cards.close();
    await columns.close();
  });

  testWidgets('Canvas nối đổi tên, tạo thẻ và kéo cột về BLoC đúng bảng', (
    tester,
  ) async {
    final columns = _Columns();
    final cards = _Cards();
    const first = BoardColumn(
      id: 'a',
      boardId: 'b',
      title: 'Cột A',
      position: 1,
    );
    const second = BoardColumn(
      id: 'z',
      boardId: 'b',
      title: 'Cột B',
      position: 2,
    );
    when(() => columns.state).thenReturn(const ColumnLoaded([first, second]));
    when(() => cards.state).thenReturn(const CardLoaded([]));
    var created = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: MultiBlocProvider(
          providers: [
            BlocProvider<ColumnBloc>.value(value: columns),
            BlocProvider<CardBloc>.value(value: cards),
          ],
          child: Scaffold(
            body: KanbanBoardCanvas(
              board: const Board(id: 'b', ownerId: 'u', title: 'Bảng'),
              members: const [],
              filterCriteria: const CardFilterCriteria(),
              onCreateColumn: () => created++,
              onDeleteColumn: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Cột A'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), '  Đã đổi  ');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    final renamed =
        verify(() => columns.add(captureAny())).captured.single
            as ColumnUpdateTitleSubmitted;
    expect(renamed.columnId, 'a');
    expect(renamed.boardId, 'b');
    expect(renamed.newTitle, 'Đã đổi');
    await tester.tap(find.byTooltip('Thêm thẻ').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '  Thẻ mới  ');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Thêm thẻ'));
    await tester.pumpAndSettle();
    final card =
        verify(() => cards.add(captureAny())).captured.single
            as CardQuickCreated;
    expect(card.boardId, 'b');
    expect(card.columnId, 'a');
    expect(card.title, 'Thẻ mới');
    final slot = tester
        .widgetList<KanbanColumnDragSlot>(find.byType(KanbanColumnDragSlot))
        .first;
    slot.onDragStarted();
    await tester.pump();
    final target = tester.widget<KanbanAddColumnTarget>(
      find.byType(KanbanAddColumnTarget),
    );
    target.onPressed();
    expect(created, 1);
    target.onAcceptWithDetails(
      DragTargetDetails(data: first, offset: Offset.zero),
    );
    await tester.pump();
    final moved =
        verify(() => columns.add(captureAny())).captured.single as ColumnMoved;
    expect(moved.columnId, 'a');
    expect(moved.targetIndex, 2);
    expect(moved.boardId, 'b');
    slot.onDragEnd(
      DraggableDetails(
        wasAccepted: true,
        velocity: Velocity.zero,
        offset: Offset.zero,
      ),
    );
    await tester.pumpWidget(const SizedBox());
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/kanban_card_slot.dart';
import 'package:taks_management_kanban/features/board/domain/entities/kanban_card.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/kanban_card_column.dart';

const cardA = KanbanCard(
  id: 'a',
  boardId: 'b',
  columnId: 'one',
  title: 'Thẻ A',
  position: 1,
);
const cardB = KanbanCard(
  id: 'b',
  boardId: 'b',
  columnId: 'one',
  title: 'Thẻ B',
  position: 2,
);

void main() {
  late ValueNotifier<CardDragInfo> drag;
  setUp(() => drag = ValueNotifier(const CardDragInfo()));
  tearDown(() => drag.dispose());

  Widget column({
    String id = 'one',
    List<KanbanCard> cards = const [cardA, cardB],
    ValueChanged<KanbanCard>? onOpen,
    VoidCallback? onStart,
    VoidCallback? onEnd,
    ValueChanged<Offset>? onMove,
    void Function(KanbanCard, String, int)? onDrop,
  }) => KanbanCardColumn(
    key: ValueKey(id),
    columnId: id,
    columnWidth: 280,
    cards: cards,
    cardDragNotifier: drag,
    header: SizedBox(height: 32, child: Text('Cột $id')),
    footer: const SizedBox(height: 20),
    onOpenCard: onOpen ?? (_) {},
    onHorizontalDragUpdate: onMove,
    onCardDragStarted: (card) {
      onStart?.call();
      drag.value = CardDragInfo(
        draggingCard: card,
        hoveredColumnId: id,
        hoveredCardIndex: cards.indexOf(card),
      );
    },
    onCardDragHover: (target, index) => drag.value = CardDragInfo(
      draggingCard: drag.value.draggingCard,
      hoveredColumnId: target,
      hoveredCardIndex: index,
    ),
    onCardDragLeave: (target) {
      if (drag.value.hoveredColumnId == target) {
        drag.value = CardDragInfo(draggingCard: drag.value.draggingCard);
      }
    },
    onCardDragEnded: () {
      onEnd?.call();
      drag.value = const CardDragInfo();
    },
    onCardDropped: onDrop ?? (_, _, _) {},
  );

  Widget host(Widget child) => MaterialApp(
    home: Scaffold(
      body: Align(alignment: Alignment.topLeft, child: child),
    ),
  );

  testWidgets(
    'RA-06M: Danh sách giữ thứ tự đầu vào, mở đúng thẻ và nhận cập nhật',
    (tester) async {
      KanbanCard? opened;
      await tester.pumpWidget(host(column(onOpen: (card) => opened = card)));
      expect(
        tester.getTopLeft(find.text('Thẻ A')).dy,
        lessThan(tester.getTopLeft(find.text('Thẻ B')).dy),
      );
      await tester.tap(find.text('Thẻ B'));
      expect(opened?.id, 'b');
      await tester.pumpWidget(
        host(column(cards: const [cardB], onOpen: (card) => opened = card)),
      );
      expect(find.text('Thẻ A'), findsNothing);
      expect(find.text('Cột one'), findsOneWidget);
    },
  );

  for (final outside in [false, true]) {
    testWidgets(
      'DM06: Giữ cạnh phải thẻ, thả ${outside ? 'ngoài cột' : 'vào cạnh trái cột đích'}',
      (tester) async {
        (String, String, int)? dropped;
        await tester.pumpWidget(
          host(
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                column(),
                column(
                  id: 'two',
                  cards: const [],
                  onDrop: (card, id, index) => dropped = (card.id, id, index),
                ),
              ],
            ),
          ),
        );
        final source = tester.getRect(
          find.byKey(const ValueKey('draggable_a')),
        );
        final gesture = await tester.startGesture(
          Offset(source.right - 8, source.center.dy),
        );
        await tester.pump(const Duration(milliseconds: 160));
        final target = tester.getRect(find.byKey(const ValueKey('two')));
        await gesture.moveTo(target.topLeft + const Offset(36, 30));
        await tester.pump();
        await gesture.moveBy(const Offset(0, 4));
        await tester.pump();
        if (outside) {
          await gesture.moveTo(Offset(target.center.dx, 500));
          await tester.pump();
        }
        await gesture.up();
        await tester.pumpAndSettle();
        expect(dropped, outside ? isNull : ('a', 'two', 0));
      },
    );
  }

  testWidgets('RA-06M: Thay đổi khoảng đón không hủy phiên kéo đang diễn ra', (
    tester,
  ) async {
    var starts = 0;
    var ends = 0;
    await tester.pumpWidget(
      host(column(onStart: () => starts++, onEnd: () => ends++)),
    );
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('draggable_a'))),
    );
    await tester.pump(const Duration(milliseconds: 160));
    expect(starts, 1);
    drag.value = const CardDragInfo(
      draggingCard: cardA,
      hoveredColumnId: 'one',
      hoveredCardIndex: 1,
    );
    await tester.pump(const Duration(milliseconds: 110));
    expect(starts, 1);
    expect(ends, 0);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(ends, greaterThanOrEqualTo(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('RA-06M: Thả vào cột rỗng trả định danh cột và chỉ số 0', (
    tester,
  ) async {
    (String, String, int)? dropped;
    await tester.pumpWidget(
      host(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            column(),
            column(
              id: 'two',
              cards: const [],
              onDrop: (card, id, index) => dropped = (card.id, id, index),
            ),
          ],
        ),
      ),
    );
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('draggable_a'))),
    );
    await tester.pump(const Duration(milliseconds: 160));
    final target = find.byKey(const ValueKey('two'));
    await gesture.moveTo(tester.getTopLeft(target) + const Offset(120, 30));
    await tester.pump();
    await gesture.moveBy(const Offset(0, 4));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(dropped, ('a', 'two', 0));
  });

  testWidgets('RA-06M: Cuộn dọc khi kéo sát mép và giải phóng timer khi đóng', (
    tester,
  ) async {
    final cards = [
      for (var i = 0; i < 16; i++) cardA.copyWith(id: 'c$i', title: 'Thẻ $i'),
    ];
    await tester.pumpWidget(host(column(cards: cards)));
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable).first);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('draggable_c0'))),
    );
    await tester.pump(const Duration(milliseconds: 160));
    await gesture.moveTo(const Offset(120, 365));
    await tester.pump(const Duration(milliseconds: 80));
    expect(scroll.position.pixels, greaterThan(0));
    await gesture.up();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
  });
  testWidgets('U18: rê ở cột khác không dựng lại ô thẻ ngoài vùng kéo', (
    tester,
  ) async {
    final unrelatedCard = cardB.copyWith(id: 'unrelated', columnId: 'two');
    await tester.pumpWidget(
      host(
        Row(
          children: [
            column(),
            column(id: 'two', cards: [unrelatedCard]),
          ],
        ),
      ),
    );
    final unrelatedSlot = find.byKey(const ValueKey('slot_unrelated'));
    final original = tester.widget<KanbanCardSlot>(unrelatedSlot);
    drag.value = const CardDragInfo(
      draggingCard: cardA,
      hoveredColumnId: 'one',
      hoveredCardIndex: 1,
    );
    await tester.pump();
    expect(tester.widget<KanbanCardSlot>(unrelatedSlot), same(original));

    drag.value = const CardDragInfo(
      draggingCard: cardA,
      hoveredColumnId: 'two',
      hoveredCardIndex: 0,
    );
    await tester.pump();
    expect(tester.widget<KanbanCardSlot>(unrelatedSlot).gapOpen, isTrue);
    drag.value = const CardDragInfo(draggingCard: cardA);
    await tester.pumpAndSettle();
    expect(tester.widget<KanbanCardSlot>(unrelatedSlot).gapOpen, isFalse);
  });

  testWidgets('U18: cột 100 thẻ chỉ dựng vùng nhìn thấy khi rê', (
    tester,
  ) async {
    final cards = [
      for (var i = 0; i < 100; i++)
        cardA.copyWith(
          id: 'large-$i',
          title: 'Thẻ thử $i',
          position: i.toDouble(),
        ),
    ];
    var starts = 0;
    var ends = 0;
    await tester.pumpWidget(
      host(column(cards: cards, onStart: () => starts++, onEnd: () => ends++)),
    );
    expect(find.byType(KanbanCardSlot).evaluate().length, lessThan(30));
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('draggable_large-0'))),
    );
    await tester.pump(const Duration(milliseconds: 160));
    drag.value = CardDragInfo(
      draggingCard: cards.first,
      hoveredColumnId: 'one',
      hoveredCardIndex: 2,
    );
    await tester.pump(const Duration(milliseconds: 110));
    expect(find.byType(KanbanCardSlot).evaluate().length, lessThan(30));
    expect(starts, 1);
    expect(ends, 0);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('U18: kéo sang giữa cột dài đã cuộn giữ đúng chỉ số thả', (
    tester,
  ) async {
    final targetCards = [
      for (var i = 0; i < 100; i++)
        cardA.copyWith(
          id: 'target-$i',
          columnId: 'two',
          title: 'Thẻ đích $i',
          position: i.toDouble(),
        ),
    ];
    int? dropIndex;
    await tester.pumpWidget(
      host(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            column(),
            column(
              id: 'two',
              cards: targetCards,
              onDrop: (_, _, index) => dropIndex = index,
            ),
          ],
        ),
      ),
    );
    final viewport = find
        .descendant(
          of: find.byKey(const ValueKey('two')),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.drag(viewport, const Offset(0, -1600));
    await tester.pumpAndSettle();
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('draggable_a'))),
    );
    await tester.pump(const Duration(milliseconds: 160));
    await gesture.moveTo(tester.getCenter(viewport));
    await tester.pump(const Duration(milliseconds: 110));
    await gesture.moveBy(const Offset(0, 4));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(dropIndex, allOf(isNotNull, greaterThan(0), lessThan(90)));
    expect(tester.takeException(), isNull);
  });
  testWidgets('U18: cuộn ngang chỉ nhận tọa độ con trỏ từ thẻ nguồn', (
    tester,
  ) async {
    final horizontalPositions = <Offset>[];
    await tester.pumpWidget(
      host(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            column(onMove: horizontalPositions.add),
            column(id: 'two', cards: const [], onMove: horizontalPositions.add),
          ],
        ),
      ),
    );
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('draggable_a'))),
    );
    await tester.pump(const Duration(milliseconds: 160));
    horizontalPositions.clear();
    final pointer =
        tester.getTopLeft(find.byKey(const ValueKey('two'))) +
        const Offset(120, 30);
    await gesture.moveTo(pointer);
    await tester.pump();
    expect(horizontalPositions, [pointer]);
    await gesture.cancel();
    await tester.pumpAndSettle();
  });

  testWidgets('U18: tự cuộn ra khỏi thẻ nguồn vẫn nhận tọa độ rê', (
    tester,
  ) async {
    final cards = [
      for (var i = 0; i < 100; i++)
        cardA.copyWith(id: 'keep-$i', title: 'Thẻ $i', position: i.toDouble()),
    ];
    var updates = 0;
    await tester.pumpWidget(
      host(column(cards: cards, onMove: (_) => updates++)),
    );
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('draggable_keep-0'))),
    );
    await tester.pump(const Duration(milliseconds: 160));
    await tester.pump();
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable).first);
    scroll.position.jumpTo(1600);
    await tester.pump();
    final before = updates;
    await gesture.moveBy(const Offset(0, 10));
    await tester.pump();
    expect(updates, greaterThan(before));
    await gesture.up();
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board_member.dart';
import 'package:taks_management_kanban/features/board/domain/entities/card_assignee.dart';
import 'package:taks_management_kanban/features/board/domain/entities/kanban_card.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/board_detail_header.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/card_item_widget.dart';

void main() {
  const sampleCardWithCover = KanbanCard(
    id: 'card-1',
    columnId: 'col-1',
    boardId: 'board-1',
    title: 'Nhiệm vụ có ảnh bìa',
    position: 1000.0,
    coverUrl: 'https://example.com/covers/card_cover.jpg',
  );

  const sampleCardWithoutCover = KanbanCard(
    id: 'card-2',
    columnId: 'col-1',
    boardId: 'board-1',
    title: 'Nhiệm vụ không có ảnh bìa',
    position: 2000.0,
    coverUrl: null,
  );

  const sampleCardWithEmptyCover = KanbanCard(
    id: 'card-3',
    columnId: 'col-1',
    boardId: 'board-1',
    title: 'Nhiệm vụ ảnh bìa rỗng',
    position: 3000.0,
    coverUrl: '',
  );

  testWidgets('Avatar trong header và trên thẻ cách nhau 2 dp', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          appBar: const BoardDetailHeader(
            title: 'Bảng thử',
            headerColor: Colors.white,
            members: [
              BoardMember(
                id: 'm1',
                boardId: 'board-1',
                userId: 'a',
                fullName: 'An',
              ),
              BoardMember(
                id: 'm2',
                boardId: 'board-1',
                userId: 'b',
                fullName: 'Bình',
              ),
            ],
            activeFilterCount: 0,
            onMembers: null,
            onLabels: null,
            onFilter: null,
          ),
          body: CardItemWidget(
            card: sampleCardWithoutCover.copyWith(
              assignees: const [
                CardAssignee(id: 'c', name: 'Chi'),
                CardAssignee(id: 'd', name: 'Dung'),
              ],
            ),
          ),
        ),
      ),
    );

    Rect avatar(String initials) => tester.getRect(
      find.ancestor(
        of: find.text(initials),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Container &&
              widget.decoration is BoxDecoration &&
              (widget.decoration! as BoxDecoration).shape == BoxShape.circle,
        ),
      ),
    );

    expect(avatar('B').left - avatar('A').right, closeTo(2, 0.01));
    expect(avatar('D').left - avatar('C').right, closeTo(2, 0.01));
  });

  group('CardItemWidget Cover Image Thumbnail Tests', () {
    testWidgets(
      '1. Render thumbnail ảnh bìa trên đỉnh thẻ khi card.coverUrl hợp lệ',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: Align(
                child: SizedBox(
                  width: 300,
                  child: CardItemWidget(card: sampleCardWithCover),
                ),
              ),
            ),
          ),
        );

        // Xác minh tiêu đề thẻ hiển thị
        expect(find.text('Nhiệm vụ có ảnh bìa'), findsOneWidget);

        // Xác minh widget Image được tạo và chứa đúng URL ảnh bìa
        final image = tester.widget<Image>(find.byType(Image));
        expect(image.image, isA<ResizeImage>());
        final thumbnail = image.image as ResizeImage;
        expect(
          thumbnail.width,
          (tester.getSize(find.byType(Image)).width *
                  tester.view.devicePixelRatio)
              .ceil(),
        );
        expect(thumbnail.allowUpscaling, isFalse);
        expect(
          (thumbnail.imageProvider as NetworkImage).url,
          sampleCardWithCover.coverUrl,
        );
        final reveal = tester.widget<AnimatedOpacity>(
          find.descendant(
            of: find.byType(Image),
            matching: find.byType(AnimatedOpacity),
          ),
        );
        expect(reveal.opacity, 0);
        expect(reveal.duration, const Duration(milliseconds: 120));

        // Xác minh bo góc đỉnh thẻ ClipRRect
        final clipRRectFinder = find.byType(ClipRRect);
        expect(clipRRectFinder, findsWidgets);
      },
    );

    testWidgets('2. Không render thumbnail ảnh bìa khi card.coverUrl là null', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: CardItemWidget(card: sampleCardWithoutCover)),
        ),
      );

      // Xác minh tiêu đề thẻ hiển thị
      expect(find.text('Nhiệm vụ không có ảnh bìa'), findsOneWidget);

      // Xác minh không có NetworkImage nào được render cho ảnh bìa
      final imageFinder = find.byWidgetPredicate(
        (widget) => widget is Image && widget.image is NetworkImage,
      );
      expect(imageFinder, findsNothing);
    });

    testWidgets(
      '3. Không render thumbnail ảnh bìa khi card.coverUrl là chuỗi rỗng',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: CardItemWidget(card: sampleCardWithEmptyCover),
            ),
          ),
        );

        expect(find.text('Nhiệm vụ ảnh bìa rỗng'), findsOneWidget);

        final imageFinder = find.byWidgetPredicate(
          (widget) => widget is Image && widget.image is NetworkImage,
        );
        expect(imageFinder, findsNothing);
      },
    );

    testWidgets('4. Kích hoạt sự kiện onTap khi nhấn vào thẻ công việc', (
      WidgetTester tester,
    ) async {
      bool tapped = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CardItemWidget(
              card: sampleCardWithCover,
              onTap: () {
                tapped = true;
              },
            ),
          ),
        ),
      );

      await tester.tap(find.text('Nhiệm vụ có ảnh bìa'));
      await tester.pump();

      expect(tapped, isTrue);
    });
  });
}

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Nhóm sliver hiển thị nội dung trong vùng cuộn', (tester) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: CustomScrollView(
          slivers: [
            SliverMainAxisGroup(
              slivers: [SliverToBoxAdapter(child: Text('Thảo luận'))],
            ),
          ],
        ),
      ),
    );

    expect(find.byType(SliverMainAxisGroup), findsOneWidget);
    expect(find.text('Thảo luận'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

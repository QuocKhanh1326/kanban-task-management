import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taks_management_kanban/core/widgets/kanban_logo.dart';
import 'package:taks_management_kanban/features/splash/presentation/screens/splash_screen.dart';

void main() {
  testWidgets('Chữ K đen ở Sáng, trắng ở Tối trong logo và Splash', (
    tester,
  ) async {
    for (final splash in [false, true]) {
      KanbanLogoPainter? previous;
      for (final brightness in [Brightness.dark, Brightness.light]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(brightness: brightness),
            home: splash
                ? SplashScreen(
                    key: ValueKey(brightness),
                    waitUntilReady: () async {},
                    destinationBuilder: (_) => const SizedBox(),
                  )
                : const KanbanLogo(),
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));
        if (splash) await tester.pump(const Duration(milliseconds: 3300));
        final painter = tester
            .widgetList<CustomPaint>(find.byType(CustomPaint))
            .map((widget) => widget.painter)
            .whereType<KanbanLogoPainter>()
            .single;
        final color = await tester.runAsync(() async {
          final recorder = ui.PictureRecorder();
          painter.paint(Canvas(recorder), const Size(320, 360));
          final picture = recorder.endRecording();
          final image = await picture.toImage(320, 360);
          final data = (await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!;
          // Điểm bên trong nét dọc K, nằm ngoài dải xanh và các cạnh khử răng cưa.
          final offset = (70 * 320 + 70) * 4;
          final color = Color.fromARGB(
            data.getUint8(offset + 3),
            data.getUint8(offset),
            data.getUint8(offset + 1),
            data.getUint8(offset + 2),
          );
          image.dispose();
          picture.dispose();
          return color;
        });
        expect(color!.a, 1);
        expect(
          color.computeLuminance(),
          brightness == Brightness.light ? lessThan(0.05) : greaterThan(0.8),
          reason: 'Splash=$splash, $brightness',
        );
        if (!splash && previous != null) {
          expect(painter.shouldRepaint(previous), isTrue);
        }
        previous = painter;
      }
    }
    await tester.pumpWidget(const SizedBox());
  });

  group('KanbanLogo Widget & Painter Tests', () {
    testWidgets(
      'TC_LOGO_001: Khởi tạo KanbanLogo với kích thước tùy biến thành công',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: Center(child: KanbanLogo(size: 80, showGlow: true)),
            ),
          ),
        );

        final logoFinder = find.byType(KanbanLogo);
        expect(logoFinder, findsOneWidget);

        final customPaintFinder = find.descendant(
          of: logoFinder,
          matching: find.byType(CustomPaint),
        );
        expect(customPaintFinder, findsOneWidget);

        final customPaint = tester.widget<CustomPaint>(customPaintFinder);
        expect(customPaint.painter, isA<KanbanLogoPainter>());
      },
    );

    testWidgets(
      'TC_LOGO_002: Kiểm tra shouldRepaint của KanbanLogoPainter phản ứng khi thay đổi thuộc tính',
      (tester) async {
        final painter1 = KanbanLogoPainter(progress: 0.5);
        final painter2 = KanbanLogoPainter(progress: 0.8);
        final painter3 = KanbanLogoPainter(progress: 0.5);

        expect(painter1.shouldRepaint(painter2), isTrue);
        expect(painter1.shouldRepaint(painter3), isFalse);
      },
    );

    testWidgets(
      'TC_LOGO_003: Render hoàn tất ở các tiến độ vẽ laser khác nhau mà không phát sinh lỗi',
      (tester) async {
        for (final p in [0.0, 0.25, 0.5, 0.75, 1.0]) {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: Center(
                  child: SizedBox(
                    width: 90,
                    height: 90,
                    child: CustomPaint(
                      key: ValueKey('progress_$p'),
                      painter: KanbanLogoPainter(progress: p),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          expect(find.byKey(ValueKey('progress_$p')), findsOneWidget);
        }
      },
    );

    testWidgets(
      'TC_LOGO_004: Kiểm tra các đường Path hình học chuẩn xác từ KanbanLogoPaths',
      (tester) async {
        final whitePath = KanbanLogoPaths.getWhitePath();
        final bluePath = KanbanLogoPaths.getBluePath();
        final detailPath = KanbanLogoPaths.getDetailPath();

        expect(whitePath.getBounds().isEmpty, isFalse);
        expect(bluePath.getBounds().isEmpty, isFalse);
        expect(detailPath.getBounds().isEmpty, isFalse);
      },
    );
  });
}

import 'dart:io';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/label_bloc.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/label_event.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/label_state.dart';
import 'package:taks_management_kanban/features/board/domain/entities/kanban_card.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board_label.dart';
import 'package:taks_management_kanban/features/board/presentation/screens/label_management_screen.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/label_form_dialog.dart';

class MockLabelBloc extends MockBloc<LabelEvent, LabelState>
    implements LabelBloc {}

const label = BoardLabel(
  id: 'a',
  boardId: 'b',
  name: 'Nhãn cũ',
  colorHex: '#2563eb',
);

Future<void> openForm(WidgetTester tester, LabelFormDialog form) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) {
            return TextButton(
              onPressed: () =>
                  showDialog(context: context, builder: (_) => form),
              child: const Text('Mở'),
            );
          },
        ),
      ),
    ),
  );
  await tester.tap(find.text('Mở'));
  await tester.pumpAndSettle();
}

TextEditingController formController(WidgetTester tester) => tester
    .widget<TextField>(
      find.descendant(
        of: find.byType(LabelFormDialog),
        matching: find.byType(TextField),
      ),
    )
    .controller!;

void main() {
  setUpAll(() => registerFallbackValue(const LabelsRequested(boardId: 'b')));
  testWidgets(
    'RA-05I: Tạo chọn màu chưa dùng, chặn màu trùng và giải phóng controller',
    (tester) async {
      String? savedName, savedColor;
      await openForm(
        tester,
        LabelFormDialog(
          labels: const [label],
          initialName: 'Từ tìm kiếm',
          onSave: (name, color) {
            savedName = name;
            savedColor = color;
          },
        ),
      );
      final controller = formController(tester);
      expect(controller.text, 'Từ tìm kiếm');
      await tester.tap(find.byTooltip('Màu này đã có trong bảng'));
      await tester.pump();
      expect(
        find.descendant(
          of: find.byType(LabelFormDialog),
          matching: find.text(
            'Màu này đã tồn tại trong bảng. Vui lòng chọn màu khác!',
          ),
        ),
        findsOneWidget,
      );
      expect(find.byType(SnackBar), findsNothing);
      await tester.enterText(find.byType(TextField), '  Nhãn mới  ');
      await tester.tap(find.text('Lưu nhãn'));
      await tester.pumpAndSettle();
      expect(savedName, 'Nhãn mới');
      expect(savedColor, '#0D9488');
      expect(find.byType(LabelFormDialog), findsNothing);
      expect(() => controller.addListener(() {}), throwsFlutterError);
    },
  );

  testWidgets('RA-05I: Dùng hết màu không lưu được nhãn trùng', (tester) async {
    var saves = 0;
    await openForm(
      tester,
      LabelFormDialog(
        labels: [
          for (var i = 0; i < kLabelPalette.length; i++)
            BoardLabel(
              id: '$i',
              boardId: 'b',
              name: '',
              colorHex: kLabelPalette[i]['hex']!.toLowerCase(),
            ),
        ],
        initialName: '',
        onSave: (_, _) => saves++,
      ),
    );
    await tester.tap(find.text('Lưu nhãn'));
    await tester.pump();
    expect(saves, 0);
    expect(find.byType(LabelFormDialog), findsOneWidget);
    expect(
      find.text('Màu này đã tồn tại trong bảng. Vui lòng chọn màu khác!'),
      findsOneWidget,
    );
    final controller = formController(tester);
    await tester.tap(find.byTooltip('Đóng'));
    await tester.pumpAndSettle();
    expect(() => controller.addListener(() {}), throwsFlutterError);
  });

  testWidgets('RA-05I: Hủy xóa giữ bản nháp, xác nhận xóa đóng cả hai dialog', (
    tester,
  ) async {
    var deletes = 0;
    await openForm(
      tester,
      LabelFormDialog(
        labels: const [label],
        initialName: 'Bỏ qua',
        labelToEdit: label,
        onSave: (_, _) {},
        onDelete: () => deletes++,
      ),
    );
    expect(formController(tester).text, 'Nhãn cũ');
    final controller = formController(tester);
    await tester.enterText(find.byType(TextField), 'Bản nháp');
    await tester.tap(find.text('Xóa'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Nhãn cũ'), findsOneWidget);
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();
    expect(deletes, 0);
    expect(controller.text, 'Bản nháp');
    await tester.tap(find.text('Xóa'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xóa nhãn'));
    await tester.pumpAndSettle();
    expect(deletes, 1);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Mở'), findsOneWidget);
    expect(() => controller.addListener(() {}), throwsFlutterError);
  });

  testWidgets('RA-05I: Sửa giữ màu hiện tại, cho phép tên rỗng', (
    tester,
  ) async {
    String? savedName, savedColor;
    await openForm(
      tester,
      LabelFormDialog(
        labels: const [label],
        initialName: '',
        labelToEdit: label,
        onSave: (name, color) {
          savedName = name;
          savedColor = color;
        },
        onDelete: () {},
      ),
    );
    expect(find.text('Đã dùng 0/${kLabelPalette.length} màu'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '   ');
    await tester.tap(find.text('Lưu'));
    await tester.pumpAndSettle();
    expect(savedName, '');
    expect(savedColor, '#2563eb');
  });

  testWidgets(
    'RA-05I: Màn hình gửi đúng sự kiện và cập nhật nhãn đã gán khi sửa/xóa',
    (tester) async {
      final bloc = MockLabelBloc();
      when(() => bloc.close()).thenAnswer((_) async {});
      whenListen(
        bloc,
        const Stream<LabelState>.empty(),
        initialState: const LabelLoaded(labels: [label]),
      );
      addTearDown(bloc.close);
      List<BoardLabel>? assigned;
      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider<LabelBloc>.value(
            value: bloc,
            child: LabelManagementScreen(
              boardId: 'b',
              card: KanbanCard(
                id: 'card',
                columnId: 'column',
                boardId: 'b',
                title: 'Thẻ',
                position: 1,
                labels: [label],
              ),
              onCardLabelsChanged: (labels) => assigned = labels,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.edit_square));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(LabelFormDialog),
          matching: find.byType(TextField),
        ),
        ' Đã sửa ',
      );
      await tester.tap(find.text('Lưu'));
      await tester.pumpAndSettle();
      final update =
          verify(() => bloc.add(captureAny(that: isA<LabelUpdateSubmitted>())))
                  .captured
                  .single
              as LabelUpdateSubmitted;
      expect(
        [update.boardId, update.labelId, update.name, update.colorHex],
        ['b', 'a', 'Đã sửa', '#2563eb'],
      );
      expect(assigned!.single.name, 'Đã sửa');
      await tester.tap(find.byIcon(Icons.edit_square));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xóa'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xóa nhãn'));
      await tester.pumpAndSettle();
      final deletion =
          verify(() => bloc.add(captureAny(that: isA<LabelDeleteSubmitted>())))
                  .captured
                  .single
              as LabelDeleteSubmitted;
      expect([deletion.boardId, deletion.labelId], ['b', 'a']);
      expect(assigned, isEmpty);
    },
  );

  test('RA-05I: Form nhãn sở hữu controller và không gửi sự kiện BLoC', () {
    final form = File(
      'lib/features/board/presentation/widgets/label_form_dialog.dart',
    );
    expect(form.existsSync(), isTrue);
    final source = form.readAsStringSync();
    expect(source, contains('_nameController.dispose()'));
    expect(source, isNot(contains('_labelBloc')));
    expect(source, isNot(contains('Repository')));
    final screen = File(
      'lib/features/board/presentation/screens/label_management_screen.dart',
    ).readAsStringSync();
    expect(screen, contains('LabelFormDialog('));
    expect(screen, isNot(contains('AlertDialog(')));
  });
}

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taks_management_kanban/core/theme/app_theme.dart';
import 'package:taks_management_kanban/app/navigation/app_navigation.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_event.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_state.dart';
import 'package:taks_management_kanban/features/auth/presentation/screens/login_screen.dart';
import 'package:taks_management_kanban/features/auth/presentation/screens/signup_screen.dart';
import 'package:taks_management_kanban/features/auth/presentation/screens/forgot_password_screen.dart';
import 'package:taks_management_kanban/features/auth/presentation/screens/reset_password_screen.dart';
import 'package:taks_management_kanban/features/auth/presentation/widgets/auth_social_button.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/label_state.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board_column.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board_label.dart';
import 'package:taks_management_kanban/features/board/domain/entities/card_filter_criteria.dart';
import 'package:taks_management_kanban/features/board/domain/entities/kanban_card.dart';
import 'package:taks_management_kanban/features/board/presentation/screens/create_board_screen.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/board_detail_header.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/card_item_widget.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/card_editor.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/card_dates_section.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/card_description_section.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/card_comment_content.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/filter_search_modal.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/kanban_column_feedback.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/kanban_column_header.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/kanban_add_column_target.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/filter_assignee_picker.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/label_list_content.dart';
import 'package:taks_management_kanban/features/attachment/domain/entities/attachment.dart';
import 'package:taks_management_kanban/features/attachment/presentation/widgets/attachment_document_row.dart';
import 'package:taks_management_kanban/features/attachment/presentation/widgets/attachment_image_tile.dart';
import 'package:taks_management_kanban/features/attachment/presentation/widgets/attachment_delete_dialog.dart';
import 'package:taks_management_kanban/features/splash/presentation/screens/splash_screen.dart';

class _Auth extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

Color _textColor(WidgetTester tester, String label) {
  final findLabel = find.text(label);
  return DefaultTextStyle.of(tester.element(findLabel)).style
      .merge(tester.widget<Text>(findLabel).style)
      .color!;
}

double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return x > y ? (x + .05) / (y + .05) : (y + .05) / (x + .05);
}

Color? _surface(WidgetTester tester, Type owner) => tester
    .widgetList<Container>(
      find.descendant(of: find.byType(owner), matching: find.byType(Container)),
    )
    .map((widget) => widget.decoration)
    .whereType<BoxDecoration>()
    .first
    .color;

Future<ValueNotifier<ThemeData>> _mount(
  WidgetTester tester,
  ThemeData theme,
  Widget home, {
  bool messenger = false,
}) async {
  await tester.binding.setSurfaceSize(const Size(430, 1100));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final current = ValueNotifier(theme);
  addTearDown(current.dispose);
  await tester.pumpWidget(
    ValueListenableBuilder<ThemeData>(
      valueListenable: current,
      builder: (_, value, _) => MaterialApp(
        theme: value,
        home: home,
        scaffoldMessengerKey: messenger ? appScaffoldMessengerKey : null,
      ),
    ),
  );
  await tester.pump();
  return current;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final dark in [false, true]) {
    final name = dark ? 'Tối' : 'Sáng';
    final theme = dark ? AppTheme.darkTheme : AppTheme.lightTheme;
    final scheme = theme.colorScheme;
    for (final screen in <Widget>[
      const LoginScreen(),
      const SignupScreen(),
      const ForgotPasswordScreen(),
      const ResetPasswordScreen(),
    ]) {
      testWidgets(
        '$name: ${screen.runtimeType} kế thừa màu và giữ dữ liệu nhập',
        (tester) async {
          final auth = _Auth();
          whenListen(
            auth,
            const Stream<AuthState>.empty(),
            initialState: const AuthUnauthenticated(),
          );
          final current = await _mount(
            tester,
            theme,
            BlocProvider<AuthBloc>.value(value: auth, child: screen),
          );
          expect(
            tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
            theme.scaffoldBackgroundColor,
          );
          final field = find.byType(TextFormField).first;
          if (screen is SignupScreen) {
            await tester.tap(find.byType(Checkbox));
            await tester.pump();
            expect(
              tester.widget<Checkbox>(find.byType(Checkbox)).checkColor,
              scheme.onPrimary,
            );
          }
          for (final gradient
              in tester
                  .widgetList<Container>(find.byType(Container))
                  .map((c) => c.decoration)
                  .whereType<BoxDecoration>()
                  .map((d) => d.gradient)
                  .whereType<LinearGradient>()) {
            for (final stop in gradient.colors) {
              expect(_contrast(Colors.white, stop), greaterThanOrEqualTo(4.5));
            }
          }
          await tester.enterText(field, 'Nội dung kiểm chứng');
          current.value = dark ? AppTheme.lightTheme : AppTheme.darkTheme;
          await tester.pumpAndSettle();
          expect(find.text('Nội dung kiểm chứng'), findsOneWidget);
          expect(
            tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
            current.value.scaffoldBackgroundColor,
          );
          expect(
            tester
                .widget<TextField>(
                  find.descendant(of: field, matching: find.byType(TextField)),
                )
                .style!
                .color,
            current.value.colorScheme.onSurface,
          );
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets('$name: Tạo bảng đổi màu nhưng giữ tên và gradient được chọn', (
      tester,
    ) async {
      final current = await _mount(tester, theme, const CreateBoardScreen());
      expect(
        tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
        theme.scaffoldBackgroundColor,
      );
      await tester.enterText(
        find.byType(TextFormField).first,
        'Bảng kiểm chứng',
      );
      final gradients = tester
          .widgetList<Container>(find.byType(Container))
          .map((c) => c.decoration)
          .whereType<BoxDecoration>()
          .where((d) => d.gradient != null)
          .map((d) => d.gradient)
          .toList();
      expect(gradients, isNotEmpty);
      current.value = dark ? AppTheme.lightTheme : AppTheme.darkTheme;
      await tester.pumpAndSettle();
      expect(find.text('Bảng kiểm chứng'), findsOneWidget);
      expect(
        tester
            .widgetList<Container>(find.byType(Container))
            .map((c) => c.decoration)
            .whereType<BoxDecoration>()
            .where((d) => d.gradient != null)
            .map((d) => d.gradient)
            .toList(),
        gradients,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('$name: Tiến độ đăng nhập mạng xã hội đọc rõ trên bề mặt', (
      tester,
    ) async {
      await _mount(
        tester,
        theme,
        Scaffold(
          body: AuthSocialButton(
            label: 'Google',
            icon: const SizedBox(),
            onPressed: null,
            showProgress: true,
          ),
        ),
      );
      expect(
        tester
            .widget<CircularProgressIndicator>(
              find.byType(CircularProgressIndicator),
            )
            .valueColor!
            .value,
        scheme.primary,
      );
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets(
      '$name: Thẻ Kanban và phản hồi kéo cột dùng bề mặt theo chủ đề',
      (tester) async {
        await _mount(
          tester,
          theme,
          const Scaffold(
            body: Column(
              children: [
                KanbanColumnFeedback(
                  column: BoardColumn(
                    id: 'col',
                    boardId: 'b',
                    title: 'Cột kiểm chứng',
                    position: 1,
                  ),
                  cards: [],
                ),
                CardItemWidget(
                  card: KanbanCard(
                    id: 'c',
                    boardId: 'b',
                    columnId: 'col',
                    title: 'Thẻ kiểm chứng',
                    position: 1,
                  ),
                ),
              ],
            ),
          ),
        );
        expect(_surface(tester, KanbanColumnFeedback), scheme.surface);
        expect(_surface(tester, CardItemWidget), scheme.surface);
        expect(_textColor(tester, 'Thẻ kiểm chứng'), scheme.onSurface);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('$name: Menu cột đang mở đổi màu và vẫn đổi tên được', (
      tester,
    ) async {
      final current = await _mount(
        tester,
        theme,
        Scaffold(
          body: KanbanColumnHeader(
            title: 'Cột kiểm chứng',
            cardCount: 0,
            onRename: (_) {},
            onCreateCard: () {},
            onDelete: () {},
          ),
        ),
      );
      expect(_surface(tester, KanbanColumnHeader), scheme.surface);
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      expect(_textColor(tester, 'Xóa cột'), scheme.error);
      current.value = dark ? AppTheme.lightTheme : AppTheme.darkTheme;
      await tester.pumpAndSettle();
      expect(_textColor(tester, 'Xóa cột'), current.value.colorScheme.error);
      await tester.tap(find.text('Đổi tên cột'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      expect(find.text('Cột kiểm chứng'), findsOneWidget);
    });

    testWidgets('$name: Thêm cột đọc rõ trên bảng màu sáng', (tester) async {
      await _mount(
        tester,
        theme,
        Scaffold(
          backgroundColor: const Color(0xFFFDE047),
          body: KanbanAddColumnTarget(
            onMove: (_) {},
            onAcceptWithDetails: (_) {},
            onPressed: () {},
          ),
        ),
      );
      final button = tester.widget<OutlinedButton>(find.byType(OutlinedButton));
      expect(button.style!.backgroundColor!.resolve({}), scheme.surface);
      expect(
        _contrast(button.style!.foregroundColor!.resolve({})!, scheme.surface),
        greaterThanOrEqualTo(4.5),
      );
    });

    testWidgets('$name: Tìm người phụ trách dùng nền nhập và chữ đúng chủ đề', (
      tester,
    ) async {
      await _mount(
        tester,
        theme,
        const Scaffold(
          body: FilterAssigneePicker(allMembers: [], initialSelectedIds: {}),
        ),
      );
      final input = tester.widget<TextField>(find.byType(TextField));
      expect(input.decoration!.fillColor, scheme.surface);
      expect(input.style!.color, scheme.onSurface);
    });

    for (final color in [
      Colors.white,
      const Color(0xFFFDE047),
      const Color(0xFF132B5F),
    ]) {
      testWidgets(
        '$name: Header giữ màu bảng $color và chọn chữ/thanh trạng thái rõ',
        (tester) async {
          await _mount(
            tester,
            theme,
            Scaffold(
              appBar: BoardDetailHeader(
                title: 'Bảng kiểm chứng',
                headerColor: color,
                members: const [],
                activeFilterCount: 0,
                onMembers: () {},
                onLabels: () {},
                onFilter: () {},
              ),
            ),
          );
          expect(_surface(tester, BoardDetailHeader), color);
          final foreground = _textColor(tester, 'Bảng kiểm chứng');
          expect(_contrast(foreground, color), greaterThanOrEqualTo(4.5));
          final overlay = tester
              .widget<AnnotatedRegion<SystemUiOverlayStyle>>(
                find.byType(AnnotatedRegion<SystemUiOverlayStyle>).last,
              )
              .value;
          expect(
            overlay.statusBarIconBrightness,
            foreground.computeLuminance() > .5
                ? Brightness.light
                : Brightness.dark,
          );
          expect(
            overlay.systemNavigationBarColor,
            theme.scaffoldBackgroundColor,
          );
          expect(
            overlay.systemNavigationBarIconBrightness,
            dark ? Brightness.light : Brightness.dark,
          );
        },
      );
    }

    testWidgets('$name: Bộ lọc không ép sáng và giữ bản nháp khi đổi theme', (
      tester,
    ) async {
      final current = await _mount(
        tester,
        theme,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => FilterSearchModal.show(
                context: context,
                initialCriteria: const CardFilterCriteria(),
                members: const [],
              ),
              child: const Text('Mở bộ lọc'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Mở bộ lọc'));
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.text('Lọc & tìm kiếm công việc')))
            .brightness,
        theme.brightness,
      );
      await tester.enterText(find.byType(TextField).first, 'Bản nháp bộ lọc');
      current.value = dark ? AppTheme.lightTheme : AppTheme.darkTheme;
      await tester.pumpAndSettle();
      expect(find.text('Bản nháp bộ lọc'), findsOneWidget);
      expect(
        _textColor(tester, 'Lọc & tìm kiếm công việc'),
        current.value.colorScheme.onSurface,
      );
    });

    testWidgets(
      '$name: Nhãn giữ màu dữ liệu, chữ trên nhãn sáng đủ tương phản',
      (tester) async {
        final controller = TextEditingController();
        addTearDown(controller.dispose);
        await _mount(
          tester,
          theme,
          Scaffold(
            body: LabelListContent(
              state: const LabelLoaded(
                labels: [
                  BoardLabel(
                    id: 'l',
                    boardId: 'b',
                    name: 'Nhãn vàng',
                    colorHex: '#FDE047',
                  ),
                ],
              ),
              query: '',
              isCard: true,
              assignedIds: const ['l'],
              searchController: controller,
              onSearchChanged: (_) {},
              onToggle: (_) {},
              onEdit: (_) {},
            ),
          ),
        );
        expect(
          tester.widget<TextField>(find.byType(TextField)).style!.color,
          scheme.onSurface,
        );
        expect(
          _contrast(_textColor(tester, 'Nhãn vàng'), const Color(0xFFFDE047)),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          tester
              .widgetList<Container>(find.byType(Container))
              .map((c) => c.decoration)
              .whereType<BoxDecoration>()
              .any((d) => d.color == const Color(0xFFFDE047)),
          isTrue,
        );
      },
    );

    testWidgets('$name: Tệp và xác nhận xóa kế thừa chủ đề', (tester) async {
      final item = Attachment(
        id: 'a',
        cardId: 'c',
        uploadedBy: 'u',
        fileName: 'Kiểm chứng.pdf',
        fileUrl: 'không-tải-mạng',
        fileType: 'application/pdf',
        fileSize: 100,
        createdAt: DateTime.now(),
      );
      await _mount(
        tester,
        theme,
        Scaffold(
          body: Column(
            children: [
              AttachmentDocumentRow(
                item: item,
                onDownload: () {},
                onDelete: () {},
              ),
              AttachmentImageTile(
                item: item.copyWith(
                  fileName: 'Ảnh kiểm chứng.png',
                  fileType: 'image/png',
                ),
                width: 150,
                thumbnail: const ColoredBox(color: Color(0xFF123456)),
                onOpen: () {},
                onCover: () {},
                onDownload: () {},
                onDelete: () {},
              ),
              AttachmentDeleteDialog(fileName: item.fileName, onConfirm: () {}),
            ],
          ),
        ),
      );
      expect(_surface(tester, AttachmentDocumentRow), scheme.surface);
      expect(
        _surface(tester, AttachmentImageTile),
        scheme.surfaceContainerHigh,
      );
      expect(_textColor(tester, item.fileName), scheme.onSurface);
      expect(
        tester.widget<AlertDialog>(find.byType(AlertDialog)).backgroundColor,
        scheme.surface,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('$name: Mô tả, bình luận và hạn quá hạn có màu theo ngữ cảnh', (
      tester,
    ) async {
      final controller = TextEditingController(text: 'Bản nháp mô tả');
      final focus = FocusNode();
      addTearDown(controller.dispose);
      addTearDown(focus.dispose);
      final due = DateTime.now().subtract(const Duration(days: 2));
      await _mount(
        tester,
        theme,
        Scaffold(
          body: Column(
            children: [
              CardDescriptionSection(
                controller: controller,
                focusNode: focus,
                isEditing: true,
              ),
              const CardCommentContent(text: 'Nội dung bình luận', members: []),
              CardDatesSection(
                startDate: null,
                dueDate: due,
                isCompleted: false,
                onPickStartDate: () {},
                onClearStartDate: () {},
                onPickDueDate: () {},
                onClearDueDate: () {},
              ),
            ],
          ),
        ),
      );
      expect(
        tester.widget<TextField>(find.byType(TextField)).style!.color,
        scheme.onSurface,
      );
      expect(_textColor(tester, 'Nội dung bình luận'), scheme.onSurface);
      final date =
          '${due.day.toString().padLeft(2, '0')}/${due.month.toString().padLeft(2, '0')}/${due.year}';
      expect(_textColor(tester, date), scheme.error);
    });

    testWidgets(
      '$name: Thông báo đồng bộ theo theme và giữ hành động thử lại',
      (tester) async {
        final current = await _mount(
          tester,
          theme,
          const Scaffold(body: SizedBox()),
          messenger: true,
        );
        var retried = false;
        showSyncFailure('Lỗi đồng bộ kiểm chứng', () => retried = true);
        await tester.pumpAndSettle();
        final material = find
            .descendant(
              of: find.byType(SnackBar),
              matching: find.byType(Material),
            )
            .first;
        expect(tester.widget<Material>(material).color, scheme.inverseSurface);
        expect(
          _textColor(tester, 'Lỗi đồng bộ kiểm chứng'),
          scheme.onInverseSurface,
        );
        current.value = dark ? AppTheme.lightTheme : AppTheme.darkTheme;
        await tester.pumpAndSettle();
        expect(
          tester.widget<Material>(material).color,
          current.value.colorScheme.inverseSurface,
        );
        expect(
          _textColor(tester, 'Lỗi đồng bộ kiểm chứng'),
          current.value.colorScheme.onInverseSurface,
        );
        await tester.tap(find.text('Thử lại'));
        expect(retried, isTrue);
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets('$name: Sheet người phụ trách đang mở đổi cả nền và chữ', (
      tester,
    ) async {
      final current = await _mount(
        tester,
        theme,
        Scaffold(
          body: SingleChildScrollView(
            child: CardEditor(
              card: const KanbanCard(
                id: 'c',
                columnId: 'col',
                boardId: 'b',
                title: 'Thẻ thử',
                position: 0,
              ),
              members: const [],
              onChanged: (_) {},
              onDescriptionEditingChanged: (_) {},
              onActivityChanged: () {},
            ),
          ),
        ),
      );
      await tester.tap(find.byIcon(Icons.person_add_alt_1_outlined));
      await tester.pumpAndSettle();
      current.value = dark ? AppTheme.lightTheme : AppTheme.darkTheme;
      await tester.pumpAndSettle();
      final material = find
          .descendant(
            of: find.byType(BottomSheet),
            matching: find.byType(Material),
          )
          .first;
      expect(
        tester.widget<Material>(material).color,
        current.value.colorScheme.surface,
      );
    });

    testWidgets(
      '$name: Splash dùng chữ theo theme và giữ thời lượng 7,2 giây',
      (tester) async {
        await _mount(
          tester,
          theme,
          SplashScreen(
            waitUntilReady: () async {},
            destinationBuilder: (_) => const SizedBox(),
          ),
        );
        await tester.pump(const Duration(seconds: 4));
        expect(_textColor(tester, 'KBoard'), scheme.onSurface);
        expect(
          SplashScreen.defaultDuration,
          const Duration(milliseconds: 7200),
        );
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 8));
      },
    );
  }
}

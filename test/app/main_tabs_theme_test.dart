import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:taks_management_kanban/core/theme/app_theme.dart';
import 'package:taks_management_kanban/core/theme/theme_cubit.dart';
import 'package:taks_management_kanban/features/auth/domain/entities/user_profile.dart';
import 'package:taks_management_kanban/features/auth/domain/repositories/auth_repository.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_event.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_state.dart';
import 'package:taks_management_kanban/features/auth/presentation/screens/profile_screen.dart';
import 'package:taks_management_kanban/features/auth/presentation/widgets/change_password_dialog.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/my_tasks_cubit.dart';
import 'package:taks_management_kanban/features/board/domain/entities/assigned_task.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board_column.dart';
import 'package:taks_management_kanban/features/board/domain/entities/kanban_card.dart';
import 'package:taks_management_kanban/features/board/presentation/screens/my_tasks_screen.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/board_card_widget.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/bottom_nav_bar.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/dashboard_filters.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/dashboard_header.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/my_task_tile.dart';
import 'package:taks_management_kanban/features/notification/presentation/bloc/notification_bloc.dart';
import 'package:taks_management_kanban/features/notification/presentation/bloc/notification_event.dart';
import 'package:taks_management_kanban/features/notification/presentation/bloc/notification_state.dart';
import 'package:taks_management_kanban/features/notification/domain/entities/app_notification.dart';
import 'package:taks_management_kanban/features/notification/presentation/screens/notification_screen.dart';
import 'package:taks_management_kanban/features/notification/presentation/widgets/notification_card_item.dart';

class _Tasks extends MockCubit<MyTasksState> implements MyTasksCubit {}

class _Auth extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

class _AuthRepository extends Mock implements AuthRepository {}

class _Notifications extends MockBloc<NotificationEvent, NotificationState>
    implements NotificationBloc {}

Color _textColor(WidgetTester tester, String text) {
  final finder = find.text(text);
  final widget = tester.widget<Text>(finder);
  return DefaultTextStyle.of(tester.element(finder)).style
      .merge(widget.style)
      .color!;
}

Color? _boxColor(WidgetTester tester, Type type) => tester
    .widgetList<Container>(
      find.descendant(of: find.byType(type), matching: find.byType(Container)),
    )
    .map((widget) => widget.decoration)
    .whereType<BoxDecoration>()
    .first
    .color;

double _contrast(Color a, Color b) {
  final first = a.computeLuminance();
  final second = b.computeLuminance();
  return first > second
      ? (first + .05) / (second + .05)
      : (second + .05) / (first + .05);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final dark in [false, true]) {
    final label = dark ? 'Tối' : 'Sáng';
    final theme = dark ? AppTheme.darkTheme : AppTheme.lightTheme;
    final scheme = theme.colorScheme;

    testWidgets('$label: Bảng việc, bộ lọc, thẻ bảng và điều hướng', (
      tester,
    ) async {
      final search = TextEditingController();
      addTearDown(search.dispose);
      var selected = -1;
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: ListView(
              children: [
                DashboardHeader(
                  isSearching: false,
                  searchQuery: '',
                  searchController: search,
                  unreadCount: 1,
                  onSearchChanged: (_) {},
                  onClearSearch: () {},
                  onCloseSearch: () {},
                  onOpenSearch: () {},
                  onNotifications: () {},
                ),
                DashboardFilters(activeFilter: 'Tất cả', onSelected: (_) {}),
                BoardCardWidget(
                  board: const Board(
                    id: 'b',
                    title: 'Bảng kiểm chứng',
                    ownerId: 'a',
                    backgroundColor: '#F97316',
                  ),
                  onTap: () {},
                  onToggleStar: () {},
                ),
              ],
            ),
            bottomNavigationBar: BottomNavBar(
              currentIndex: 0,
              unreadNotificationsCount: 1,
              onTap: (value) => selected = value,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(_boxColor(tester, DashboardHeader), theme.scaffoldBackgroundColor);
      expect(_boxColor(tester, BoardCardWidget), scheme.surface);
      expect(_boxColor(tester, BottomNavBar), scheme.surface);
      expect(_textColor(tester, 'Bảng kiểm chứng'), scheme.onSurface);
      final selectedText = tester.widget<Text>(find.text('Tất cả'));
      expect(selectedText.style!.color, scheme.onPrimary);
      await tester.tap(find.text('Tài khoản'));
      expect(selected, 3);
      expect(tester.takeException(), isNull);
    });

    testWidgets('$label: Việc của tôi giữ tìm kiếm và menu khi đổi chủ đề', (
      tester,
    ) async {
      final tasks = _Tasks();
      const board = Board(id: 'b', title: 'Bảng kiểm chứng', ownerId: 'a');
      whenListen(
        tasks,
        const Stream<MyTasksState>.empty(),
        initialState: const MyTasksState(
          snapshot: MyTasksSnapshot(
            hasSnapshot: true,
            boards: [board],
            tasks: [
              AssignedTask(
                card: KanbanCard(
                  id: 'c',
                  boardId: 'b',
                  columnId: 'col',
                  title: 'Việc kiểm chứng',
                  position: 1,
                ),
                board: board,
                columns: [
                  BoardColumn(
                    id: 'col',
                    boardId: 'b',
                    title: 'Cần làm',
                    position: 1,
                  ),
                ],
              ),
            ],
          ),
        ),
      );
      final current = ValueNotifier(theme);
      addTearDown(current.dispose);
      final home = Scaffold(
        body: BlocProvider<MyTasksCubit>.value(
          value: tasks,
          child: MyTasksScreen(onOpenTask: (_) async {}),
        ),
      );
      await tester.pumpWidget(
        ValueListenableBuilder<ThemeData>(
          valueListenable: current,
          builder: (_, value, _) => MaterialApp(theme: value, home: home),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.text('Việc của tôi'))).brightness,
        theme.brightness,
      );
      expect(_textColor(tester, 'Việc kiểm chứng'), scheme.onSurface);
      await tester.enterText(find.byType(TextField), 'kiểm chứng');
      await tester.tap(find.byTooltip('Lọc theo bảng'));
      await tester.pumpAndSettle();
      current.value = dark ? AppTheme.lightTheme : AppTheme.darkTheme;
      await tester.pumpAndSettle();
      expect(find.text('kiểm chứng'), findsOneWidget);
      expect(find.text('Bảng kiểm chứng'), findsNWidgets(2));
      final selectedMenuText = find.descendant(
        of: find.byType(PopupMenuItem<String>),
        matching: find.text('Tất cả bảng'),
      );
      expect(
        tester.widget<Text>(selectedMenuText).style!.color,
        current.value.colorScheme.primary,
      );
      final menuMaterial = find
          .ancestor(of: selectedMenuText, matching: find.byType(Material))
          .first;
      expect(
        tester.widget<Material>(menuMaterial).color,
        current.value.colorScheme.surface,
      );
      final selectedBox =
          tester
                  .widget<Container>(
                    find
                        .ancestor(
                          of: selectedMenuText,
                          matching: find.byType(Container),
                        )
                        .first,
                  )
                  .decoration!
              as BoxDecoration;
      expect(
        _contrast(
          tester.widget<Text>(selectedMenuText).style!.color!,
          Color.alphaBlend(
            selectedBox.color!,
            current.value.colorScheme.surface,
          ),
        ),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _textColor(tester, 'Việc kiểm chứng'),
        current.value.colorScheme.onSurface,
      );
      await tester.tap(find.text('Bảng kiểm chứng').last);
      await tester.pumpAndSettle();
      expect(find.text('Việc kiểm chứng'), findsOneWidget);
      verifyNever(() => tasks.load());
      verifyNever(() => tasks.load(localOnly: true));
      expect(tester.takeException(), isNull);
    });

    testWidgets('$label: Tài khoản và xác nhận đăng xuất kế thừa chủ đề', (
      tester,
    ) async {
      final auth = _Auth();
      final repository = _AuthRepository();
      when(() => auth.repository).thenReturn(repository);
      when(() => repository.canChangePassword('a')).thenReturn(false);
      whenListen(
        auth,
        const Stream<AuthState>.empty(),
        initialState: const AuthAuthenticated(
          UserProfile(id: 'a', email: 'an@example.test', fullName: 'Nguyễn An'),
        ),
      );
      final current = ValueNotifier(theme);
      addTearDown(current.dispose);
      await tester.pumpWidget(
        ValueListenableBuilder<ThemeData>(
          valueListenable: current,
          builder: (_, value, _) => MaterialApp(
            theme: value,
            home: Scaffold(
              body: MultiBlocProvider(
                providers: [
                  BlocProvider<AuthBloc>.value(value: auth),
                  BlocProvider(create: (_) => ThemeCubit()),
                ],
                child: const ProfileScreen(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.text('Tài khoản'))).brightness,
        theme.brightness,
      );
      expect(_textColor(tester, 'Nguyễn An'), scheme.onSurface);
      final logout = find.text('Đăng xuất').hitTestable();
      await tester.scrollUntilVisible(
        logout,
        160,
        scrollable: find.descendant(
          of: find.byType(ProfileScreen),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.tap(logout);
      await tester.pumpAndSettle();
      expect(
        tester.widget<AlertDialog>(find.byType(AlertDialog)).backgroundColor,
        scheme.surface,
      );
      expect(
        _textColor(tester, 'Đăng xuất khỏi KBoard?'),
        scheme.onSurface,
      );
      current.value = dark ? AppTheme.lightTheme : AppTheme.darkTheme;
      await tester.pumpAndSettle();
      expect(
        tester.widget<AlertDialog>(find.byType(AlertDialog)).backgroundColor,
        current.value.colorScheme.surface,
      );
      expect(
        _textColor(tester, 'Đăng xuất khỏi KBoard?'),
        current.value.colorScheme.onSurface,
      );
      await tester.tap(find.text('Hủy'));
      await tester.pumpAndSettle();
      expect(find.text('Nguyễn An'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('$label: Hoạt động, trích dẫn và menu thao tác', (
      tester,
    ) async {
      final notifications = _Notifications();
      final item = AppNotification(
        id: 'n',
        userId: 'a',
        actorId: 'other',
        boardId: 'b',
        title: 'Tin kiểm chứng',
        type: 'COMMENT',
        message: 'Nội dung kiểm chứng',
        createdAt: DateTime.now(),
      );
      whenListen(
        notifications,
        const Stream<NotificationState>.empty(),
        initialState: NotificationLoaded(notifications: [item]),
      );
      final current = ValueNotifier(theme);
      addTearDown(current.dispose);
      await tester.pumpWidget(
        ValueListenableBuilder<ThemeData>(
          valueListenable: current,
          builder: (_, value, _) => MaterialApp(
            theme: value,
            home: BlocProvider<NotificationBloc>.value(
              value: notifications,
              child: const NotificationScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
        theme.scaffoldBackgroundColor,
      );
      expect(_boxColor(tester, NotificationCardItem), scheme.surface);
      expect(_textColor(tester, 'Tin kiểm chứng'), scheme.onSurface);
      expect(_textColor(tester, 'Nội dung kiểm chứng'), scheme.onSurface);
      await tester.longPress(find.text('Tin kiểm chứng'));
      await tester.pumpAndSettle();
      expect(_textColor(tester, 'Xóa thông báo'), scheme.error);
      expect(_textColor(tester, 'Đánh dấu đã đọc'), scheme.onSurface);
      current.value = dark ? AppTheme.lightTheme : AppTheme.darkTheme;
      await tester.pumpAndSettle();
      expect(
        _textColor(tester, 'Xóa thông báo'),
        current.value.colorScheme.error,
      );
      expect(
        _textColor(tester, 'Đánh dấu đã đọc'),
        current.value.colorScheme.onSurface,
      );
      verifyNever(() => notifications.add(const LoadNotifications()));
      expect(tester.takeException(), isNull);
    });
    testWidgets('$label: Ô hoàn thành dùng cặp màu đúng khi tích', (
      tester,
    ) async {
      const board = Board(id: 'b', title: 'Bảng kiểm chứng', ownerId: 'a');
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: MyTaskTile(
              assigned: const AssignedTask(
                card: KanbanCard(
                  id: 'c',
                  boardId: 'b',
                  columnId: 'col',
                  title: 'Đã xong',
                  position: 1,
                  isCompleted: true,
                ),
                board: board,
                columns: [
                  BoardColumn(
                    id: 'col',
                    boardId: 'b',
                    title: 'Cần làm',
                    position: 1,
                  ),
                ],
              ),
              now: DateTime.now(),
              onToggle: () {},
              onOpen: () {},
            ),
          ),
        ),
      );
      final check = tester
          .widgetList<Icon>(find.byIcon(Icons.check_rounded))
          .firstWhere((widget) => widget.size == 15);
      expect(check.color, scheme.onPrimary);
      expect(_textColor(tester, 'Đã xong'), scheme.onSurfaceVariant);
    });

    testWidgets(
      '$label: Đổi mật khẩu giữ form và hiện lỗi trong chủ đề hiện hành',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => ChangePasswordDialog.show(
                    context,
                    onSave: (_, _) async {},
                  ),
                  child: const Text('Mở mật khẩu'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Mở mật khẩu'));
        await tester.pumpAndSettle();
        expect(
          Theme.of(tester.element(find.text('Đổi mật khẩu tài khoản')))
              .brightness,
          theme.brightness,
        );
        expect(_textColor(tester, 'Đổi mật khẩu tài khoản'), scheme.onSurface);
        expect(_boxColor(tester, ChangePasswordDialog), scheme.surface);
        await tester.tap(find.text('Cập nhật'));
        await tester.pumpAndSettle();
        expect(find.byType(TextFormField), findsNWidgets(3));
        expect(tester.takeException(), isNull);
      },
    );

    for (final state in <NotificationState>[
      const NotificationLoading(),
      const NotificationError('Không thể tải thông báo.'),
      NotificationLoaded(notifications: []),
    ]) {
      testWidgets('$label: Hoạt động giữ màu ở ${state.runtimeType}', (
        tester,
      ) async {
        final notifications = _Notifications();
        whenListen(
          notifications,
          const Stream<NotificationState>.empty(),
          initialState: state,
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: BlocProvider<NotificationBloc>.value(
              value: notifications,
              child: const NotificationScreen(),
            ),
          ),
        );
        await tester.pump();
        expect(
          tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
          theme.scaffoldBackgroundColor,
        );
        if (state is NotificationError) {
          expect(_textColor(tester, state.message), scheme.onSurfaceVariant);
        } else if (state is NotificationLoaded) {
          expect(
            _textColor(tester, 'Không có thông báo nào trong mục này'),
            scheme.onSurfaceVariant,
          );
        }
        expect(tester.takeException(), isNull);
      });
    }
  }
}

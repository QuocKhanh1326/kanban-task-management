import 'package:taks_management_kanban/core/theme/theme_cubit.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mocktail/mocktail.dart';
import 'package:taks_management_kanban/features/board/domain/repositories/board_repository.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/board_bloc.dart';
import 'package:taks_management_kanban/features/board/presentation/board_detail_builder.dart';
import 'package:taks_management_kanban/features/board/presentation/my_tasks_builder.dart';
import 'package:taks_management_kanban/features/board/presentation/screens/dashboard_screen.dart';
import 'package:taks_management_kanban/features/board/presentation/screens/my_tasks_screen.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/my_tasks_cubit.dart';
import 'package:taks_management_kanban/features/board/domain/entities/assigned_task.dart';
import 'package:taks_management_kanban/features/board/domain/entities/kanban_card.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board_column.dart';
import 'package:taks_management_kanban/features/board/domain/repositories/my_tasks_repository.dart';
import 'package:taks_management_kanban/features/board/domain/repositories/card_repository.dart';

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/dashboard_header.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/dashboard_board_list.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/board_state.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:taks_management_kanban/features/auth/domain/entities/user_profile.dart';
import 'package:taks_management_kanban/features/auth/domain/repositories/auth_repository.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_event.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_state.dart';
import 'package:taks_management_kanban/features/auth/presentation/screens/profile_screen.dart';

class MockDashboardRepository extends Mock implements BoardRepository {}

class _Auth extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

class _AuthRepository extends Mock implements AuthRepository {}

class _MyTasks extends Mock implements MyTasksRepository {}

class _Cards extends Mock implements CardRepository {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    // Dùng cùng phông thiết bị như các ca Dashboard hiện có.
    final artifacts = File(Platform.resolvedExecutable).parent.parent.parent;
    final bytes = await File(
      '${artifacts.path}/material_fonts/roboto-regular.ttf',
    ).readAsBytes();
    for (final family in ['Roboto', 'Inter']) {
      await (FontLoader(
        family,
      )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
    }
  });

  testWidgets(
    'Việc của tôi giữ Cubit và bộ lọc khi đổi tab, chỉ làm mới khi kéo',
    (tester) async {
      final repository = MockDashboardRepository();
      final tasks = _MyTasks();
      final cards = _Cards();
      final auth = _Auth();
      final authRepository = _AuthRepository();
      addTearDown(auth.close);
      when(() => repository.watchBoards()).thenAnswer((_) => Stream.value([]));
      when(() => repository.readCachedBoards()).thenAnswer((_) async => []);
      when(() => auth.repository).thenReturn(authRepository);
      when(() => authRepository.canChangePassword('owner')).thenReturn(false);
      when(() => auth.state).thenReturn(
        const AuthAuthenticated(
          UserProfile(id: 'owner', email: 'owner@example.test'),
        ),
      );
      var snapshot = const MyTasksSnapshot(hasSnapshot: true);
      when(tasks.read).thenAnswer((_) async => snapshot);
      var refreshes = 0;
      when(tasks.refresh).thenAnswer((_) async {
        refreshes++;
        return snapshot;
      });
      late MyTasksCubit cubit;
      var creations = 0;
      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AuthBloc>.value(value: auth),
            BlocProvider(create: (_) => ThemeCubit()),
            BlocProvider(create: (_) => BoardBloc(repository: repository)),
          ],
          child: RepositoryProvider<MyTasksBuilder>.value(
            value: (onProfileTap) => BlocProvider(
              create: (_) {
                creations++;
                cubit = MyTasksCubit(repository: tasks, cards: cards);
                return cubit..load();
              },
              child: MyTasksScreen(
                onOpenTask: (_) async {},
                onProfileTap: onProfileTap,
              ),
            ),
            child: const MaterialApp(home: DashboardScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Không gian của tôi'), findsNothing);
      expect(find.text('1 thành viên'), findsNothing);
      expect(find.text('Bảng việc'), findsNWidgets(2));
      expect(creations, 0);
      await tester.tap(find.text('Việc của tôi').last);
      await tester.pumpAndSettle();
      expect(refreshes, 1);
      final original = cubit;
      await tester.enterText(find.byType(TextField), 'Giữ tìm kiếm');
      await tester.tap(find.text('Hoàn thành'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tài khoản').last);
      await tester.pumpAndSettle();
      expect(original.isClosed, isFalse);
      snapshot = const MyTasksSnapshot(
        hasSnapshot: true,
        boards: [
          Board(
            id: 'local-new',
            title: 'Bảng vừa lưu ngoại tuyến',
            ownerId: 'owner',
          ),
        ],
      );
      for (final tab in ['Việc của tôi', 'Bảng việc', 'Việc của tôi']) {
        await tester.tap(find.text(tab).last);
        await tester.pumpAndSettle();
      }
      expect(cubit, same(original));
      expect(creations, 1);
      expect(refreshes, 1);
      expect(cubit.state.snapshot.boards.single.id, 'local-new');
      verify(() => repository.readCachedBoards()).called(1);
      verify(() => repository.watchBoards()).called(1);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Giữ tìm kiếm',
      );
      final indicator = tester.widget<RefreshIndicator>(
        find.byType(RefreshIndicator),
      );
      await indicator.onRefresh();
      await tester.pumpAndSettle();
      expect(refreshes, 2);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      expect(original.isClosed, isTrue);
    },
  );

  testWidgets('Hoàn thành thẻ ngoại tuyến rồi về Dashboard cập nhật tiến độ', (
    tester,
  ) async {
    final repository = MockDashboardRepository();
    final tasks = _MyTasks();
    final cards = _Cards();
    final auth = _Auth();
    const board = Board(
      id: 'b',
      title: 'Bảng thử',
      ownerId: 'owner',
      totalTasks: 1,
    );
    const card = KanbanCard(
      id: 'c',
      boardId: 'b',
      columnId: 'col',
      title: 'Thẻ thử',
      position: 1,
    );
    const columns = [
      BoardColumn(id: 'col', boardId: 'b', title: 'Cần làm', position: 1),
    ];
    var cachedBoard = board;
    var cachedCard = card;
    MyTasksSnapshot snapshot() => MyTasksSnapshot(
      tasks: [
        AssignedTask(card: cachedCard, board: cachedBoard, columns: columns),
      ],
      boards: [cachedBoard],
      hasSnapshot: true,
      isOffline: true,
    );
    when(() => auth.state).thenReturn(
      const AuthAuthenticated(
        UserProfile(id: 'owner', email: 'owner@example.test'),
      ),
    );
    when(() => repository.watchBoards())
        .thenAnswer((_) => Stream.value([board]));
    when(() => repository.readCachedBoards())
        .thenAnswer((_) async => [cachedBoard]);
    when(tasks.read).thenAnswer((_) async => snapshot());
    when(tasks.refresh).thenAnswer((_) async => snapshot());
    when(() => cards.updateCard(card.copyWith(isCompleted: true), base: card))
        .thenAnswer((_) async {
          cachedCard = card.copyWith(isCompleted: true);
          cachedBoard = board.copyWith(doneTasks: 1);
        });
    addTearDown(auth.close);
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<AuthBloc>.value(value: auth),
          BlocProvider(create: (_) => ThemeCubit()),
          BlocProvider(create: (_) => BoardBloc(repository: repository)),
        ],
        child: RepositoryProvider<MyTasksBuilder>.value(
          value: (onProfileTap) => BlocProvider(
            create: (_) =>
                MyTasksCubit(repository: tasks, cards: cards)..load(),
            child: MyTasksScreen(
              onOpenTask: (_) async {},
              onProfileTap: onProfileTap,
            ),
          ),
          child: const MaterialApp(home: DashboardScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Việc của tôi').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('complete:c')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bảng việc').last);
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(DashboardScreen));
    expect(
      (context.read<BoardBloc>().state as BoardLoaded).boards.single.doneTasks,
      1,
    );
    verify(() => repository.readCachedBoards()).called(1);
    verify(() => repository.watchBoards()).called(1);
    verify(tasks.refresh).called(1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });

  testWidgets('M3-02A: tab Tài khoản hiển thị phiên và xác nhận đăng xuất', (
    tester,
  ) async {
    final repository = MockDashboardRepository();
    final auth = _Auth();
    final authRepository = _AuthRepository();
    when(() => auth.repository).thenReturn(authRepository);
    when(() => authRepository.canChangePassword('owner')).thenReturn(false);
    addTearDown(auth.close);
    when(() => repository.watchBoards()).thenAnswer((_) => Stream.value([]));
    when(() => auth.state).thenReturn(
      AuthAuthenticated(
        UserProfile(
          id: 'owner',
          email: 'profile@example.test',
          fullName: 'Nguyễn Minh An',
          createdAt: DateTime(2026, 10, 20),
        ),
      ),
    );
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<AuthBloc>.value(value: auth),
          BlocProvider(create: (_) => ThemeCubit()),
          BlocProvider(create: (_) => BoardBloc(repository: repository)),
        ],
        child: RepositoryProvider<MyTasksBuilder>.value(
          value: (onProfileTap) => TextButton(
            onPressed: onProfileTap,
            child: const Text('Mở Tài khoản từ việc'),
          ),
          child: MaterialApp(
            theme: ThemeData(fontFamily: 'Roboto'),
            home: const DashboardScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Việc của tôi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mở Tài khoản từ việc'));
    await tester.pumpAndSettle();
    expect(find.text('Nguyễn Minh An'), findsOneWidget);
    expect(find.text('Địa chỉ email'), findsOneWidget);
    expect(find.text('profile@example.test'), findsNWidgets(2));
    expect(find.text('Tham gia từ tháng 10/2026'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Đăng xuất').hitTestable(),
      120,
      scrollable: find.descendant(
        of: find.byType(ProfileScreen),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.tap(find.text('Đăng xuất'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();
    verifyNever(() => auth.add(const AuthLogoutRequested()));
    await tester.tap(find.text('Đăng xuất'));
    await tester.pumpAndSettle();
    final dialog = find.byType(AlertDialog);
    await tester.tap(
      find.descendant(
        of: dialog,
        matching: find.widgetWithText(FilledButton, 'Đăng xuất'),
      ),
    );
    await tester.pumpAndSettle();
    verify(() => auth.add(const AuthLogoutRequested())).called(1);
  });

  testWidgets('Quay lại từ bảng đọc lại bộ đếm đã đổi khi offline', (
    tester,
  ) async {
    final repository = MockDashboardRepository();
    var board = const Board(
      id: 'fixture',
      title: 'Bảng thử ngoại tuyến',
      ownerId: 'owner',
      totalTasks: 1,
      doneTasks: 0,
    );
    when(() => repository.watchBoards())
        .thenAnswer((_) => Stream.value([board]));
    await tester.pumpWidget(
      RepositoryProvider<BoardDetailBuilder>.value(
        value: (_) => Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () {
                board = board.copyWith(doneTasks: 1);
                Navigator.of(context).pop();
              },
              child: const Text('Hoàn thành và quay lại'),
            ),
          ),
        ),
        child: BlocProvider(
          create: (_) => BoardBloc(repository: repository),
          child: MaterialApp(
            theme: ThemeData(
              fontFamily: 'Roboto',
              fontFamilyFallback: const ['Roboto'],
            ),
            home: const DashboardScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('0/1 xong (0%)'), findsOneWidget);
    await tester.tap(find.text('Bảng thử ngoại tuyến'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hoàn thành và quay lại'));
    await tester.pumpAndSettle();
    expect(find.text('1/1 xong (100%)'), findsOneWidget);
    expect(find.text('0/1 xong (0%)'), findsNothing);
  });

  testWidgets(
    'Chủ bảng cập nhật thông tin, màu và quyền trên màn hình tạo bảng',
    (tester) async {
      final repository = MockDashboardRepository();
      const board = Board(
        id: 'fixture',
        title: 'Bảng cần sửa',
        description: 'Mô tả cũ',
        ownerId: 'owner',
        totalTasks: 2,
      );
      when(() => repository.watchBoards())
          .thenAnswer((_) => Stream.value([board]));
      registerFallbackValue(board);
      when(() => repository.updateBoard(any())).thenAnswer((_) async {});
      await tester.pumpWidget(
        BlocProvider(
          create: (_) => BoardBloc(repository: repository),
          child: MaterialApp(
            theme: ThemeData(fontFamily: 'Roboto'),
            home: const DashboardScreen(currentUserId: 'owner'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.longPress(find.text(board.title));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chỉnh sửa thông tin bảng'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      final fields = find.byType(TextFormField);
      expect(find.text(board.description!), findsOneWidget);
      await tester.enterText(fields.first, '   ');
      final updateButton = find.widgetWithText(ElevatedButton, 'Cập nhật bảng');
      await tester.ensureVisible(updateButton);
      await tester.tap(updateButton);
      await tester.pumpAndSettle();
      expect(find.text('Vui lòng nhập tên bảng.'), findsOneWidget);
      verifyNever(() => repository.updateBoard(any()));

      await tester.enterText(fields.first, '  Bảng đã đổi tên  ');
      await tester.enterText(fields.last, '');
      await tester.ensureVisible(find.text('Emerald'));
      await tester.tap(find.text('Emerald'));
      await tester.ensureVisible(find.text('Riêng tư'));
      await tester.tap(find.text('Riêng tư'));
      await tester.ensureVisible(updateButton);
      await tester.tap(updateButton);
      await tester.pumpAndSettle();
      expect(find.text('Bảng đã đổi tên'), findsOneWidget);
      expect(find.text('• 2 việc'), findsOneWidget);
      final updated =
          verify(() => repository.updateBoard(captureAny())).captured.single
              as Board;
      expect(updated.description, isNull);
      expect(updated.id, board.id);
      expect(updated.backgroundColor, '#10B981');
      expect(updated.isPrivate, isTrue);
    },
  );

  testWidgets('Chủ bảng lưu trữ rồi mở lại bảng có sẵn công việc', (
    tester,
  ) async {
    final repository = MockDashboardRepository();
    var board = const Board(
      id: 'fixture',
      title: 'Bảng thử lưu trữ',
      ownerId: 'owner',
      totalTasks: 2,
      isStarred: true,
    );
    when(() => repository.watchBoards())
        .thenAnswer((_) => Stream.value([board]));
    when(() => repository.archiveBoard(board.id, any())).thenAnswer((
      call,
    ) async {
      board = board.copyWith(isArchived: call.positionalArguments[1] as bool);
    });
    await tester.pumpWidget(
      BlocProvider(
        create: (_) => BoardBloc(repository: repository),
        child: MaterialApp(
          theme: ThemeData(fontFamily: 'Roboto'),
          home: const DashboardScreen(currentUserId: 'owner'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.longPress(find.text(board.title).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lưu trữ bảng'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Lưu trữ'));
    await tester.pumpAndSettle();
    expect(find.text(board.title), findsNothing);

    await tester.tap(find.text('Đã lưu trữ'));
    await tester.pumpAndSettle();
    expect(find.text(board.title), findsOneWidget);
    expect(find.text('• 2 việc'), findsOneWidget);
    await tester.tap(find.text(board.title));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Mở lại bảng'));
    await tester.pumpAndSettle();
    expect(find.text(board.title), findsNothing);

    await tester.tap(find.text('Tất cả'));
    await tester.pumpAndSettle();
    expect(find.text(board.title), findsWidgets);
    expect(find.text('• 2 việc'), findsOneWidget);
    verify(() => repository.archiveBoard('fixture', true)).called(1);
    verify(() => repository.archiveBoard('fixture', false)).called(1);
  });

  testWidgets(
    'RA-05C: Header phát callback và không tự xóa controller của màn hình',
    (tester) async {
      final controller = TextEditingController(text: 'abc');
      addTearDown(controller.dispose);
      String? query;
      var cleared = 0;
      var closed = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DashboardHeader(
              isSearching: true,
              searchQuery: 'abc',
              searchController: controller,
              unreadCount: 0,
              onSearchChanged: (value) => query = value,
              onClearSearch: () => cleared++,
              onCloseSearch: () => closed++,
              onOpenSearch: () {},
              onNotifications: () {},
            ),
          ),
        ),
      );
      await tester.enterText(find.byType(TextField), 'Tìm bảng');
      expect(query, 'Tìm bảng');
      await tester.tap(find.byIcon(Icons.close_rounded));
      expect(cleared, 1);
      expect(controller.text, 'Tìm bảng');
      await tester.tap(find.text('Đóng'));
      expect(closed, 1);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'RA-05C: Danh sách tìm trong mô tả, giữ lọc riêng tư và callback mở bảng',
    (tester) async {
      const board = Board(
        id: 'b',
        title: 'Bảng B',
        description: 'Từ khóa',
        ownerId: 'owner',
        isPrivate: true,
      );
      Board? opened;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CustomScrollView(
              slivers: [
                DashboardBoardList(
                  state: const BoardLoaded([
                    Board(id: 'a', title: 'Bảng A', ownerId: 'owner'),
                    board,
                  ]),
                  activeFilter: 'Cá nhân',
                  searchQuery: 'Từ khóa',
                  starredBoardIds: const {'b'},
                  onFilterChanged: (_) {},
                  onToggleStar: (_) {},
                  onOpen: (value) => opened = value,
                  onManage: (_) {},
                  onRetry: () {},
                  onClearSearch: () {},
                  onCreate: () {},
                ),
              ],
            ),
          ),
        ),
      );
      expect(find.text('Bảng A'), findsNothing);
      expect(find.text('Bảng B'), findsOneWidget);
      expect(find.text('BẢNG ĐÃ GHIM'), findsNothing);
      await tester.tap(find.text('Bảng B'));
      expect(opened?.id, 'b');
    },
  );
  test(
    'RA-05C: Header và nội dung bảng không sở hữu controller hoặc Repository',
    () {
      for (final name in ['dashboard_header', 'dashboard_board_list']) {
        final file = File('lib/features/board/presentation/widgets/$name.dart');
        expect(file.existsSync(), isTrue, reason: name);
        final source = file.readAsStringSync();
        expect(source, isNot(contains('TextEditingController()')));
        expect(source, isNot(contains('Repository')));
        expect(source, isNot(contains('context.read<')));
      }
    },
  );
}

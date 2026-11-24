import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/my_tasks_cubit.dart';
import 'package:taks_management_kanban/features/board/domain/entities/assigned_task.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board_column.dart';
import 'package:taks_management_kanban/features/board/domain/entities/kanban_card.dart';
import 'package:taks_management_kanban/features/board/domain/repositories/card_repository.dart';
import 'package:taks_management_kanban/features/board/domain/repositories/my_tasks_repository.dart';
import 'package:taks_management_kanban/features/board/presentation/screens/my_tasks_screen.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/card_feed_avatar.dart';
import 'package:taks_management_kanban/core/theme/app_colors.dart';
import 'package:taks_management_kanban/core/theme/app_theme.dart';
import 'package:taks_management_kanban/core/errors/failures.dart';

class _Tasks extends Mock implements MyTasksRepository {}

class _Cards extends Mock implements CardRepository {}

class _Card extends Fake implements KanbanCard {}

void main() {
  setUpAll(() => registerFallbackValue(_Card()));
  late _Tasks repository;
  late _Cards cards;
  late List<AssignedTask> tasks;
  late List<Board> boards;
  late MyTasksCubit cubit;
  final opened = <String>[];
  var profileTapped = false;

  AssignedTask task(
    String id,
    String title,
    String boardId, {
    DateTime? due,
    bool done = false,
  }) => AssignedTask(
    card: KanbanCard(
      id: id,
      boardId: boardId,
      columnId: 'c',
      title: title,
      position: 1,
      dueDate: due,
      isCompleted: done,
    ),
    board: Board(
      id: boardId,
      title: boardId == 'a' ? 'Bảng A' : 'Bảng B',
      ownerId: 'me',
    ),
    columns: [
      BoardColumn(id: 'c', boardId: boardId, title: 'Chờ duyệt', position: 1),
    ],
  );

  setUp(() {
    repository = _Tasks();
    cards = _Cards();
    profileTapped = false;
    opened.clear();
    tasks = [
      task(
        'overdue',
        'Việc có hạn',
        'a',
        due: DateTime.now().subtract(const Duration(days: 1)),
      ),
      task('undated', 'Chưa lên lịch', 'a'),
      task(
        'done',
        'Xong rồi',
        'b',
        due: DateTime.now().add(const Duration(days: 2)),
        done: true,
      ),
    ];
    boards = [
      tasks[0].board,
      tasks[2].board,
      const Board(id: 'empty', title: 'Bảng chưa có việc', ownerId: 'me'),
    ];
    when(repository.read).thenAnswer(
      (_) async =>
          MyTasksSnapshot(tasks: tasks, boards: boards, hasSnapshot: true),
    );
    when(repository.refresh).thenAnswer(
      (_) async =>
          MyTasksSnapshot(tasks: tasks, boards: boards, hasSnapshot: true),
    );
    when(() => cards.updateCard(any(), base: any(named: 'base')))
        .thenAnswer((invocation) async {
          final updated = invocation.positionalArguments.first as KanbanCard;
          tasks = [
            for (final row in tasks)
              AssignedTask(
                card: row.card.id == updated.id ? updated : row.card,
                board: row.board,
                columns: row.columns,
              ),
          ];
        });
    cubit = MyTasksCubit(repository: repository, cards: cards);
  });
  tearDown(() => cubit.close());

  test(
    'Refresh đến sau lượt đọc local vẫn cập nhật khi không có sự kiện worker',
    () async {
      final pending = Completer<MyTasksSnapshot>();
      when(repository.refresh).thenAnswer((_) => pending.future);
      final loading = cubit.load();
      await pumpEventQueue();
      await cubit.load(localOnly: true);
      tasks = [task('new', 'Việc mới được giao', 'a')];
      pending.complete(
        MyTasksSnapshot(tasks: tasks, boards: boards, hasSnapshot: true),
      );
      await loading;
      expect(cubit.state.snapshot.tasks.map((task) => task.card.id), ['new']);
      expect(cubit.state.refreshing, isFalse);
    },
  );

  Future<void> mount(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 1500));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      BlocProvider.value(
        value: cubit,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: MyTasksScreen(
              displayName: 'Nguyễn An',
              onProfileTap: () => profileTapped = true,
              onOpenTask: (row) async => opened.add(row.card.id),
            ),
          ),
        ),
      ),
    );
    await cubit.load();
    await tester.pumpAndSettle();
  }

  testWidgets('Thông tin thật, ba tab và nhóm chưa có hạn', (tester) async {
    await mount(tester);
    expect(find.text('Việc của tôi'), findsOneWidget);
    expect(find.text('KHÔNG GIAN CÁ NHÂN CỦA BẠN'), findsNothing);
    expect(find.text('1 / 3 hoàn thành'), findsOneWidget);
    expect(find.text('CHƯA CÓ HẠN'), findsOneWidget);
    expect(find.text('Đang làm'), findsNothing);
    final headerAvatar = find.descendant(
      of: find.byTooltip('Mở Tài khoản'),
      matching: find.byType(CardFeedAvatar),
    );
    expect(tester.getSize(headerAvatar), const Size(44, 44));
    expect(
      tester.getSize(find.byTooltip('Mở Tài khoản')).shortestSide,
      greaterThanOrEqualTo(48),
    );
    expect(find.text('Hạn chót'), findsNothing);
    expect(find.byTooltip('Sắp xếp theo hạn chót'), findsNothing);
    await tester.tap(find.byTooltip('Mở Tài khoản'));
    expect(profileTapped, isTrue);
    await tester.tap(find.text('Chưa hoàn thành'));
    await tester.pumpAndSettle();
    expect(find.text('Xong rồi'), findsNothing);
    expect(find.text('Chưa lên lịch'), findsOneWidget);
  });

  testWidgets('Tìm theo bảng, lọc trạng thái và mở đúng thẻ', (tester) async {
    await mount(tester);
    await tester.enterText(find.byType(TextField), 'Bảng B');
    await tester.pumpAndSettle();
    expect(find.text('Việc có hạn'), findsNothing);
    await tester.tap(find.text('Xong rồi'));
    expect(opened, ['done']);
    await tester.tap(find.text('Chưa hoàn thành'));
    await tester.pumpAndSettle();
    expect(find.text('Không có công việc khớp bộ lọc.'), findsOneWidget);
  });

  testWidgets('Danh sách 502 việc chỉ tạo thẻ theo vùng cuộn', (tester) async {
    tasks = List.generate(502, (index) {
      final id = index.toString().padLeft(3, '0');
      return task(id, 'Việc thử $id', 'a');
    });
    await mount(tester);

    expect(find.text('Việc thử 000'), findsOneWidget);
    final eagerTiles = tester
        .widgetList<SliverMultiBoxAdaptorWidget>(
          find.byWidgetPredicate(
            (widget) => widget is SliverMultiBoxAdaptorWidget,
          ),
        )
        .map((widget) => widget.delegate)
        .whereType<SliverChildListDelegate>()
        .expand((delegate) => delegate.children)
        .where((widget) => widget.key == const ValueKey('501'));
    expect(eagerTiles, isEmpty);

    await tester.enterText(find.byType(TextField), 'Việc thử 501');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('501')));
    expect(opened, ['501']);
  });

  testWidgets('Chọn bảng chưa có việc vẫn giữ bộ lọc và hiển thị trống', (
    tester,
  ) async {
    await mount(tester);
    await tester.tap(find.byTooltip('Lọc theo bảng'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bảng chưa có việc'));
    await tester.pumpAndSettle();
    expect(find.text('Bảng chưa có việc'), findsOneWidget);
    expect(find.text('Không có công việc khớp bộ lọc.'), findsOneWidget);
    expect(find.text('Việc có hạn'), findsNothing);
    expect(find.text('1 / 3 hoàn thành'), findsOneWidget);
  });

  testWidgets('Mạng chậm kết thúc làm mới, không gửi lặp và nhận kết quả nền', (
    tester,
  ) async {
    final changes = StreamController<void>.broadcast();
    addTearDown(changes.close);
    await cubit.close();
    cubit = MyTasksCubit(
      repository: repository,
      cards: cards,
      changes: changes.stream,
    );
    await mount(tester);
    clearInteractions(repository);
    final remote = Completer<MyTasksSnapshot>();
    when(repository.refresh).thenAnswer((_) => remote.future);
    final first = cubit.load();
    await tester.pump();
    final second = cubit.load();
    await tester.pump();
    expect(cubit.state.refreshing, isTrue);
    await tester.pump(const Duration(seconds: 6));
    await Future.wait([first, second]);
    expect(cubit.state.refreshing, isFalse);
    expect(cubit.state.error, isNull);
    expect(cubit.state.syncPending, isTrue);
    expect(find.textContaining('Đang đồng bộ trong nền'), findsOneWidget);
    expect(find.text('Thử lại'), findsNothing);
    expect(find.textContaining('Kết nối chậm'), findsNothing);
    expect(cubit.state.snapshot.tasks, tasks);
    expect(cubit.state.snapshot.boards, boards);
    verify(repository.refresh).called(1);
    remote.complete(
      MyTasksSnapshot(tasks: tasks, boards: boards, hasSnapshot: true),
    );
    changes.add(null);
    await tester.pump();
    expect(cubit.state.error, isNull);
    expect(cubit.state.refreshing, isFalse);
    expect(cubit.state.syncPending, isFalse);
  });

  for (final succeeds in [false, true]) {
    testWidgets(
      'Kết quả đến muộn sau timeout và đổi tab vẫn kết thúc trạng thái chờ: $succeeds',
      (tester) async {
        await mount(tester);
        final pending = Completer<MyTasksSnapshot>();
        when(repository.refresh).thenAnswer((_) => pending.future);
        final loading = cubit.load();
        await tester.pump();
        await tester.pump(const Duration(seconds: 6));
        await loading;
        expect(cubit.state.syncPending, isTrue);
        await cubit.load(localOnly: true);
        if (succeeds) {
          pending.complete(
            MyTasksSnapshot(tasks: tasks, boards: boards, hasSnapshot: true),
          );
        } else {
          pending.completeError(
            const ServerFailure('Đồng bộ thất bại sau thời gian chờ.'),
          );
        }
        await tester.pumpAndSettle();
        expect(cubit.state.syncPending, isFalse);
        expect(
          cubit.state.error,
          succeeds ? isNull : contains('Đồng bộ thất bại'),
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'Lỗi làm mới thật vẫn báo lỗi và cho thử lại, không giả là đồng bộ nền',
    (tester) async {
      await mount(tester);
      when(repository.refresh)
          .thenThrow(const ServerFailure('Không thể đồng bộ dữ liệu.'));
      await cubit.load();
      await tester.pumpAndSettle();
      expect(find.text('Không thể đồng bộ dữ liệu.'), findsOneWidget);
      expect(find.text('Thử lại'), findsOneWidget);
      expect(cubit.state.syncPending, isFalse);
      expect(find.text('Việc có hạn'), findsOneWidget);
      when(repository.refresh).thenAnswer(
        (_) async =>
            MyTasksSnapshot(tasks: tasks, boards: boards, hasSnapshot: true),
      );
      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();
      expect(cubit.state.error, isNull);
    },
  );
  testWidgets('Tìm kiếm một khung và tab đổi chọn không tô nền', (
    tester,
  ) async {
    await mount(tester);
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    final decorator = tester.widget<InputDecorator>(
      find.byType(InputDecorator),
    );
    expect(decorator.decoration.filled, isFalse);
    expect(decorator.decoration.enabledBorder, InputBorder.none);
    expect(decorator.decoration.focusedBorder, InputBorder.none);
    await tester.enterText(find.byType(TextField), 'Bảng B');
    await tester.pumpAndSettle();
    final tab = find.text('Hoàn thành');
    await tester.ensureVisible(tab);
    await tester.pumpAndSettle();
    final before = tester.getRect(tab);
    final gesture = await tester.startGesture(tester.getCenter(tab));
    await tester.pump(const Duration(milliseconds: 100));
    final ink = tester.widget<InkWell>(
      find.ancestor(of: tab, matching: find.byType(InkWell)).first,
    );
    expect(
      ink.overlayColor?.resolve({WidgetState.pressed}),
      Colors.transparent,
    );
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.getRect(tab), before);
    expect(tester.widget<Text>(tab).style?.color, AppColors.primary);
    expect(find.text('Xong rồi'), findsOneWidget);
    expect(find.text('Việc có hạn'), findsNothing);
  });

  testWidgets('Checkbox lưu qua Repository với bản gốc rồi cập nhật thống kê', (
    tester,
  ) async {
    await mount(tester);
    await tester.tap(find.byKey(const ValueKey('complete:overdue')));
    await tester.pumpAndSettle();
    expect(find.text('2 / 3 hoàn thành'), findsOneWidget);
    verify(
      () => cards.updateCard(
        any(
          that: isA<KanbanCard>()
              .having((row) => row.id, 'id', 'overdue')
              .having((row) => row.isCompleted, 'hoàn thành', true),
        ),
        base: any(named: 'base'),
      ),
    ).called(1);
  });

  testWidgets('Dropdown bảng mở sát dưới khung và đánh dấu mục đang chọn', (
    tester,
  ) async {
    await mount(tester);
    final field = find.byKey(const ValueKey('my-tasks-board-field'));
    expect(field, findsOneWidget);
    final rect = tester.getRect(field);
    final iconLeft = tester.getRect(find.byIcon(Icons.layers_outlined)).left;
    await tester.tap(find.byIcon(Icons.layers_outlined));
    await tester.pumpAndSettle();
    final all = find.widgetWithText(PopupMenuItem<String>, 'Tất cả bảng');
    final menuRect = tester.getRect(all);
    expect(menuRect.left, closeTo(iconLeft + 8, 1));
    expect(menuRect.top, closeTo(rect.bottom + 8, 1));
    expect(menuRect.width, closeTo(208, 1));
    expect(menuRect.height, greaterThanOrEqualTo(48));
    expect(
      tester
              .widget<Container>(
                find
                    .descendant(of: all, matching: find.byType(Container))
                    .first,
              )
              .decoration
          as BoxDecoration,
      isA<BoxDecoration>().having(
        (d) => d.color,
        'nền chọn',
        AppColors.primary.withValues(alpha: 0.10),
      ),
    );
    await tester.tap(find.widgetWithText(PopupMenuItem<String>, 'Bảng B'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Lọc theo bảng'));
    await tester.pumpAndSettle();
    final selected = find.widgetWithText(PopupMenuItem<String>, 'Bảng B');
    expect(
      tester
              .widget<Container>(
                find
                    .descendant(of: selected, matching: find.byType(Container))
                    .first,
              )
              .decoration
          as BoxDecoration,
      isA<BoxDecoration>().having(
        (d) => d.color,
        'nền chọn',
        AppColors.primary.withValues(alpha: 0.10),
      ),
    );
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.byType(PopupMenuItem<String>), findsNothing);
    expect(
      find.descendant(of: field, matching: find.text('Bảng B')),
      findsOneWidget,
    );
    await tester.binding.setSurfaceSize(const Size(320, 1500));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Lọc theo bảng'));
    await tester.pumpAndSettle();
    final narrowItem = tester.getRect(
      find.widgetWithText(PopupMenuItem<String>, 'Tất cả bảng'),
    );
    expect(narrowItem.width, closeTo(208, 1));
    expect(tester.takeException(), isNull);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
  });
  testWidgets('Menu 500 bảng dựng theo vùng cuộn và chọn được mục cuối', (
    tester,
  ) async {
    boards = [
      for (var i = 0; i < 500; i++)
        Board(id: 'menu-$i', title: 'Bảng thử số $i', ownerId: 'me'),
    ];
    await mount(tester);
    await tester.tap(find.byTooltip('Lọc theo bảng'));
    await tester.pumpAndSettle();
    expect(
      find.widgetWithText(PopupMenuItem<String>, 'Tất cả bảng'),
      findsOneWidget,
    );
    expect(find.byType(PopupMenuItem<String>).evaluate().length, lessThan(20));
    final last = find.widgetWithText(PopupMenuItem<String>, 'Bảng thử số 499');
    expect(last, findsNothing);
    final menu = find
        .ancestor(
          of: find.widgetWithText(PopupMenuItem<String>, 'Tất cả bảng'),
          matching: find.byType(Scrollable),
        )
        .first;
    final position = tester.state<ScrollableState>(menu).position;
    position.jumpTo(position.maxScrollExtent);
    await tester.pumpAndSettle();
    await tester.tap(last);
    await tester.pumpAndSettle();
    expect(find.byType(PopupMenuItem<String>), findsNothing);
    expect(find.text('Bảng thử số 499'), findsOneWidget);
  });

  testWidgets('Bộ lọc bảng chọn đúng định danh và giữ số liệu tổng', (
    tester,
  ) async {
    await mount(tester);
    await tester.tap(find.byTooltip('Lọc theo bảng'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PopupMenuItem<String>, 'Bảng B'));
    await tester.pumpAndSettle();
    expect(find.text('Việc có hạn'), findsNothing);
    expect(find.text('Xong rồi'), findsOneWidget);
    expect(find.text('1 / 3 hoàn thành'), findsOneWidget);
  });

  test('Nhóm hạn theo ngày địa phương và dấu hoàn thành', () {
    final now = DateTime(2026, 11, 5, 17);
    expect(
      task('a', 'A', 'a', due: DateTime(2026, 11, 5)).dateGroup(now),
      TaskDateGroup.today,
    );
    expect(
      task('a', 'A', 'a', due: DateTime(2026, 11, 4, 23, 59)).dateGroup(now),
      TaskDateGroup.overdue,
    );
    expect(
      task('a', 'A', 'a', due: DateTime(2026, 12, 1)).dateGroup(now),
      TaskDateGroup.upcoming,
    );
    expect(task('a', 'A', 'a').dateGroup(now), TaskDateGroup.undated);
    expect(
      task(
        'a',
        'A',
        'a',
        due: DateTime(2026, 11, 1),
        done: true,
      ).dateGroup(now),
      TaskDateGroup.completed,
    );
  });

  testWidgets('Cache một phần ngoại tuyến không được báo danh sách đầy đủ', (
    tester,
  ) async {
    when(repository.read).thenAnswer((_) async => const MyTasksSnapshot());
    when(repository.refresh)
        .thenAnswer((_) async => const MyTasksSnapshot(isOffline: true));
    await mount(tester);
    expect(
      find.text('Đang ngoại tuyến. Hiển thị công việc đã lưu trên thiết bị.'),
      findsOneWidget,
    );
    expect(
      find.text('Chưa có công việc được giao trong dữ liệu đã lưu.'),
      findsOneWidget,
    );
  });

  testWidgets('Tự động cập nhật nhóm hạn và thống kê khi màn hình đi qua nửa đêm', (
    tester,
  ) async {
    var current = DateTime(2026, 11, 20, 23, 59, 55);
    tasks = [
      task('due-20', 'Việc hạn hôm nay', 'a', due: DateTime(2026, 11, 20, 18)),
      task('due-21', 'Việc hạn ngày mai', 'a', due: DateTime(2026, 11, 21, 9)),
    ];
    boards = [tasks[0].board];

    await tester.binding.setSurfaceSize(const Size(430, 1500));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      BlocProvider.value(
        value: cubit,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: MyTasksScreen(
              displayName: 'Nguyễn An',
              now: () => current,
              onOpenTask: (row) async => opened.add(row.card.id),
            ),
          ),
        ),
      ),
    );
    await cubit.load();
    await tester.pumpAndSettle();

    expect(find.text('QUÁ HẠN'), findsNothing);
    expect(find.text('HÔM NAY'), findsOneWidget);
    expect(find.text('SẮP TỚI'), findsOneWidget);

    // Chuyển đồng hồ sang đúng 00:00:00 ngày 21/11/2026 và tiến thời gian 5 giây.
    current = DateTime(2026, 11, 21, 0, 0, 0);
    await tester.pump(const Duration(seconds: 5));

    expect(find.text('QUÁ HẠN'), findsOneWidget);
    expect(find.text('HÔM NAY'), findsOneWidget);
    expect(find.text('SẮP TỚI'), findsNothing);

    // Kiểm tra hẹn lại cho nửa đêm ngày tiếp theo (22/11/2026 00:00:00).
    current = DateTime(2026, 11, 22, 0, 0, 0);
    await tester.pump(const Duration(days: 1));

    expect(find.text('QUÁ HẠN'), findsOneWidget);
    expect(find.text('HÔM NAY'), findsNothing);
    expect(find.text('SẮP TỚI'), findsNothing);
  });

  testWidgets('Hủy hẹn nửa đêm khi ẩn tab và tự cập nhật khi hiện lại hoặc mở lại từ nền', (
    tester,
  ) async {
    var current = DateTime(2026, 11, 20, 23, 59, 55);
    tasks = [
      task('due-20', 'Việc hạn hôm nay', 'a', due: DateTime(2026, 11, 20, 18)),
    ];
    boards = [tasks[0].board];

    final enabled = ValueNotifier<bool>(true);
    addTearDown(enabled.dispose);

    await tester.binding.setSurfaceSize(const Size(430, 1500));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      BlocProvider.value(
        value: cubit,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: ValueListenableBuilder<bool>(
              valueListenable: enabled,
              builder: (_, isEnabled, child) =>
                  TickerMode(enabled: isEnabled, child: child!),
              child: MyTasksScreen(
                displayName: 'Nguyễn An',
                now: () => current,
                onOpenTask: (row) async => opened.add(row.card.id),
              ),
            ),
          ),
        ),
      ),
    );
    await cubit.load();
    await tester.pumpAndSettle();
    expect(find.text('HÔM NAY'), findsOneWidget);
    expect(find.text('QUÁ HẠN'), findsNothing);

    // Ẩn tab trước nửa đêm -> timer bị hủy.
    enabled.value = false;
    await tester.pump();

    current = DateTime(2026, 11, 21, 0, 0, 1);
    await tester.pump(const Duration(seconds: 6));

    // Hiện lại tab sau nửa đêm -> cập nhật sang QUÁ HẠN và hẹn lại timer mới.
    enabled.value = true;
    await tester.pumpAndSettle();
    expect(find.text('QUÁ HẠN'), findsOneWidget);
    expect(find.text('HÔM NAY'), findsNothing);

    // Đưa app xuống nền rồi mở lại khi đã qua ngày mới vẫn cập nhật nhóm.
    tasks = [
      task('due-21', 'Việc hạn ngày 21', 'a', due: DateTime(2026, 11, 21, 18)),
    ];
    await cubit.load();
    await tester.pumpAndSettle();
    expect(find.text('HÔM NAY'), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    current = DateTime(2026, 11, 22, 0, 0, 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('QUÁ HẠN'), findsOneWidget);
    expect(find.text('HÔM NAY'), findsNothing);
  });

  testWidgets(
    'Lần đầu chưa có snapshot: hiện trạng thái đang đồng bộ thay vì số đếm tạm 1 việc',
    (tester) async {
      final pending = Completer<MyTasksSnapshot>();
      when(repository.read).thenAnswer(
        (_) async => MyTasksSnapshot(
          tasks: [tasks.first],
          boards: boards,
          hasSnapshot: false,
        ),
      );
      when(repository.refresh).thenAnswer((_) => pending.future);

      await tester.pumpWidget(
        BlocProvider.value(
          value: cubit,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: MyTasksScreen(
                displayName: 'Nguyễn An',
                onOpenTask: (_) async {},
              ),
            ),
          ),
        ),
      );

      unawaited(cubit.load());
      await tester.pump();
      await tester.pump();

      expect(find.text('Đang đồng bộ danh sách công việc...'), findsOneWidget);
      expect(find.text('Việc có hạn'), findsNothing);

      when(repository.read).thenAnswer(
        (_) async => MyTasksSnapshot(
          tasks: tasks,
          boards: boards,
          hasSnapshot: true,
        ),
      );
      pending.complete(
        MyTasksSnapshot(tasks: tasks, boards: boards, hasSnapshot: true),
      );
      await tester.pumpAndSettle();

      expect(find.text('Đang đồng bộ danh sách công việc...'), findsNothing);
      expect(find.text('1 / 3 hoàn thành'), findsOneWidget);
      expect(find.text('Việc có hạn'), findsOneWidget);
    },
  );
}

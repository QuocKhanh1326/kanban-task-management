import 'dart:io';

import 'package:flutter/material.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/dashboard_workspace_menu.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/dashboard_filters.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/dashboard_empty_state.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/board_state.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board.dart';
import 'package:taks_management_kanban/features/board/data/models/board_model.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/board_card_widget.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/dashboard_board_list.dart';

void main() {
  testWidgets('Dashboard chỉ mở thao tác xóa trên bảng của mình', (
    tester,
  ) async {
    const own = Board(id: 'own', title: 'Bảng của tôi', ownerId: 'me');
    const shared = Board(
      id: 'shared',
      title: 'Bảng của nhóm',
      ownerId: 'other',
    );
    final requested = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomScrollView(
            slivers: [
              DashboardBoardList(
                state: const BoardLoaded([own, shared]),
                currentUserId: 'me',
                activeFilter: 'Tất cả',
                searchQuery: '',
                starredBoardIds: const {},
                onFilterChanged: (_) {},
                onToggleStar: (_) {},
                onOpen: (_) {},
                onManage: (board) => requested.add(board.id),
                onRetry: () {},
                onClearSearch: () {},
                onCreate: () {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.longPress(find.text('Bảng của nhóm'));
    expect(requested, isEmpty);
    await tester.longPress(find.text('Bảng của tôi'));
    expect(requested, ['own']);
  });

  testWidgets('Dashboard hiện số thành viên và tên viết tắt từ hồ sơ', (
    tester,
  ) async {
    const members = [
      (name: 'Nguyễn An', avatarUrl: null),
      (name: 'Trần Bình', avatarUrl: null),
      (name: 'Lê Chi', avatarUrl: null),
    ];
    Future<void> show(int count) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BoardCardWidget(
            board: Board(
              id: 'mobile',
              title: 'Mobile App',
              ownerId: 'owner',
              membersCount: count,
              memberPreviews: members.take(count).toList(),
            ),
            onTap: () {},
          ),
        ),
      ),
    );
    Rect avatarRect(String initials) => tester.getRect(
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

    await show(1);
    expect(find.text('1 thành viên'), findsOneWidget);
    final single = avatarRect('NA');
    expect(single.width, closeTo(22, 0.01));
    expect(single.height, closeTo(22, 0.01));

    await show(3);
    expect(find.text('3 thành viên'), findsOneWidget);
    final avatars = ['NA', 'TB', 'LC'].map(avatarRect).toList();
    for (var i = 1; i < avatars.length; i++) {
      expect(avatars[i].left - avatars[i - 1].right, closeTo(2, 0.01));
    }
    expect(avatars.last.right, closeTo(single.right, 0.01));
  });

  testWidgets('Dashboard chỉ hiện 0 việc sau khi biết số việc', (tester) async {
    Future<void> show(int known) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BoardCardWidget(
            board: BoardModel.fromLocalMap({
              'id': 'b',
              'title': 'Mobile App',
              'task_counts_known': known,
            }).toEntity(),
            onTap: () {},
            onToggleStar: () {},
          ),
        ),
      ),
    );

    await show(0);
    expect(find.text('Chưa đồng bộ số việc'), findsOneWidget);
    expect(find.text('• 0 việc'), findsNothing);
    await show(1);
    expect(find.text('• 0 việc'), findsOneWidget);
  });

  testWidgets('Dashboard dựng thẻ bảng theo vùng cuộn với 500 bảng', (
    tester,
  ) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    final boards = [
      for (var i = 0; i < 500; i++)
        Board(
          id: '$i',
          ownerId: 'owner',
          title: 'Bảng thử $i',
          createdAt: DateTime.utc(2026, 1, 1).subtract(Duration(minutes: i)),
        ),
    ];
    Board? opened;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomScrollView(
            controller: controller,
            slivers: [
              DashboardBoardList(
                state: BoardLoaded(boards),
                activeFilter: 'Tất cả',
                searchQuery: '',
                starredBoardIds: const {},
                onFilterChanged: (_) {},
                onToggleStar: (_) {},
                onOpen: (board) => opened = board,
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
    final cards = find.byType(BoardCardWidget);
    expect(cards.evaluate().length, lessThan(30));
    expect(find.text('Bảng thử 0'), findsOneWidget);
    expect(find.text('Bảng thử 499'), findsNothing);
    await tester.tap(find.text('Bảng thử 0'));
    expect(opened?.id, '0');

    controller.jumpTo(3000);
    await tester.pumpAndSettle();
    expect(find.text('Bảng thử 0'), findsNothing);
    expect(cards.evaluate().length, inInclusiveRange(1, 29));
    final target = cards.hitTestable().at(1);
    final visible = tester.widget<BoardCardWidget>(target);
    await tester.tap(target);
    expect(opened?.id, visible.board.id);
  });

  testWidgets('RA-05B: Menu chuyển không gian và đăng xuất qua callback', (
    tester,
  ) async {
    String? selected;
    var logout = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DashboardWorkspaceMenu(
            workspaces: const ['Không gian A', 'Không gian B'],
            selectedWorkspace: 'Không gian A',
            onSelected: (value) => selected = value,
            onLogout: () => logout++,
          ),
        ),
      ),
    );
    await tester.tap(find.text('Không gian B'));
    expect(selected, 'Không gian B');
    await tester.tap(find.text('Đăng xuất'));
    expect(logout, 1);
  });
  testWidgets('RA-05B: Bộ lọc giữ lựa chọn và phát callback', (tester) async {
    String? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DashboardFilters(
            activeFilter: 'Tất cả',
            onSelected: (value) => selected = value,
          ),
        ),
      ),
    );
    for (final label in ['Tất cả', 'Hoạt động', 'Cá nhân', 'Chia sẻ']) {
      expect(find.text(label), findsOneWidget);
    }
    await tester.tap(find.text('Cá nhân'));
    expect(selected, 'Cá nhân');
  });
  testWidgets('RA-05B: Trạng thái trống phân biệt tìm kiếm và tạo bảng', (
    tester,
  ) async {
    var cleared = 0;
    var created = 0;
    Widget build(String query) => MaterialApp(
      home: Scaffold(
        body: DashboardEmptyState(
          searchQuery: query,
          onClearSearch: () => cleared++,
          onCreate: () => created++,
        ),
      ),
    );
    await tester.pumpWidget(build('Từ khóa thử'));
    await tester.tap(find.text('Xóa tìm kiếm'));
    expect(cleared, 1);
    expect(created, 0);
    await tester.pumpWidget(build(''));
    await tester.tap(find.text('Tạo bảng'));
    expect(created, 1);
  });
  test(
    'RA-05B: Ba khu vực Dashboard có widget riêng, không sở hữu hạ tầng',
    () {
      for (final name in [
        'dashboard_workspace_menu',
        'dashboard_filters',
        'dashboard_empty_state',
      ]) {
        final file = File('lib/features/board/presentation/widgets/$name.dart');
        expect(file.existsSync(), isTrue, reason: name);
        final source = file.readAsStringSync();
        expect(source, isNot(contains('Supabase')));
        expect(source, isNot(contains('Repository')));
        expect(source, isNot(contains('Bloc')));
      }
    },
  );
}

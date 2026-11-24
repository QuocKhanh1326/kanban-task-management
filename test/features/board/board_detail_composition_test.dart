import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mocktail/mocktail.dart';
import 'package:taks_management_kanban/app/kanban_app.dart';
import 'package:taks_management_kanban/features/auth/domain/repositories/auth_repository.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board_member.dart';
import 'package:taks_management_kanban/features/board/domain/entities/kanban_card.dart';
import 'package:taks_management_kanban/features/board/domain/repositories/board_repository.dart';
import 'package:taks_management_kanban/features/board/presentation/board_detail_builder.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/card_bloc.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/card_event.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/card_state.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/column_bloc.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/column_event.dart';
import 'package:taks_management_kanban/core/errors/failures.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/column_state.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board_column.dart';
import 'package:taks_management_kanban/features/board/domain/repositories/column_repository.dart';
import 'package:taks_management_kanban/features/board/presentation/screens/board_detail_screen.dart';

class _Auth extends Mock implements AuthRepository {}

class _Boards extends Mock implements BoardRepository {}

class _Columns extends Mock implements ColumnRepository {}

class _Cards extends MockBloc<CardEvent, CardState> implements CardBloc {}

void main() {
  testWidgets('Menu cột tách lưu trữ khỏi xóa vĩnh viễn', (tester) async {
    final members = _Boards();
    final cards = _Cards();
    final repository = _Columns();
    var column = const BoardColumn(
      id: 'col',
      boardId: 'b',
      title: 'Cột thử',
      position: 1,
    );
    when(() => repository.watchColumns('b'))
        .thenAnswer((_) => Stream.value([column]));
    when(() => repository.setColumnArchived('col', any())).thenAnswer((
      call,
    ) async {
      column = column.copyWith(isArchived: call.positionalArguments[1] as bool);
    });
    final columns = ColumnBloc(
      repository: repository,
      initialColumns: [column],
    );
    addTearDown(columns.close);
    addTearDown(cards.close);
    when(() => members.fetchBoardMembers('b')).thenAnswer((_) async => []);
    when(() => cards.state).thenReturn(
      const CardLoaded([
        KanbanCard(
          id: 'card',
          boardId: 'b',
          columnId: 'col',
          title: 'Thẻ cần giữ',
          position: 1,
        ),
      ]),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: MultiBlocProvider(
          providers: [
            BlocProvider.value(value: columns),
            BlocProvider<CardBloc>.value(value: cards),
          ],
          child: BoardDetailScreen(
            board: const Board(id: 'b', title: 'Bảng', ownerId: 'owner'),
            memberRepository: members,
            currentUserId: 'owner',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    expect(find.text('Lưu trữ cột'), findsOneWidget);
    await tester.tap(find.text('Xóa cột'));
    await tester.pumpAndSettle();
    expect(find.text('Xác nhận xóa cột'), findsOneWidget);
    expect(find.text('Lưu trữ cột và giữ thẻ'), findsNothing);
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lưu trữ cột'));
    await tester.pumpAndSettle();
    expect(find.text('Thẻ cần giữ'), findsNothing);
    await tester.tap(find.byTooltip('Cột đã lưu trữ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mở lại cột'));
    await tester.pumpAndSettle();
    expect(find.text('Thẻ cần giữ'), findsOneWidget);
    verify(() => repository.setColumnArchived('col', true)).called(1);
    verify(() => repository.setColumnArchived('col', false)).called(1);
    verifyNever(() => repository.deleteColumn('col'));
  });

  testWidgets('Người quan sát xem bảng nhưng không có nút hoặc cử chỉ ghi', (
    tester,
  ) async {
    final members = _Boards();
    final cards = _Cards();
    final columns = ColumnBloc(repository: _Columns());
    addTearDown(columns.close);
    addTearDown(cards.close);
    when(() => members.getCachedMembers('b')).thenReturn(const [
      BoardMember(id: 'm', boardId: 'b', userId: 'viewer', role: 'OBSERVER'),
    ]);
    when(() => members.fetchBoardMembers('b'))
        .thenAnswer((_) async => members.getCachedMembers('b')!);
    when(() => cards.state).thenReturn(
      const CardLoaded([
        KanbanCard(
          id: 'card',
          boardId: 'b',
          columnId: 'col',
          title: 'Thẻ thử',
          position: 1,
        ),
      ]),
    );
    columns.emit(
      const ColumnLoaded([
        BoardColumn(id: 'col', boardId: 'b', title: 'Cột thử', position: 1),
      ]),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: MultiBlocProvider(
          providers: [
            BlocProvider.value(value: columns),
            BlocProvider<CardBloc>.value(value: cards),
          ],
          child: BoardDetailScreen(
            board: const Board(id: 'b', title: 'Bảng', ownerId: 'owner'),
            memberRepository: members,
            currentUserId: 'viewer',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Thẻ thử'), findsOneWidget);
    expect(find.text('Thêm cột mới'), findsNothing);
    expect(find.text('Thêm thẻ'), findsNothing);
    expect(find.text('Mời'), findsNothing);
    expect(find.text('Thành viên'), findsOneWidget);
    expect(find.byTooltip('Quản lý nhãn'), findsNothing);
    expect(find.byType(LongPressDraggable<KanbanCard>), findsNothing);
    expect(find.byType(LongPressDraggable<BoardColumn>), findsNothing);
  });

  testWidgets('U12: Bảng mất quyền khóa cả hộp tạo cột đang mở', (
    tester,
  ) async {
    final repository = _Columns();
    final members = _Boards();
    final cards = _Cards();
    when(() => members.fetchBoardMembers('b')).thenAnswer((_) async => []);
    when(() => cards.state).thenReturn(const CardLoaded([]));
    when(() => repository.watchColumns('b')).thenAnswer(
      (_) => Stream.error(
        const PermissionFailure('Bạn không còn quyền truy cập bảng.'),
      ),
    );
    final columns = ColumnBloc(repository: repository);
    addTearDown(columns.close);
    columns.emit(const ColumnLoaded([]));
    await tester.pumpWidget(
      MaterialApp(
        home: MultiBlocProvider(
          providers: [
            BlocProvider<ColumnBloc>.value(value: columns),
            BlocProvider<CardBloc>.value(value: cards),
          ],
          child: BoardDetailScreen(
            board: const Board(
              id: 'b',
              title: 'Bảng',
              ownerId: 'owner',
              backgroundColor: '#FDE047',
            ),
            memberRepository: members,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thêm cột mới'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Không được tạo');
    columns.add(const ColumnFetchRequested('b', silent: true));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thêm cột'));
    await tester.pumpAndSettle();
    expect(find.text('Thêm cột mới'), findsNothing);
    expect(find.text('Bạn không còn quyền truy cập bảng.'), findsOneWidget);
    final message = find.text('Bạn không còn quyền truy cập bảng.');
    final foreground = DefaultTextStyle.of(tester.element(message)).style
        .merge(tester.widget<Text>(message).style)
        .color!;
    final gradient = tester
        .widgetList<Container>(find.byType(Container))
        .map((c) => c.decoration)
        .whereType<BoxDecoration>()
        .map((d) => d.gradient)
        .whereType<LinearGradient>()
        .first;
    final background = Color.lerp(
      gradient.colors.first,
      gradient.colors.last,
      .5,
    )!;
    final a = foreground.computeLuminance(), b = background.computeLuminance();
    expect(
      a > b ? (a + .05) / (b + .05) : (b + .05) / (a + .05),
      greaterThanOrEqualTo(4.5),
    );
    verifyNever(
      () => repository.createColumn(
        boardId: any(named: 'boardId'),
        title: any(named: 'title'),
        position: any(named: 'position'),
      ),
    );
    await tester.pumpWidget(const SizedBox());
    await cards.close();
  });
  for (final close in ['tạo', 'hủy', 'quay lại']) {
    testWidgets(
      'Hộp tạo cột: $close khi ô nhập có focus không dùng controller đã hủy',
      (tester) async {
        final repository = _Columns();
        final members = _Boards();
        final cards = _Cards();
        final saved = <BoardColumn>[];
        when(() => members.fetchBoardMembers('b')).thenAnswer((_) async => []);
        when(() => cards.state).thenReturn(const CardLoaded([]));
        when(() => repository.watchColumns('b'))
            .thenAnswer((_) => Stream.value(List.of(saved)));
        when(
          () => repository.createColumn(
            boardId: 'b',
            title: any(named: 'title'),
            position: any(named: 'position'),
          ),
        ).thenAnswer((call) async {
          final column = BoardColumn(
            id: 'column-${saved.length}',
            boardId: 'b',
            title: call.namedArguments[#title] as String,
            position: saved.length.toDouble(),
          );
          saved.add(column);
          return column;
        });
        final columns = ColumnBloc(repository: repository);
        addTearDown(columns.close);
        columns.emit(const ColumnLoaded([]));
        await tester.pumpWidget(
          MaterialApp(
            home: MultiBlocProvider(
              providers: [
                BlocProvider<ColumnBloc>.value(value: columns),
                BlocProvider<CardBloc>.value(value: cards),
              ],
              child: BoardDetailScreen(
                board: const Board(id: 'b', title: 'Bảng', ownerId: 'owner'),
                memberRepository: members,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Thêm cột mới'));
        await tester.pumpAndSettle();
        final input = find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        );
        await tester.enterText(input, '  Cột kiểm thử  ');
        expect(tester.testTextInput.isVisible, isTrue);
        if (close == 'tạo') {
          await tester.tap(find.text('Thêm cột'));
        } else if (close == 'hủy') {
          await tester.tap(find.text('Hủy'));
        } else {
          await tester.binding.handlePopRoute();
        }
        // Chạy từng khung hình lúc route đã pop nhưng animation đóng chưa xong.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 16));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(AlertDialog), findsNothing);
        if (close == 'tạo') {
          expect(saved.single.title, 'Cột kiểm thử');
          expect(find.text('Cột kiểm thử'), findsOneWidget);
        } else {
          expect(saved, isEmpty);
        }
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
        await cards.close();
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'RA-05E: App cung cấp builder xuyên Navigator, không khởi tạo SDK khi chưa mở route thật',
    (tester) async {
      final auth = _Auth();
      when(() => auth.checkCurrentSession()).thenAnswer((_) async => null);
      const board = Board(id: 'b', title: 'Bảng thử', ownerId: 'owner');
      Board? opened;
      await tester.pumpWidget(
        KanbanApp(
          authRepository: auth,
          boardRepository: _Boards(),
          boardDetailBuilder: (value) {
            opened = value;
            return Scaffold(appBar: AppBar(title: Text(value.title)));
          },
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => context.read<BoardDetailBuilder>()(board),
                  ),
                ),
                child: const Text('Mở bảng'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(opened, isNull);
      await tester.tap(find.text('Mở bảng'));
      await tester.pumpAndSettle();
      expect(opened, same(board));
      expect(find.text('Bảng thử'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Mở bảng'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
  test(
    'RA-05E: Màn hình không khởi tạo nguồn dữ liệu hoặc sở hữu BLoC route',
    () {
      final source = File(
        'lib/features/board/presentation/screens/board_detail_screen.dart',
      ).readAsStringSync();
      for (final symbol in [
        'BoardRepositoryImpl(',
        'CardRepositoryImpl(',
        'LabelRepositoryImpl(',
        'BoardRemoteDataSourceImpl(',
        '_columnBloc.close()',
      ]) {
        expect(source.contains(symbol), isFalse, reason: symbol);
      }
      expect(File('lib/app/board_detail_route.dart').existsSync(), isTrue);
    },
  );
}

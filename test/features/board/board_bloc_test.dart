import 'dart:async';
import 'dart:io';

import 'package:taks_management_kanban/core/database/app_database.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board_column.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/services.dart';
import 'package:mocktail/mocktail.dart';
import 'package:taks_management_kanban/core/errors/failures.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/board_bloc.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/board_event.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/board_state.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board.dart';
import 'package:taks_management_kanban/features/board/domain/repositories/board_repository.dart';
import 'package:taks_management_kanban/features/board/presentation/screens/dashboard_screen.dart';

class MockBoardRepository extends Mock implements BoardRepository {
  @override
  Stream<List<BoardColumn>> watchColumns(String boardId) =>
      Stream.fromFuture(fetchColumns(boardId));

  @override
  Stream<List<Board>> watchBoards() => Stream.fromFuture(fetchBoards());
}

void main() {
  test('Đọc lại bộ đếm cục bộ không tải danh sách qua mạng', () async {
    final repo = MockBoardRepository();
    when(() => repo.readCachedBoards()).thenAnswer(
      (_) async => const [
        Board(
          id: 'b',
          ownerId: 'u',
          title: 'Bảng',
          totalTasks: 1,
          doneTasks: 1,
        ),
      ],
    );
    final bloc = BoardBloc(repository: repo);
    bloc.emit(
      const BoardLoaded([
        Board(id: 'b', ownerId: 'u', title: 'Bảng', totalTasks: 1),
      ]),
    );
    bloc.add(const BoardFetchListRequested(silent: true, localOnly: true));
    await pumpEventQueue();
    expect((bloc.state as BoardLoaded).boards.single.doneTasks, 1);
    verify(() => repo.readCachedBoards()).called(1);
    verifyNever(() => repo.fetchBoards());
    await bloc.close();
  });
  test(
    'Dấu sao cập nhật state, tuần tự hóa hai lần bấm và lưu qua Repository',
    () async {
      final repo = MockBoardRepository();
      final gate = Completer<void>();
      when(() => repo.setStarred('star', true)).thenAnswer((_) => gate.future);
      when(() => repo.setStarred('star', false)).thenAnswer((_) async {});
      final bloc = BoardBloc(repository: repo);
      bloc.emit(
        const BoardLoaded([Board(id: 'star', ownerId: 'u', title: 'Bảng')]),
      );
      bloc.add(const BoardStarToggled('star'));
      await pumpEventQueue();
      expect((bloc.state as BoardLoaded).boards.single.isStarred, isTrue);
      bloc.add(const BoardStarToggled('star'));
      await pumpEventQueue();
      verifyNever(() => repo.setStarred('star', false));
      gate.complete();
      await pumpEventQueue();
      expect((bloc.state as BoardLoaded).boards.single.isStarred, isFalse);
      verify(() => repo.setStarred('star', true)).called(1);
      verify(() => repo.setStarred('star', false)).called(1);
      await bloc.close();
    },
  );

  test('Lỗi lưu dấu sao giữ danh sách và hoàn tác lựa chọn', () async {
    final repo = MockBoardRepository();
    when(() => repo.setStarred('star', true))
        .thenThrow(const FileSystemException('Không ghi được'));
    final bloc = BoardBloc(repository: repo);
    bloc.emit(
      const BoardLoaded([Board(id: 'star', ownerId: 'u', title: 'Bảng')]),
    );
    bloc.add(const BoardStarToggled('star'));
    await pumpEventQueue();
    expect((bloc.state as BoardLoaded).boards.single.isStarred, isFalse);
    expect((bloc.state as BoardLoaded).errorMessage, isNotNull);
    await bloc.close();
  });
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    // Phông Ahem của bộ kiểm thử có chiều rộng khác phông thiết bị.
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
  late MockBoardRepository mockRepository;
  late BoardBloc boardBloc;

  const testBoard = Board(
    id: 'board-uuid-1',
    title: 'Mobile App Redesign',
    description: 'Quy trinh phat trien app mobile',
    backgroundColor: '#6366F1',
    isPrivate: false,
    ownerId: 'user-uuid-123',
    totalTasks: 10,
    doneTasks: 4,
  );

  setUp(() {
    mockRepository = MockBoardRepository();
    boardBloc = BoardBloc(repository: mockRepository);
  });

  tearDown(() {
    boardBloc.close();
  });

  test(
    'BOARD-DELETE: Danh sách cùng số lượng nhưng khác bảng không bằng nhau',
    () {
      final other = testBoard.copyWith(id: 'board-other');
      expect(BoardLoaded([testBoard]), isNot(BoardLoaded([other])));
      expect(BoardLoaded([testBoard]), BoardLoaded([testBoard]));
      expect(
        BoardLoaded([testBoard]).hashCode,
        BoardLoaded([testBoard]).hashCode,
      );
    },
  );

  for (final succeeds in [true, false]) {
    testWidgets(
      'BOARD-DELETE: Dashboard chờ xác nhận xóa, thành công=$succeeds',
      (tester) async {
        final uiBloc = BoardBloc(repository: mockRepository);
        final response = Completer<void>();
        when(() => mockRepository.fetchBoards())
            .thenAnswer((_) async => [testBoard]);
        when(() => mockRepository.deleteBoard(testBoard.id))
            .thenAnswer((_) => response.future);
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(
              fontFamily: 'Roboto',
              fontFamilyFallback: const ['Roboto'],
            ),
            home: BlocProvider.value(
              value: uiBloc,
              child: DashboardScreen(currentUserId: testBoard.ownerId),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.longPress(find.text(testBoard.title));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ListTile, 'Xóa bảng'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ElevatedButton, 'Xóa bảng'));
        await tester.pumpAndSettle();
        expect(find.byType(SnackBar), findsNothing);
        expect(find.text(testBoard.title), findsOneWidget);
        if (succeeds) {
          response.complete();
        } else {
          response.completeError(
            const PermissionFailure('Không được phép xóa bảng.'),
          );
        }
        await tester.pumpAndSettle();
        if (succeeds) {
          expect(find.text(testBoard.title), findsNothing);
          expect(find.byType(SnackBar), findsNothing);
        } else {
          expect(find.text(testBoard.title), findsOneWidget);
          expect(find.byType(SnackBar), findsOneWidget);
          expect(find.text('Không được phép xóa bảng.'), findsOneWidget);
        }
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.runAsync(uiBloc.close);
      },
    );
  }

  test('BOARD-DELETE: Phản hồi tải cũ không đưa bảng đã xóa trở lại', () async {
    final response = Completer<List<Board>>();
    final started = Completer<void>();
    when(() => mockRepository.fetchBoards()).thenAnswer((_) {
      started.complete();
      return response.future;
    });
    when(() => mockRepository.deleteBoard(testBoard.id))
        .thenAnswer((_) async {});
    boardBloc.add(const BoardFetchListRequested());
    await started.future;
    final removed = boardBloc.stream.firstWhere(
      (s) => s is BoardLoaded && s.boards.isEmpty,
    );
    boardBloc.add(BoardDeleteRequested(testBoard.id));
    await removed;
    response.complete([testBoard]);
    await boardBloc.close();
    expect((boardBloc.state as BoardLoaded).boards, isEmpty);
  });

  test(
    'BOARD-DELETE: Xóa xong giữ bảng vừa tạo trong lúc chờ máy chủ',
    () async {
      final response = Completer<void>();
      final started = Completer<void>();
      final other = testBoard.copyWith(id: 'board-other', title: 'Bảng mới');
      when(() => mockRepository.fetchBoards())
          .thenAnswer((_) async => [testBoard]);
      final loaded = boardBloc.stream.firstWhere((s) => s is BoardLoaded);
      boardBloc.add(const BoardFetchListRequested());
      await loaded;
      when(() => mockRepository.deleteBoard(testBoard.id)).thenAnswer((_) {
        started.complete();
        return response.future;
      });
      when(
        () => mockRepository.createBoard(
          title: any(named: 'title'),
          description: any(named: 'description'),
          backgroundColor: any(named: 'backgroundColor'),
          isPrivate: any(named: 'isPrivate'),
        ),
      ).thenAnswer((_) async => other);
      boardBloc.add(BoardDeleteRequested(testBoard.id));
      await started.future;
      final created = boardBloc.stream.firstWhere(
        (s) => s is BoardLoaded && s.boards.any((b) => b.id == other.id),
      );
      boardBloc.add(const BoardCreateSubmitted(title: 'Bảng mới'));
      await created;
      response.complete();
      await boardBloc.close();
      expect((boardBloc.state as BoardLoaded).boards.map((b) => b.id), [
        other.id,
      ]);
    },
  );

  group('TC_BOARD_001: Lay danh sach va tao Bang Kanban moi', () {
    blocTest<BoardBloc, BoardState>(
      'OFF-BOARD: Kết quả tạo bảng tài khoản cũ không ghi đè Dashboard tài khoản mới',
      seed: () => const BoardLoaded([testBoard]),
      build: () {
        return boardBloc;
      },
      act: (bloc) async {
        var account = 'A';
        AppDatabase.instance.accountIdProvider = () => account;
        addTearDown(() => AppDatabase.instance.accountIdProvider = null);
        final response = Completer<Board>();
        when(
          () => mockRepository.createBoard(
            title: any(named: 'title'),
            description: any(named: 'description'),
            backgroundColor: any(named: 'backgroundColor'),
            isPrivate: any(named: 'isPrivate'),
          ),
        ).thenAnswer((_) => response.future);
        const boardB = Board(
          id: 'board-b',
          title: 'Bảng tài khoản B',
          ownerId: 'B',
        );
        when(() => mockRepository.fetchBoards())
            .thenAnswer((_) async => [boardB]);
        bloc.add(const BoardCreateSubmitted(title: 'Tạo từ A'));
        await Future<void>.delayed(Duration.zero);
        account = 'B';
        final loaded = bloc.stream.firstWhere(
          (state) =>
              state is BoardLoaded && state.boards.single.id == 'board-b',
        );
        bloc.add(const BoardFetchListRequested());
        await loaded;
        response.complete(testBoard);
      },
      expect: () => [
        const BoardLoading(),
        isA<BoardLoaded>().having(
          (s) => s.boards.single.id,
          'board',
          'board-b',
        ),
      ],
    );
    blocTest<BoardBloc, BoardState>(
      'OFF-BOARD: Lỗi tạo bảng không làm mất danh sách Dashboard',
      seed: () => const BoardLoaded([testBoard]),
      build: () {
        when(
          () => mockRepository.createBoard(
            title: any(named: 'title'),
            description: any(named: 'description'),
            backgroundColor: any(named: 'backgroundColor'),
            isPrivate: any(named: 'isPrivate'),
          ),
        ).thenThrow(const ServerFailure('Không thể lưu bảng.'));
        return boardBloc;
      },
      act: (bloc) => bloc.add(const BoardCreateSubmitted(title: 'Bảng mới')),
      expect: () => [
        const BoardLoaded([testBoard], errorMessage: 'Không thể lưu bảng.'),
      ],
    );
    blocTest<BoardBloc, BoardState>(
      'Phat ra [BoardLoading, BoardLoaded] khi lay thanh cong danh sach bang',
      build: () {
        when(() => mockRepository.fetchBoards())
            .thenAnswer((_) async => [testBoard]);
        return boardBloc;
      },
      act: (bloc) => bloc.add(const BoardFetchListRequested()),
      expect: () => [
        const BoardLoading(),
        const BoardLoaded([testBoard]),
      ],
      verify: (_) {
        verify(() => mockRepository.fetchBoards()).called(1);
      },
    );

    blocTest<BoardBloc, BoardState>(
      'Phat ra [BoardLoading, BoardFailureState] khi lay danh sach bang that bai',
      build: () {
        when(
          () => mockRepository.fetchBoards(),
        ).thenThrow(const ServerFailure('Lỗi kết nối tới hệ thống Supabase.'));
        return boardBloc;
      },
      act: (bloc) => bloc.add(const BoardFetchListRequested()),
      expect: () => [
        const BoardLoading(),
        const BoardFailureState('Lỗi kết nối tới hệ thống Supabase.'),
      ],
      verify: (_) {
        verify(() => mockRepository.fetchBoards()).called(1);
      },
    );

    blocTest<BoardBloc, BoardState>(
      'Phat ra [BoardLoading, BoardLoaded] khi tao bang moi thanh cong',
      build: () {
        when(
          () => mockRepository.createBoard(
            title: 'Mobile App Redesign',
            description: 'Quy trinh phat trien app mobile',
            backgroundColor: '#6366F1',
            isPrivate: false,
          ),
        ).thenAnswer((_) async => testBoard);
        return boardBloc;
      },
      act: (bloc) => bloc.add(
        const BoardCreateSubmitted(
          title: 'Mobile App Redesign',
          description: 'Quy trinh phat trien app mobile',
          backgroundColor: '#6366F1',
          isPrivate: false,
        ),
      ),
      expect: () => [
        const BoardLoading(),
        const BoardLoaded([testBoard], newlyCreatedBoard: testBoard),
      ],
      verify: (_) {
        verify(
          () => mockRepository.createBoard(
            title: 'Mobile App Redesign',
            description: 'Quy trinh phat trien app mobile',
            backgroundColor: '#6366F1',
            isPrivate: false,
          ),
        ).called(1);
      },
    );

    blocTest<BoardBloc, BoardState>(
      'Phat ra BoardLoaded voi danh sach da loai bo bang khi xoa bang thanh cong',
      build: () {
        when(() => mockRepository.deleteBoard('board-uuid-1'))
            .thenAnswer((_) async {});
        return boardBloc;
      },
      seed: () => const BoardLoaded([testBoard]),
      act: (bloc) => bloc.add(const BoardDeleteRequested('board-uuid-1')),
      expect: () => [const BoardLoaded([], deletedBoard: testBoard)],
      verify: (_) {
        verify(() => mockRepository.deleteBoard('board-uuid-1')).called(1);
      },
    );
  });
}

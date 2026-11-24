import 'package:taks_management_kanban/features/board/domain/entities/board.dart';
import 'package:taks_management_kanban/features/board/domain/ordering/fractional_indexing.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:taks_management_kanban/core/errors/failures.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/column_bloc.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/column_event.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/column_state.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board_column.dart';
import 'package:taks_management_kanban/features/board/domain/repositories/board_repository.dart';

class MockBoardRepository extends Mock implements BoardRepository {
  @override
  Stream<List<BoardColumn>> watchColumns(String boardId) =>
      Stream.fromFuture(fetchColumns(boardId));

  @override
  Stream<List<Board>> watchBoards() => Stream.fromFuture(fetchBoards());
}

void main() {
  late MockBoardRepository mockRepository;
  late ColumnBloc columnBloc;

  const testColumns = [
    BoardColumn(
      id: 'col-1',
      boardId: 'board-1',
      title: 'To Do',
      position: 1000.0,
    ),
    BoardColumn(
      id: 'col-2',
      boardId: 'board-1',
      title: 'In Progress',
      position: 2000.0,
    ),
    BoardColumn(
      id: 'col-3',
      boardId: 'board-1',
      title: 'Done',
      position: 3000.0,
    ),
  ];

  setUp(() {
    mockRepository = MockBoardRepository();
    columnBloc = ColumnBloc(repository: mockRepository);
  });

  tearDown(() {
    columnBloc.close();
  });

  group('TC_BOARD_002: Quan ly cot quy trinh Kanban', () {
    blocTest<ColumnBloc, ColumnState>(
      'U12: Làm mới nền vẫn phát lỗi mất quyền để khóa bảng',
      seed: () => const ColumnLoaded(testColumns),
      build: () {
        when(() => mockRepository.fetchColumns('board-1')).thenThrow(
          const PermissionFailure('Bạn không còn quyền truy cập bảng.'),
        );
        return columnBloc;
      },
      act: (bloc) =>
          bloc.add(const ColumnFetchRequested('board-1', silent: true)),
      expect: () => [
        isA<ColumnFailureState>().having(
          (s) => s.message,
          'lý do',
          'Bạn không còn quyền truy cập bảng.',
        ),
      ],
    );
    blocTest<ColumnBloc, ColumnState>(
      'RA-06K: Thả cột theo chỉ số nhận thứ tự local đã cam kết',
      seed: () => ColumnLoaded([
        testColumns[0].copyWith(position: 1),
        testColumns[1].copyWith(position: 1.0000000000000002),
        testColumns[2],
      ]),
      build: () {
        when(
          () => mockRepository.moveColumnAtIndex(
            boardId: 'board-1',
            columnId: 'col-3',
            index: 1,
          ),
        ).thenAnswer(
          (_) async => [
            const PositionAssignment('col-1', 100),
            const PositionAssignment('col-3', 200),
            const PositionAssignment('col-2', 300),
          ],
        );
        return columnBloc;
      },
      act: (bloc) => bloc.add(
        const ColumnMoved(
          columnId: 'col-3',
          targetIndex: 1,
          boardId: 'board-1',
        ),
      ),
      expect: () => [
        isA<ColumnLoaded>().having(
          (s) => s.columns.map((c) => c.id).toList(),
          'thứ tự lạc quan',
          ['col-1', 'col-3', 'col-2'],
        ),
        isA<ColumnLoaded>().having(
          (s) => s.columns.map((c) => c.position).toList(),
          'vị trí local',
          [100, 200, 300],
        ),
      ],
    );
    blocTest<ColumnBloc, ColumnState>(
      'Phat ra [ColumnLoading, ColumnLoaded] khi tai danh sach cot thanh cong',
      build: () {
        when(() => mockRepository.fetchColumns('board-1'))
            .thenAnswer((_) async => testColumns);
        return columnBloc;
      },
      act: (bloc) => bloc.add(const ColumnFetchRequested('board-1')),
      expect: () => [const ColumnLoading(), const ColumnLoaded(testColumns)],
      verify: (_) {
        verify(() => mockRepository.fetchColumns('board-1')).called(1);
      },
    );

    blocTest<ColumnBloc, ColumnState>(
      'Phat ra [ColumnLoading, ColumnFailureState] khi tai danh sach cot that bai',
      build: () {
        when(() => mockRepository.fetchColumns('board-1'))
            .thenThrow(const ServerFailure('Không thể tải danh sách cột.'));
        return columnBloc;
      },
      act: (bloc) => bloc.add(const ColumnFetchRequested('board-1')),
      expect: () => [
        const ColumnLoading(),
        const ColumnFailureState('Không thể tải danh sách cột.'),
      ],
      verify: (_) {
        verify(() => mockRepository.fetchColumns('board-1')).called(1);
      },
    );

    blocTest<ColumnBloc, ColumnState>(
      'Tao cot moi va tu dong kich hoat tai lai danh sach cot',
      build: () {
        when(
          () => mockRepository.createColumn(
            boardId: 'board-1',
            title: 'Review',
            position: 4000.0,
          ),
        ).thenAnswer(
          (_) async => const BoardColumn(
            id: 'col-4',
            boardId: 'board-1',
            title: 'Review',
            position: 4000.0,
          ),
        );
        when(() => mockRepository.fetchColumns('board-1'))
            .thenAnswer((_) async => testColumns);
        return columnBloc;
      },
      act: (bloc) => bloc.add(
        const ColumnCreateSubmitted(
          boardId: 'board-1',
          title: 'Review',
          position: 4000.0,
        ),
      ),
      expect: () => [const ColumnLoading(), const ColumnLoaded(testColumns)],
      verify: (_) {
        verify(
          () => mockRepository.createColumn(
            boardId: 'board-1',
            title: 'Review',
            position: 4000.0,
          ),
        ).called(1);
      },
    );

    blocTest<ColumnBloc, ColumnState>(
      'Doi ten cot va tu dong kich hoat tai lai danh sach cot',
      build: () {
        when(() => mockRepository.updateColumnTitle('col-1', 'Cần làm'))
            .thenAnswer((_) async {});
        when(() => mockRepository.fetchColumns('board-1'))
            .thenAnswer((_) async => testColumns);
        return columnBloc;
      },
      act: (bloc) => bloc.add(
        const ColumnUpdateTitleSubmitted(
          columnId: 'col-1',
          newTitle: 'Cần làm',
          boardId: 'board-1',
        ),
      ),
      expect: () => [const ColumnLoading(), const ColumnLoaded(testColumns)],
      verify: (_) {
        verify(() => mockRepository.updateColumnTitle('col-1', 'Cần làm'))
            .called(1);
        verify(() => mockRepository.fetchColumns('board-1')).called(1);
      },
    );

    blocTest<ColumnBloc, ColumnState>(
      'Xoa cot va tu dong kich hoat tai lai danh sach cot',
      build: () {
        when(() => mockRepository.deleteColumn('col-3'))
            .thenAnswer((_) async {});
        when(() => mockRepository.fetchColumns('board-1'))
            .thenAnswer((_) async => testColumns);
        return columnBloc;
      },
      act: (bloc) => bloc.add(
        const ColumnDeleteSubmitted(columnId: 'col-3', boardId: 'board-1'),
      ),
      expect: () => [const ColumnLoading(), const ColumnLoaded(testColumns)],
      verify: (_) {
        verify(() => mockRepository.deleteColumn('col-3')).called(1);
        verify(() => mockRepository.fetchColumns('board-1')).called(1);
      },
    );

    blocTest<ColumnBloc, ColumnState>(
      'Keo tha cot cap nhat vi tri tuc thi (Optimistic UI) va goi repository',
      seed: () => const ColumnLoaded(testColumns),
      build: () {
        when(
          () => mockRepository.updateColumnPosition(
            columnId: 'col-1',
            newPosition: 2500.0,
          ),
        ).thenAnswer((_) async {});
        return columnBloc;
      },
      act: (bloc) => bloc.add(
        const ColumnMoved(
          columnId: 'col-1',
          newPosition: 2500.0,
          boardId: 'board-1',
        ),
      ),
      expect: () => [
        predicate<ColumnState>((state) {
          if (state is ColumnLoaded) {
            final col = state.columns.firstWhere((c) => c.id == 'col-1');
            return col.position == 2500.0;
          }
          return false;
        }),
      ],
      verify: (_) {
        verify(
          () => mockRepository.updateColumnPosition(
            columnId: 'col-1',
            newPosition: 2500.0,
          ),
        ).called(1);
      },
    );

    blocTest<ColumnBloc, ColumnState>(
      'Khoi tao ColumnBloc voi initialColumns giu nguyen ColumnLoaded va khong phat ColumnLoading',
      build: () {
        when(() => mockRepository.fetchColumns('board-1'))
            .thenAnswer((_) async => testColumns);
        return ColumnBloc(
          repository: mockRepository,
          initialColumns: testColumns,
        );
      },
      act: (bloc) => bloc.add(const ColumnFetchRequested('board-1', silent: true)),
      expect: () => [const ColumnLoaded(testColumns)],
      verify: (_) {
        verify(() => mockRepository.fetchColumns('board-1')).called(1);
      },
    );
  });
}
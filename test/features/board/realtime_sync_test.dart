import 'dart:async';

import 'package:taks_management_kanban/features/board/domain/entities/board.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:taks_management_kanban/core/services/offline_sync_events.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/card_bloc.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/card_event.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/card_state.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/column_bloc.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/column_event.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/column_state.dart';
import 'package:taks_management_kanban/features/board/domain/entities/kanban_card.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board_column.dart';
import 'package:taks_management_kanban/features/board/domain/repositories/board_repository.dart';
import 'package:taks_management_kanban/features/board/domain/repositories/card_repository.dart';

class MockCardRepository extends Mock implements CardRepository {
  @override
  Stream<List<KanbanCard>> watchCards(String boardId) =>
      Stream.fromFuture(fetchCards(boardId));
}

class MockBoardRepository extends Mock implements BoardRepository {
  @override
  Stream<List<BoardColumn>> watchColumns(String boardId) =>
      Stream.fromFuture(fetchColumns(boardId));

  @override
  Stream<List<Board>> watchBoards() => Stream.fromFuture(fetchBoards());
}

void main() {
  late MockCardRepository mockCardRepository;
  late MockBoardRepository mockBoardRepository;

  const testCards = [
    KanbanCard(
      id: 'c1',
      columnId: 'col-1',
      boardId: 'b1',
      title: 'Thẻ 1',
      position: 1000.0,
    ),
    KanbanCard(
      id: 'c2',
      columnId: 'col-1',
      boardId: 'b1',
      title: 'Thẻ 2',
      position: 2000.0,
    ),
  ];

  const updatedTestCards = [
    KanbanCard(
      id: 'c1',
      columnId: 'col-1',
      boardId: 'b1',
      title: 'Thẻ 1 đã cập nhật',
      position: 1000.0,
    ),
    KanbanCard(
      id: 'c2',
      columnId: 'col-2',
      boardId: 'b1',
      title: 'Thẻ 2',
      position: 2000.0,
    ),
  ];

  const testColumns = [
    BoardColumn(id: 'col-1', boardId: 'b1', title: 'Cần làm', position: 1000.0),
    BoardColumn(
      id: 'col-2',
      boardId: 'b1',
      title: 'Đang làm',
      position: 2000.0,
    ),
  ];

  const updatedTestColumns = [
    BoardColumn(id: 'col-1', boardId: 'b1', title: 'Cần làm', position: 1000.0),
    BoardColumn(
      id: 'col-2',
      boardId: 'b1',
      title: 'Đang làm',
      position: 2000.0,
    ),
    BoardColumn(
      id: 'col-3',
      boardId: 'b1',
      title: 'Hoàn tất',
      position: 3000.0,
    ),
  ];

  setUp(() {
    mockCardRepository = MockCardRepository();
    mockBoardRepository = MockBoardRepository();
  });

  test('OFF-04: Phản hồi refresh đến khi đang kéo phải được hoãn', () async {
    final response = Completer<List<KanbanCard>>();
    when(() => mockCardRepository.fetchCards('b1'))
        .thenAnswer((_) => response.future);
    final bloc = CardBloc(repository: mockCardRepository);
    bloc.emit(const CardLoaded(testCards));
    bloc.add(const CardsFetchRequested('b1', silent: true));
    await pumpEventQueue();
    bloc.add(const CardDragStateChanged(true));
    await pumpEventQueue();
    response.complete(updatedTestCards);
    await pumpEventQueue();
    final result = bloc.state;
    await bloc.close();
    expect(result, const CardLoaded(testCards));
  });

  test('OFF-04: Phản hồi lượt tải trước không ghi đè lượt tải mới', () async {
    final first = Completer<List<KanbanCard>>();
    final second = Completer<List<KanbanCard>>();
    var calls = 0;
    when(() => mockCardRepository.fetchCards('b1'))
        .thenAnswer((_) => calls++ == 0 ? first.future : second.future);
    final bloc = CardBloc(repository: mockCardRepository);
    bloc.emit(const CardLoaded(testCards));
    bloc.add(const CardsFetchRequested('b1', silent: true));
    await pumpEventQueue();
    bloc.add(const CardsFetchRequested('b1', silent: true));
    await pumpEventQueue();
    second.complete(updatedTestCards);
    await pumpEventQueue();
    first.complete(testCards);
    await pumpEventQueue();
    final result = bloc.state;
    await bloc.close();
    expect(result, const CardLoaded(updatedTestCards));
  });

  group(
    'Kiểm thử Đồng bộ Thời gian thực & Chống xung đột Kéo-thả (CardBloc)',
    () {
      blocTest<CardBloc, CardState>(
        '1. Silent refresh phát ra CardLoaded trực tiếp không nháy loading',
        build: () {
          when(() => mockCardRepository.fetchCards('b1'))
              .thenAnswer((_) async => updatedTestCards);
          return CardBloc(repository: mockCardRepository);
        },
        seed: () => const CardLoaded(testCards),
        act: (bloc) => bloc.add(const CardsFetchRequested('b1', silent: true)),
        expect: () => [const CardLoaded(updatedTestCards)],
        verify: (_) {
          verify(() => mockCardRepository.fetchCards('b1')).called(1);
        },
      );

      test('2. Đang kéo thẻ (isDragging = true) hoãn đồng bộ và tự động tải bù khi thả tay (isDragging = false)', () async {
        when(() => mockCardRepository.fetchCards('b1'))
            .thenAnswer((_) async => updatedTestCards);

        final cardBloc = CardBloc(repository: mockCardRepository);
        cardBloc.emit(const CardLoaded(testCards));

        // 1. Bắt đầu kéo thẻ
        cardBloc.add(const CardDragStateChanged(true));
        await pumpEventQueue();
        expect(cardBloc.isDragging, isTrue);
        expect(cardBloc.hasPendingSync, isFalse);

        // 2. Nhận sự kiện đồng bộ từ Realtime khi đang giữ tay kéo
        cardBloc.add(const CardsFetchRequested('b1', silent: true));
        await pumpEventQueue();

        // Kiểm chứng: repository CHƯA được gọi, state không bị thay đổi đè lên phiên kéo
        verifyNever(() => mockCardRepository.fetchCards('b1'));
        expect(cardBloc.hasPendingSync, isTrue);
        expect(cardBloc.state, equals(const CardLoaded(testCards)));

        // 3. Người dùng thả thẻ (kết thúc phiên kéo)
        cardBloc.add(const CardDragStateChanged(false));
        await pumpEventQueue();

        // Kiểm chứng: Đã tự động kích hoạt tải bù và cập nhật state mới
        expect(cardBloc.isDragging, isFalse);
        expect(cardBloc.hasPendingSync, isFalse);
        verify(() => mockCardRepository.fetchCards('b1')).called(1);
        expect(cardBloc.state, equals(const CardLoaded(updatedTestCards)));

        await cardBloc.close();
      });

      test('3. CardBloc nhận tín hiệu chung và hủy nghe khi đóng', () async {
        when(() => mockCardRepository.fetchCards('b1'))
            .thenAnswer((_) async => testCards);
        final bloc = CardBloc(repository: mockCardRepository);
        bloc.add(const CardsFetchRequested('b1'));
        await pumpEventQueue();
        clearInteractions(mockCardRepository);
        OfflineSyncEvents.completions.add(null);
        await pumpEventQueue();
        verify(() => mockCardRepository.fetchCards('b1')).called(1);
        await bloc.close();
        OfflineSyncEvents.completions.add(null);
        await pumpEventQueue();
        verifyNever(() => mockCardRepository.fetchCards('b1'));
      });
    },
  );

  group('Kiểm thử Đồng bộ Thời gian thực trên Cột (ColumnBloc)', () {
    blocTest<ColumnBloc, ColumnState>(
      '4. Silent refresh cột phát ra ColumnLoaded không nháy ColumnLoading',
      build: () {
        when(() => mockBoardRepository.fetchColumns('b1'))
            .thenAnswer((_) async => updatedTestColumns);
        return ColumnBloc(repository: mockBoardRepository);
      },
      seed: () => const ColumnLoaded(testColumns),
      act: (bloc) => bloc.add(const ColumnsFetchRequested('b1', silent: true)),
      expect: () => [const ColumnLoaded(updatedTestColumns)],
      verify: (_) {
        verify(() => mockBoardRepository.fetchColumns('b1')).called(1);
      },
    );

    blocTest<ColumnBloc, ColumnState>(
      '5. Tải cột thông thường (silent = false) phát ra [ColumnLoading, ColumnLoaded]',
      build: () {
        when(() => mockBoardRepository.fetchColumns('b1'))
            .thenAnswer((_) async => testColumns);
        return ColumnBloc(repository: mockBoardRepository);
      },
      act: (bloc) => bloc.add(const ColumnFetchRequested('b1', silent: false)),
      expect: () => [const ColumnLoading(), const ColumnLoaded(testColumns)],
      verify: (_) {
        verify(() => mockBoardRepository.fetchColumns('b1')).called(1);
      },
    );

    test('6. ColumnBloc nhận tín hiệu chung và hủy nghe khi đóng', () async {
      when(() => mockBoardRepository.fetchColumns('b1'))
          .thenAnswer((_) async => testColumns);
      final bloc = ColumnBloc(repository: mockBoardRepository);
      bloc.add(const ColumnFetchRequested('b1'));
      await pumpEventQueue();
      clearInteractions(mockBoardRepository);
      OfflineSyncEvents.completions.add(null);
      await pumpEventQueue();
      verify(() => mockBoardRepository.fetchColumns('b1')).called(1);
      await bloc.close();
      OfflineSyncEvents.completions.add(null);
      await pumpEventQueue();
      verifyNever(() => mockBoardRepository.fetchColumns('b1'));
    });
  });
}

import 'package:bloc_test/bloc_test.dart';

import 'dart:async';

import 'package:taks_management_kanban/features/board/domain/ordering/fractional_indexing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:taks_management_kanban/core/errors/failures.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/card_bloc.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/card_event.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/card_state.dart';
import 'package:taks_management_kanban/features/board/domain/entities/kanban_card.dart';
import 'package:taks_management_kanban/features/board/domain/repositories/card_repository.dart';

class MockCardRepository extends Mock implements CardRepository {
  @override
  Stream<List<KanbanCard>> watchCards(String boardId) =>
      Stream.fromFuture(fetchCards(boardId));
}

class FakeKanbanCard extends Fake implements KanbanCard {}

void main() {
  setUpAll(() {
    registerFallbackValue(FakeKanbanCard());
  });

  late MockCardRepository mockRepository;
  late CardBloc cardBloc;

  const testCards = [
    KanbanCard(
      id: 'card-1',
      columnId: 'col-1',
      boardId: 'board-1',
      title: 'Thiết kế giao diện thẻ',
      position: 65536.0,
    ),
    KanbanCard(
      id: 'card-2',
      columnId: 'col-1',
      boardId: 'board-1',
      title: 'Tích hợp kéo thả thẻ',
      position: 131072.0,
    ),
  ];

  setUp(() {
    mockRepository = MockCardRepository();
    cardBloc = CardBloc(repository: mockRepository);
  });

  tearDown(() {
    cardBloc.close();
  });

  group('TC_CARD_BLOC_001: Quản lý Thẻ công việc & Kéo thả (CardBloc)', () {
    blocTest<CardBloc, CardState>(
      'U12: Làm mới nền vẫn phát lỗi mất quyền để ngừng sửa thẻ',
      seed: () => const CardLoaded(testCards),
      build: () {
        when(() => mockRepository.fetchCards('board-1')).thenThrow(
          const PermissionFailure('Bạn không còn quyền truy cập bảng.'),
        );
        return cardBloc;
      },
      act: (bloc) =>
          bloc.add(const CardsFetchRequested('board-1', silent: true)),
      expect: () => [
        isA<CardFailureState>().having(
          (s) => s.message,
          'lý do',
          'Bạn không còn quyền truy cập bảng.',
        ),
      ],
    );
    blocTest<CardBloc, CardState>(
      'RA-06K: Chèn theo chỉ số cập nhật lạc quan và nhận vị trí canonical',
      seed: () => CardLoaded([
        testCards[0].copyWith(position: 1),
        testCards[1].copyWith(position: 1.0000000000000002),
        const KanbanCard(
          id: 'm',
          boardId: 'board-1',
          columnId: 'col-2',
          title: 'Giữ tên',
          description: 'Giữ mô tả',
          position: 9,
        ),
      ]),
      build: () {
        when(
          () => mockRepository.moveCardAtIndex(
            boardId: 'board-1',
            cardId: 'm',
            targetColumnId: 'col-1',
            index: 1,
          ),
        ).thenAnswer(
          (_) async => [
            const PositionAssignment('card-1', 100),
            const PositionAssignment('m', 200),
            const PositionAssignment('card-2', 300),
          ],
        );
        return cardBloc;
      },
      act: (bloc) => bloc.add(
        const CardMoved(
          cardId: 'm',
          targetColumnId: 'col-1',
          targetIndex: 1,
          boardId: 'board-1',
        ),
      ),
      expect: () => [
        isA<CardLoaded>().having(
          (s) => s.cards.map((c) => c.position).toList(),
          'vị trí lạc quan',
          [65536, 131072, 196608],
        ),
        isA<CardLoaded>()
            .having(
              (s) => s.cards.map((c) => c.position).toList(),
              'vị trí local hiện tại',
              [100, 200, 300],
            )
            .having((s) => s.cards[1].description, 'mô tả', 'Giữ mô tả'),
      ],
    );

    blocTest<CardBloc, CardState>(
      'RA-06K: Phản hồi di chuyển cũ không đè thao tác mới',
      seed: () => const CardLoaded(testCards),
      build: () {
        final late = Completer<List<PositionAssignment>>();
        when(
          () => mockRepository.moveCardAtIndex(
            boardId: 'board-1',
            cardId: 'card-1',
            targetColumnId: 'col-1',
            index: 1,
          ),
        ).thenAnswer((_) => late.future);
        when(
          () => mockRepository.moveCardAtIndex(
            boardId: 'board-1',
            cardId: 'card-1',
            targetColumnId: 'col-1',
            index: 0,
          ),
        ).thenAnswer((_) async {
          scheduleMicrotask(
            () => late.complete([const PositionAssignment('card-1', 999999)]),
          );
          return [const PositionAssignment('card-1', 100)];
        });
        return cardBloc;
      },
      act: (bloc) async {
        bloc.add(
          const CardMoved(
            cardId: 'card-1',
            targetColumnId: 'col-1',
            targetIndex: 1,
            boardId: 'board-1',
          ),
        );
        await Future<void>.delayed(Duration.zero);
        bloc.add(
          const CardMoved(
            cardId: 'card-1',
            targetColumnId: 'col-1',
            targetIndex: 0,
            boardId: 'board-1',
          ),
        );
      },
      expect: () => [
        isA<CardLoaded>(),
        isA<CardLoaded>(),
        isA<CardLoaded>().having(
          (s) => s.cards.first.position,
          'vị trí mới',
          100,
        ),
      ],
    );
    blocTest<CardBloc, CardState>(
      'OFF-05: Trạng thái lạc quan giữ mô tả mới khi sửa tiêu đề từ bản cũ',
      seed: () =>
          CardLoaded([testCards.first.copyWith(description: 'Mô tả mới')]),
      build: () {
        when(() => mockRepository.updateCard(any(), base: any(named: 'base')))
            .thenAnswer((_) async {});
        return cardBloc;
      },
      act: (bloc) => bloc.add(
        CardUpdated(
          boardId: 'board-1',
          base: testCards.first,
          card: testCards.first.copyWith(title: 'Tiêu đề mới'),
        ),
      ),
      expect: () => [
        isA<CardLoaded>()
            .having((s) => s.cards.single.title, 'title', 'Tiêu đề mới')
            .having(
              (s) => s.cards.single.description,
              'description',
              'Mô tả mới',
            ),
      ],
      verify: (_) =>
          verify(() => mockRepository.updateCard(any(), base: testCards.first))
              .called(1),
    );
    blocTest<CardBloc, CardState>(
      '1. Phát ra [CardLoading, CardLoaded] khi tải danh sách thẻ thành công',
      build: () {
        when(() => mockRepository.fetchCards('board-1'))
            .thenAnswer((_) async => testCards);
        return cardBloc;
      },
      act: (bloc) => bloc.add(const CardsFetchRequested('board-1')),
      expect: () => [const CardLoading(), const CardLoaded(testCards)],
      verify: (_) {
        verify(() => mockRepository.fetchCards('board-1')).called(1);
      },
    );

    blocTest<CardBloc, CardState>(
      '2. Phát ra [CardLoading, CardFailureState] khi tải danh sách thẻ thất bại',
      build: () {
        when(() => mockRepository.fetchCards('board-1')).thenThrow(
          const ServerFailure('Không thể tải danh sách thẻ công việc.'),
        );
        return cardBloc;
      },
      act: (bloc) => bloc.add(const CardsFetchRequested('board-1')),
      expect: () => [
        const CardLoading(),
        const CardFailureState('Không thể tải danh sách thẻ công việc.'),
      ],
      verify: (_) {
        verify(() => mockRepository.fetchCards('board-1')).called(1);
      },
    );

    blocTest<CardBloc, CardState>(
      '3. Tạo thẻ nhanh và tự động kích hoạt tải lại danh sách thẻ',
      build: () {
        when(
          () => mockRepository.createCard(
            boardId: 'board-1',
            columnId: 'col-1',
            title: 'Thẻ mới',
            position: 196608.0,
          ),
        ).thenAnswer(
          (_) async => const KanbanCard(
            id: 'card-3',
            columnId: 'col-1',
            boardId: 'board-1',
            title: 'Thẻ mới',
            position: 196608.0,
          ),
        );
        when(() => mockRepository.fetchCards('board-1'))
            .thenAnswer((_) async => testCards);
        return cardBloc;
      },
      act: (bloc) => bloc.add(
        const CardQuickCreated(
          boardId: 'board-1',
          columnId: 'col-1',
          title: 'Thẻ mới',
          position: 196608.0,
        ),
      ),
      expect: () => [const CardLoading(), const CardLoaded(testCards)],
      verify: (_) {
        verify(
          () => mockRepository.createCard(
            boardId: 'board-1',
            columnId: 'col-1',
            title: 'Thẻ mới',
            position: 196608.0,
          ),
        ).called(1);
        verify(() => mockRepository.fetchCards('board-1')).called(1);
      },
    );

    blocTest<CardBloc, CardState>(
      '4. Kéo thả thẻ cập nhật vị trí tức thì (Optimistic UI) và gọi repository',
      seed: () => const CardLoaded(testCards),
      build: () {
        when(
          () => mockRepository.updateCardPosition(
            cardId: 'card-1',
            targetColumnId: 'col-2',
            newPosition: 98304.0,
          ),
        ).thenAnswer((_) async {});
        return cardBloc;
      },
      act: (bloc) => bloc.add(
        const CardMoved(
          cardId: 'card-1',
          targetColumnId: 'col-2',
          newPosition: 98304.0,
          boardId: 'board-1',
        ),
      ),
      expect: () => [
        // Optimistic UI: Card-1 ngay lập tức có columnId mới là 'col-2' và vị trí mới
        predicate<CardState>((state) {
          if (state is CardLoaded) {
            final moved = state.cards.firstWhere((c) => c.id == 'card-1');
            return moved.columnId == 'col-2' && moved.position == 98304.0;
          }
          return false;
        }),
      ],
      verify: (_) {
        verify(
          () => mockRepository.updateCardPosition(
            cardId: 'card-1',
            targetColumnId: 'col-2',
            newPosition: 98304.0,
          ),
        ).called(1);
      },
    );

    blocTest<CardBloc, CardState>(
      '5. Xóa thẻ công việc và tải lại danh sách thẻ',
      build: () {
        when(() => mockRepository.deleteCard('card-1'))
            .thenAnswer((_) async {});
        when(() => mockRepository.fetchCards('board-1'))
            .thenAnswer((_) async => [testCards[1]]);
        return cardBloc;
      },
      act: (bloc) =>
          bloc.add(const CardDeleted(cardId: 'card-1', boardId: 'board-1')),
      expect: () => [
        const CardLoading(),
        CardLoaded([testCards[1]]),
      ],
      verify: (_) {
        verify(() => mockRepository.deleteCard('card-1')).called(1);
        verify(() => mockRepository.fetchCards('board-1')).called(1);
      },
    );

    blocTest<CardBloc, CardState>(
      '6. Cập nhật thông tin chi tiết thẻ Optimistic UI và gọi repository updateCard',
      seed: () => const CardLoaded(testCards),
      build: () {
        when(() => mockRepository.updateCard(any())).thenAnswer((_) async {});
        return cardBloc;
      },
      act: (bloc) => bloc.add(
        CardUpdated(
          card: testCards[0].copyWith(
            title: 'Tiêu đề đã chỉnh sửa',
            isCompleted: true,
            description: 'Mô tả mới',
          ),
          boardId: 'board-1',
        ),
      ),
      expect: () => [
        predicate<CardState>((state) {
          if (state is CardLoaded) {
            final updated = state.cards.firstWhere((c) => c.id == 'card-1');
            return updated.title == 'Tiêu đề đã chỉnh sửa' &&
                updated.isCompleted == true &&
                updated.description == 'Mô tả mới';
          }
          return false;
        }),
      ],
      verify: (_) {
        verify(() => mockRepository.updateCard(any())).called(1);
      },
    );

    blocTest<CardBloc, CardState>(
      'Khoi tao CardBloc voi initialCards giu nguyen CardLoaded va khong phat CardLoading',
      build: () {
        when(() => mockRepository.fetchCards('board-1'))
            .thenAnswer((_) async => testCards);
        return CardBloc(
          repository: mockRepository,
          initialCards: testCards,
        );
      },
      act: (bloc) => bloc.add(const CardsFetchRequested('board-1', silent: true)),
      expect: () => [const CardLoaded(testCards)],
      verify: (_) {
        verify(() => mockRepository.fetchCards('board-1')).called(1);
      },
    );
  });
}
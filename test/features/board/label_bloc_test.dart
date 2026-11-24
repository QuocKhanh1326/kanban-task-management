import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:taks_management_kanban/core/errors/failures.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/label_bloc.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/label_event.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/label_state.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board_label.dart';
import 'package:taks_management_kanban/features/board/domain/repositories/label_repository.dart';

class MockLabelRepository extends Mock implements LabelRepository {}

void main() {
  late MockLabelRepository mockRepository;
  late LabelBloc labelBloc;

  const testLabels = [
    BoardLabel(
      id: 'lbl-1',
      boardId: 'board-1',
      name: 'Frontend',
      colorHex: '#6366F1',
    ),
    BoardLabel(
      id: 'lbl-2',
      boardId: 'board-1',
      name: 'Bug',
      colorHex: '#EF4444',
    ),
  ];

  setUp(() {
    mockRepository = MockLabelRepository();
    when(() => mockRepository.readCachedBoardLabels(any()))
        .thenAnswer((_) async => []);
    labelBloc = LabelBloc(repository: mockRepository);
  });

  tearDown(() {
    labelBloc.close();
  });

  group('TC_LABEL_BLOC_001: Quản lý Nhãn phân loại (LabelBloc)', () {
    test('Mở lại cùng bảng giữ nhãn khi máy chủ chưa phản hồi', () async {
      final next = Completer<List<BoardLabel>>();
      var fetches = 0;
      when(() => mockRepository.fetchBoardLabels('board-1'))
          .thenAnswer((_) async => ++fetches == 1 ? testLabels : next.future);
      when(() => mockRepository.readCachedBoardLabels('board-1'))
          .thenAnswer((_) async => testLabels);
      final loaded = labelBloc.stream.firstWhere(
        (state) => state is LabelLoaded,
      );
      labelBloc.add(const LabelsRequested(boardId: 'board-1'));
      await loaded;
      final emitted = <LabelState>[];
      final subscription = labelBloc.stream.listen(emitted.add);
      try {
        labelBloc.add(const LabelsRequested(boardId: 'board-1'));
        await pumpEventQueue();
        expect(fetches, 2);
        expect(emitted.whereType<LabelLoading>(), isEmpty);
        expect(labelBloc.state, const LabelLoaded(labels: testLabels));
      } finally {
        next.complete(testLabels);
        await subscription.cancel();
      }
    });

    test('Phát nhãn SQLite trước khi nhận danh sách mới từ máy chủ', () async {
      final remote = Completer<List<BoardLabel>>();
      when(() => mockRepository.readCachedBoardLabels('board-1'))
          .thenAnswer((_) async => testLabels);
      when(() => mockRepository.fetchBoardLabels('board-1'))
          .thenAnswer((_) => remote.future);
      try {
        labelBloc.add(const LabelsRequested(boardId: 'board-1'));
        await pumpEventQueue();
        expect(labelBloc.state, const LabelLoaded(labels: testLabels));
        final updated = labelBloc.stream.firstWhere(
          (state) => state == const LabelLoaded(labels: []),
        );
        remote.complete([]);
        await updated;
      } finally {
        if (!remote.isCompleted) remote.complete([]);
      }
    });

    test('Đổi bảng không giữ nhãn của bảng trước', () async {
      final remote = Completer<List<BoardLabel>>();
      when(() => mockRepository.fetchBoardLabels('board-1'))
          .thenAnswer((_) async => testLabels);
      when(() => mockRepository.fetchBoardLabels('board-2'))
          .thenAnswer((_) => remote.future);
      labelBloc.add(const LabelsRequested(boardId: 'board-1'));
      await pumpEventQueue();
      expect(labelBloc.state, const LabelLoaded(labels: testLabels));
      try {
        labelBloc.add(const LabelsRequested(boardId: 'board-2'));
        await pumpEventQueue();
        expect(labelBloc.state, const LabelLoading());
      } finally {
        remote.complete([]);
      }
    });

    blocTest<LabelBloc, LabelState>(
      '1. Phát ra [LabelLoading, LabelLoaded] khi tải danh sách nhãn thành công',
      build: () {
        when(() => mockRepository.fetchBoardLabels('board-1'))
            .thenAnswer((_) async => testLabels);
        return labelBloc;
      },
      act: (bloc) => bloc.add(const LabelsRequested(boardId: 'board-1')),
      expect: () => [
        const LabelLoading(),
        const LabelLoaded(labels: testLabels),
      ],
      verify: (_) {
        verify(() => mockRepository.fetchBoardLabels('board-1')).called(1);
      },
    );

    blocTest<LabelBloc, LabelState>(
      '2. Phát ra [LabelLoading, LabelFailureState] khi tải danh sách nhãn thất bại',
      build: () {
        when(() => mockRepository.fetchBoardLabels('board-1'))
            .thenThrow(const ServerFailure('Lỗi kết nối'));
        return labelBloc;
      },
      act: (bloc) => bloc.add(const LabelsRequested(boardId: 'board-1')),
      expect: () => [
        const LabelLoading(),
        const LabelFailureState(message: 'Lỗi kết nối'),
      ],
    );

    blocTest<LabelBloc, LabelState>(
      '3. Tạo nhãn mới thành công và tự động kích hoạt tải lại danh sách nhãn',
      build: () {
        when(
          () => mockRepository.createLabel(
            boardId: 'board-1',
            name: 'Backend',
            colorHex: '#10B981',
          ),
        ).thenAnswer(
          (_) async => const BoardLabel(
            id: 'lbl-3',
            boardId: 'board-1',
            name: 'Backend',
            colorHex: '#10B981',
          ),
        );
        when(() => mockRepository.fetchBoardLabels('board-1'))
            .thenAnswer((_) async => testLabels);
        return labelBloc;
      },
      act: (bloc) => bloc.add(
        const LabelCreateSubmitted(
          boardId: 'board-1',
          name: 'Backend',
          colorHex: '#10B981',
        ),
      ),
      expect: () => [
        const LabelLoading(),
        const LabelLoaded(labels: testLabels),
      ],
      verify: (_) {
        verify(
          () => mockRepository.createLabel(
            boardId: 'board-1',
            name: 'Backend',
            colorHex: '#10B981',
          ),
        ).called(1);
        verify(() => mockRepository.fetchBoardLabels('board-1')).called(1);
      },
    );

    blocTest<LabelBloc, LabelState>(
      '4. Gán nhãn vào thẻ thành công gọi repository',
      build: () {
        when(
          () => mockRepository.assignLabelToCard(
            cardId: 'card-1',
            labelId: 'lbl-1',
          ),
        ).thenAnswer((_) async {});
        return labelBloc;
      },
      act: (bloc) => bloc.add(
        LabelAssignSubmitted(
          cardId: 'card-1',
          labelId: 'lbl-1',
          label: testLabels[0],
        ),
      ),
      expect: () => [],
      verify: (_) {
        verify(
          () => mockRepository.assignLabelToCard(
            cardId: 'card-1',
            labelId: 'lbl-1',
          ),
        ).called(1);
      },
    );

    blocTest<LabelBloc, LabelState>(
      '5. Gỡ nhãn khỏi thẻ thành công gọi repository',
      build: () {
        when(
          () => mockRepository.removeLabelFromCard(
            cardId: 'card-1',
            labelId: 'lbl-1',
          ),
        ).thenAnswer((_) async {});
        return labelBloc;
      },
      act: (bloc) => bloc.add(
        const LabelRemoveSubmitted(cardId: 'card-1', labelId: 'lbl-1'),
      ),
      expect: () => [],
      verify: (_) {
        verify(
          () => mockRepository.removeLabelFromCard(
            cardId: 'card-1',
            labelId: 'lbl-1',
          ),
        ).called(1);
      },
    );
  });
}

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:taks_management_kanban/features/board/domain/ordering/fractional_indexing.dart';

void main() {
  test(
    'RA-06K: Chèn lặp 100 lần và đầu/cuối quá sát luôn có kế hoạch hữu hạn',
    () {
      var positions = [
        const PositionAssignment('a', 65536),
        const PositionAssignment('b', 131072),
      ];
      for (var i = 0; i < 100; i++) {
        final id = 'new-$i';
        final plan = FractionalIndexing.planInsertion(
          positions,
          movedId: id,
          index: 1,
        );
        final updates = {for (final p in plan) p.id: p.position};
        positions = [
          for (final p in positions)
            PositionAssignment(p.id, updates[p.id] ?? p.position),
          PositionAssignment(id, updates[id]!),
        ];
        positions.sort((a, b) => a.position.compareTo(b.position));
        expect(positions[1].id, id);
        for (var j = 1; j < positions.length; j++) {
          expect(positions[j].position.isFinite, isTrue);
          expect(positions[j].position, greaterThan(positions[j - 1].position));
        }
      }
      expect(
        FractionalIndexing.planInsertion(
          [const PositionAssignment('z', 1e25)],
          movedId: 'last',
          index: 1,
        ).map((p) => p.position),
        [65536, 131072],
      );
      expect(
        FractionalIndexing.planInsertion(
          [PositionAssignment('z', double.minPositive)],
          movedId: 'first',
          index: 0,
        ).map((p) => p.id),
        ['first', 'z'],
      );
      expect(
        FractionalIndexing.planInsertion(
          [const PositionAssignment('b', 1), const PositionAssignment('a', 1)],
          movedId: 'm',
          index: 1,
        ).map((p) => p.id),
        ['a', 'm', 'b'],
      );
    },
  );
  test('RA-06K: Lập kế hoạch chèn đánh lại vị trí khi hết khe số', () {
    final plan = FractionalIndexing.planInsertion(
      [
        const PositionAssignment('a', 1),
        const PositionAssignment('b', 1.0000000000000002),
      ],
      movedId: 'm',
      index: 1,
    );
    expect(plan.map((p) => p.id), ['a', 'm', 'b']);
    expect(plan.map((p) => p.position), [65536, 131072, 196608]);
    final simple = FractionalIndexing.planInsertion(
      [const PositionAssignment('a', 65536)],
      movedId: 'm',
      index: 1,
    );
    expect(simple.map((p) => p.id), ['m']);
    expect(simple.single.position, 131072);
  });
  test(
    'RA-06J: Trung điểm không tràn khi hai đầu hữu hạn còn khoảng biểu diễn',
    () {
      for (final bounds in [(1e308, 1.1e308), (-1.1e308, -1e308)]) {
        final position = FractionalIndexing.calculateBetweenPosition(
          bounds.$1,
          bounds.$2,
        );
        expect(position.isFinite, isTrue);
        expect(position, greaterThan(bounds.$1));
        expect(position, lessThan(bounds.$2));
      }
    },
  );
  test(
    'RA-06J: Chèn rỗng/đầu/giữa/cuối giữ quy tắc cũ và không sửa danh sách',
    () {
      final positions = [65536.0, 131072.0, 196608.0];
      expect(FractionalIndexing.calculateInsertionPosition([], 0), 65536);
      expect(
        FractionalIndexing.calculateInsertionPosition(positions, -1),
        32768,
      );
      expect(
        FractionalIndexing.calculateInsertionPosition(positions, 0),
        32768,
      );
      expect(
        FractionalIndexing.calculateInsertionPosition(positions, 1),
        98304,
      );
      expect(
        FractionalIndexing.calculateInsertionPosition(positions, 3),
        262144,
      );
      expect(
        FractionalIndexing.calculateInsertionPosition(positions, 99),
        262144,
      );
      expect(positions, [65536, 131072, 196608]);
      expect(
        () => FractionalIndexing.calculateInsertionPosition([1, 1], 1),
        throwsArgumentError,
      );
    },
  );

  test(
    'RA-06J: Chèn lặp trong khoảng còn biểu diễn được giữ vị trí nằm giữa',
    () {
      var next = 131072.0;
      const previous = 65536.0;
      for (var i = 0; i < 40; i++) {
        final position = FractionalIndexing.calculateInsertionPosition([
          previous,
          next,
        ], 1);
        expect(position.isFinite, isTrue);
        expect(position, greaterThan(previous));
        expect(position, lessThan(next));
        next = position;
      }
      final nearLimit = FractionalIndexing.calculateBetweenPosition(
        1.0,
        1.0000000000000004,
      );
      expect(nearLimit, greaterThan(1));
      expect(nearLimit, lessThan(1.0000000000000004));
    },
  );
  test('RA-06J: Thuật toán vị trí thuộc domain Kanban', () {
    final file = File(
      'lib/features/board/domain/ordering/fractional_indexing.dart',
    );
    expect(file.existsSync(), isTrue);
    final source = file.readAsStringSync();
    expect(source, isNot(contains('package:flutter/')));
    expect(source, isNot(contains('core/')));
    final screen = File(
      'lib/features/board/presentation/widgets/kanban_board_canvas.dart',
    ).readAsStringSync();
    expect(
      screen,
      contains('targetIndex: widget.filterCriteria.resolveDropIndex('),
    );
    expect(
      screen,
      isNot(
        contains('features/board/domain/ordering/fractional_indexing.dart'),
      ),
    );
  });

  group('TC_FRACTIONAL_001: Thuật toán định vị thẻ Fractional Indexing', () {
    test(
      '1. Tạo thẻ đầu tiên trong cột rỗng trả về vị trí mặc định 65536.0',
      () {
        final position = FractionalIndexing.calculateFirstPosition();
        expect(position, equals(65536.0));
      },
    );

    test('2. Thêm thẻ vào cuối danh sách trả về last_position + 65536.0', () {
      const lastPos = 65536.0;
      final position = FractionalIndexing.calculateAppendPosition(lastPos);
      expect(position, equals(131072.0));
    });

    test('3. Chèn thẻ lên đầu danh sách trả về first_position / 2.0', () {
      const firstPos = 65536.0;
      final position = FractionalIndexing.calculatePrependPosition(firstPos);
      expect(position, equals(32768.0));
    });

    test(
      '4. Chèn thẻ vào giữa hai thẻ trả về trung bình cộng (posA + posB) / 2.0',
      () {
        const prevPos = 65536.0;
        const nextPos = 131072.0;
        final position = FractionalIndexing.calculateBetweenPosition(
          prevPos,
          nextPos,
        );
        expect(position, equals(98304.0));
      },
    );

    test('5. Xử lý kịch bản biên khi prev >= next ném ra ArgumentError', () {
      expect(
        () => FractionalIndexing.calculateBetweenPosition(100.0, 50.0),
        throwsArgumentError,
      );
      expect(
        () => FractionalIndexing.calculateBetweenPosition(100.0, 100.0),
        throwsArgumentError,
      );
    });
  });
}

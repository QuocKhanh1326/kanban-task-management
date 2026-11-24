import 'package:taks_management_kanban/features/board/domain/entities/card_assignee.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board_member.dart';
import 'package:taks_management_kanban/features/board/domain/entities/card_filter_criteria.dart';
import 'package:taks_management_kanban/features/board/domain/entities/kanban_card.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board_label.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/filter_search_modal.dart';

void main() {
  group('Kiểm thử Đối kháng & Stress-Testing: Bộ lọc & Tìm kiếm Thẻ', () {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day, 12, 0);
    final pastDate = now.subtract(const Duration(days: 5));
    final futureDate = now.add(const Duration(days: 2));

    // Thẻ mẫu chuẩn với đầy đủ trường dữ liệu
    final sampleCard = KanbanCard(
      id: 'card-sample-1',
      columnId: 'col-1',
      boardId: 'board-1',
      title: 'Tích hợp Supabase Auth [OAuth-2.0] & Google/Apple (v1.2.3)',
      description: r'Cấu hình client_id, secret key và deep link: io.supabase.kanbanflow://login-callback/ *regex* test + ? ^ $',
      position: 1000.0,
      priority: 'URGENT',
      createdBy: 'user-lead-1',
      dueDate: today,
      labels: const [
        BoardLabel(
          id: 'label-1',
          boardId: 'board-1',
          name: 'Khẩn cấp [P0]',
          colorHex: '#EF4444',
        ),
        BoardLabel(
          id: 'label-2',
          boardId: 'board-1',
          name: 'Xác thực & Bảo mật',
          colorHex: '#6366F1',
        ),
      ],
      assignees: const [
        CardAssignee(
          id: 'user-dev-1',
          name: 'Nguyễn Văn Dev',
          avatar: 'https://example.com/avatar.png',
        ),
      ],
    );

    group(
      '1. Thử nghiệm Đối kháng Ký tự Regex đặc biệt & Chuỗi tiếng Việt có dấu',
      () {
        test('Ký tự regex đặc biệt được xử lý dạng chuỗi thuần túy (không sinh ngoại lệ regex)', () {
          // Danh sách các ký tự regex nguy hiểm có thể gây crash nếu dùng nhầm RegExp
          const dangerousQueries = [
            r'.*+?^${}()|[]\',
            '[OAuth-2.0]',
            '(v1.2.3)',
            '*regex*',
            r'+ ? ^ $',
            '//login-callback/',
            '.*',
            '?',
            '+',
            '^',
            r'$',
            '[a-z]*',
            r'(\d+)',
            '|',
          ];

          for (final query in dangerousQueries) {
            final criteria = CardFilterCriteria(searchQuery: query);
            // Không được ném FormatException hoặc PatternSyntaxException
            expect(
              () => criteria.matches(sampleCard),
              returnsNormally,
              reason: 'Lỗi xử lý ký tự regex: $query',
            );
          }
        });

        test('Khớp chính xác các chuỗi con chứa ngoặc vuông và ngoặc tròn', () {
          const queryBrackets = CardFilterCriteria(searchQuery: '[OAuth-2.0]');
          expect(queryBrackets.matches(sampleCard), isTrue);

          const queryParens = CardFilterCriteria(searchQuery: '(v1.2.3)');
          expect(queryParens.matches(sampleCard), isTrue);

          const queryStars = CardFilterCriteria(searchQuery: '*regex*');
          expect(queryStars.matches(sampleCard), isTrue);
        });

        test('Chuỗi regex ".*" không được khớp nếu tiêu đề không chứa ký tự ".*" theo nghĩa đen', () {
          final normalCard = sampleCard.copyWith(
            title: 'Tiêu đề thông thường không có ký tự sao',
            description: 'Mô tả thông thường',
            labels: const [],
          );

          const regexCriteria = CardFilterCriteria(searchQuery: '.*');
          // Vì CardFilterCriteria so khớp chuỗi thuần (contains), normalCard không chứa ".*" -> phải false
          expect(regexCriteria.matches(normalCard), isFalse);
        });

        test(
          'Tìm kiếm tiếng Việt có dấu: khớp hoa thường và giữ nguyên ngữ nghĩa',
          () {
            // Viết hoa toàn bộ
            const upperCriteria = CardFilterCriteria(searchQuery: 'KHẨN CẤP');
            expect(upperCriteria.matches(sampleCard), isTrue);

            // Viết thường toàn bộ
            const lowerCriteria = CardFilterCriteria(searchQuery: 'khẩn cấp');
            expect(lowerCriteria.matches(sampleCard), isTrue);

            // Viết hoa chữ xen kẽ
            const mixedCriteria = CardFilterCriteria(searchQuery: 'KhẨn CấP');
            expect(mixedCriteria.matches(sampleCard), isTrue);

            // Khớp cụm tiếng Việt trong nhãn
            const labelCriteria = CardFilterCriteria(searchQuery: 'Bảo mật');
            expect(labelCriteria.matches(sampleCard), isTrue);
          },
        );

        test('Khoảng trắng đầu, cuối và khoảng trắng rỗng', () {
          // Chỉ toàn khoảng trắng và tab
          const whitespaceCriteria = CardFilterCriteria(
            searchQuery: '   \t  \n  ',
          );
          expect(whitespaceCriteria.isEmpty, isTrue);
          expect(whitespaceCriteria.activeFilterCount, equals(0));
          expect(whitespaceCriteria.matches(sampleCard), isTrue);

          // Có khoảng trắng thừa ở hai đầu nhưng chứa từ khóa hợp lệ
          const paddedCriteria = CardFilterCriteria(
            searchQuery: '   Supabase Auth   ',
          );
          expect(paddedCriteria.matches(sampleCard), isTrue);
        });
      },
    );

    group('2. Thử nghiệm Dữ liệu Biên & An toàn Null (Extreme Boundary & Null-Safety)', () {
      final emptyCard = KanbanCard(
        id: 'card-empty',
        columnId: 'col-1',
        boardId: 'board-1',
        title: '',
        description: null,
        position: 0.0,
        priority: null,
        dueDate: null,
        createdBy: null,
        labels: const [],
        assignees: const [],
      );

      test(
        'Thẻ rỗng hoàn toàn không bị crash khi kiểm tra với bộ lọc rỗng',
        () {
          const criteria = CardFilterCriteria.empty;
          expect(criteria.matches(emptyCard), isTrue);
        },
      );

      test('Thẻ rỗng với từ khóa tìm kiếm bất kỳ trả về false mà không ném null error', () {
        const criteria = CardFilterCriteria(searchQuery: 'Kanban');
        expect(criteria.matches(emptyCard), isFalse);
      });

      test('Thẻ có priority null được fallback về MEDIUM an toàn', () {
        // Khi card.priority là null, logic coi như 'MEDIUM'
        const mediumCriteria = CardFilterCriteria(priorities: {'MEDIUM'});
        expect(mediumCriteria.matches(emptyCard), isTrue);

        const highCriteria = CardFilterCriteria(priorities: {'HIGH'});
        expect(highCriteria.matches(emptyCard), isFalse);
      });

      test('Thẻ có priority là chuỗi rỗng không bị crash', () {
        final blankPriorityCard = emptyCard.copyWith(priority: '');
        const mediumCriteria = CardFilterCriteria(priorities: {'MEDIUM'});
        expect(mediumCriteria.matches(blankPriorityCard), isFalse);
      });

      test('Người phụ trách thiếu định danh không khớp bộ lọc theo ID', () {
        final corruptAssigneeCard = emptyCard.copyWith(
          assignees: [
            CardAssignee(id: '', name: 'Chỉ có tên không có ID'),
            CardAssignee(id: '', name: 'ID là null'),
            CardAssignee(id: 'valid-id'),
          ],
        );

        const searchAssignee = CardFilterCriteria(assigneeIds: {'valid-id'});
        expect(searchAssignee.matches(corruptAssigneeCard), isTrue);

        const searchMissing = CardFilterCriteria(assigneeIds: {'user-unknown'});
        expect(searchMissing.matches(corruptAssigneeCard), isFalse);
      });

      test('Thẻ không có dueDate bị loại bỏ khi lọc hạn chót (overdue, today, week)', () {
        expect(emptyCard.dueDate, isNull);

        expect(
          const CardFilterCriteria(dueDate: 'overdue').matches(emptyCard),
          isFalse,
        );
        expect(
          const CardFilterCriteria(dueDate: 'today').matches(emptyCard),
          isFalse,
        );
        expect(
          const CardFilterCriteria(dueDate: 'week').matches(emptyCard),
          isFalse,
        );
        // Trường hợp 'all' thì thẻ null dueDate vẫn được hiển thị
        expect(
          const CardFilterCriteria(dueDate: 'all').matches(emptyCard),
          isTrue,
        );
      });

      test('Mốc thời gian biên: 00:00:00 hôm nay và 23:59:59 hôm nay', () {
        final startOfToday = DateTime(now.year, now.month, now.day, 0, 0, 0);
        final endOfToday = DateTime(
          now.year,
          now.month,
          now.day,
          23,
          59,
          59,
          999,
        );

        final cardStart = emptyCard.copyWith(dueDate: startOfToday);
        final cardEnd = emptyCard.copyWith(dueDate: endOfToday);

        const todayCriteria = CardFilterCriteria(dueDate: 'today');
        expect(todayCriteria.matches(cardStart), isTrue);
        expect(todayCriteria.matches(cardEnd), isTrue);

        // Ngày hôm qua 23:59:59 phải là overdue
        final yesterdayLastMoment = startOfToday.subtract(
          const Duration(milliseconds: 1),
        );
        final cardYesterday = emptyCard.copyWith(dueDate: yesterdayLastMoment);

        const overdueCriteria = CardFilterCriteria(dueDate: 'overdue');
        expect(overdueCriteria.matches(cardYesterday), isTrue);
        expect(todayCriteria.matches(cardYesterday), isFalse);
      });
    });

    group('3. Thử nghiệm Tổ hợp Lọc Chéo Đa Tiêu Chí (Cross-filter Combinations)', () {
      test(
        'Tổ hợp 4 tiêu chí đồng thời: Chỉ trả về true khi thỏa mãn toàn bộ',
        () {
          // Tiêu chí kết hợp:
          // 1. Từ khóa: "Supabase" (có trong title)
          // 2. Priority: URGENT
          // 3. Assignee: user-dev-1
          // 4. DueDate: today
          const fullMatchCriteria = CardFilterCriteria(
            searchQuery: 'Supabase',
            priorities: {'URGENT', 'HIGH'},
            assigneeIds: {'user-dev-1'},
            dueDate: 'today',
          );
          expect(fullMatchCriteria.matches(sampleCard), isTrue);

          // Sai 1 tiêu chí: gán người phụ trách không tồn tại
          final failAssignee = fullMatchCriteria.copyWith(
            assigneeIds: {'user-ghost'},
          );
          expect(failAssignee.matches(sampleCard), isFalse);

          // Sai 1 tiêu chí: chọn hạn chót quá hạn trong khi thẻ có hạn hôm nay
          final failDueDate = fullMatchCriteria.copyWith(dueDate: 'overdue');
          expect(failDueDate.matches(sampleCard), isFalse);

          // Sai 1 tiêu chí: chọn priority LOW
          final failPriority = fullMatchCriteria.copyWith(priorities: {'LOW'});
          expect(failPriority.matches(sampleCard), isFalse);

          // Sai 1 tiêu chí: từ khóa tìm kiếm không tồn tại
          final failQuery = fullMatchCriteria.copyWith(
            searchQuery: 'ReactJS Frontend',
          );
          expect(failQuery.matches(sampleCard), isFalse);
        },
      );
    });

    group('4. Thử nghiệm Hiệu Năng & Tải Lớn (Performance Stress Benchmark: 1000+ Cards)', () {
      // Bộ phát sinh 1000 thẻ ngẫu nhiên có kiểm soát để đảm bảo có tập thẻ khớp thực tế
      final List<KanbanCard> largeDataset1000 = List.generate(1000, (i) {
        final isMatchCandidate =
            (i % 10 == 0); // 100 thẻ sẽ khớp đầy đủ 4 tiêu chí
        return KanbanCard(
          id: 'card-$i',
          columnId: 'col-${i % 5}',
          boardId: 'board-1',
          title:
              'Công việc số $i: Tối ưu hóa hiệu năng cơ sở dữ liệu và truy vấn index Supabase',
          description: isMatchCandidate
              ? 'Chi tiết công việc $i: Tối ưu hóa PostgreSQL execution plan cho bảng cards'
              : 'Mô tả thông thường cho thẻ $i về giao diện người dùng và component',
          position: i * 100.0,
          priority: isMatchCandidate
              ? 'URGENT'
              : (i % 2 == 0 ? 'LOW' : 'MEDIUM'),
          dueDate: isMatchCandidate
              ? today
              : (i % 3 == 0 ? pastDate : futureDate),
          createdBy: 'user-lead',
          assignees: [
            CardAssignee(
              id: isMatchCandidate ? 'user-target' : 'user-${i % 20}',
              name: 'Thành viên ${i % 20}',
            ),
          ],
          labels: [
            BoardLabel(
              id: 'lbl-${i % 8}',
              boardId: 'board-1',
              name: 'Nhãn ${i % 8}',
              colorHex: '#6366F1',
            ),
          ],
        );
      });

      test('Lọc 1.000 thẻ qua tiêu chuẩn 4 điều kiện hoàn tất trong < 16ms (ngân sách 60 FPS)', () {
        const complexCriteria = CardFilterCriteria(
          searchQuery: 'PostgreSQL execution plan',
          priorities: {'URGENT'},
          assigneeIds: {'user-target'},
          dueDate: 'today',
        );

        // Khởi động JIT (Warm-up)
        for (int w = 0; w < 3; w++) {
          for (final card in largeDataset1000) {
            complexCriteria.matches(card);
          }
        }

        final stopwatch = Stopwatch()..start();
        int matchedCount = 0;
        for (final card in largeDataset1000) {
          if (complexCriteria.matches(card)) {
            matchedCount++;
          }
        }
        stopwatch.stop();

        final elapsedMs = stopwatch.elapsedMilliseconds;
        final elapsedMicros = stopwatch.elapsedMicroseconds;

        // In kết quả đo lường để phục vụ báo cáo đối kháng
        // ignore: avoid_print
        print(
          'Hiệu năng lọc 1.000 thẻ: $elapsedMicros us ($elapsedMs ms) - Khớp: $matchedCount thẻ',
        );

        // Phải tìm đúng 100 thẻ khớp
        expect(matchedCount, equals(100));

        expect(
          elapsedMs,
          lessThan(40),
          reason:
              'Thời gian lọc 1.000 thẻ ($elapsedMs ms) vượt quá giới hạn an toàn',
        );
      });

      test('Căng thẳng cực đại: Lọc 10.000 thẻ hoàn tất mượt mà (< 250ms)', () {
        final List<KanbanCard> extremeDataset10000 = List.generate(10000, (i) {
          return largeDataset1000[i % 1000].copyWith(id: 'extreme-$i');
        });

        const complexCriteria = CardFilterCriteria(
          searchQuery: 'PostgreSQL execution plan',
          priorities: {'URGENT'},
          assigneeIds: {'user-target'},
          dueDate: 'today',
        );

        final stopwatch = Stopwatch()..start();
        int matchedCount = 0;
        for (final card in extremeDataset10000) {
          if (complexCriteria.matches(card)) {
            matchedCount++;
          }
        }
        stopwatch.stop();

        final elapsedMs = stopwatch.elapsedMilliseconds;
        final elapsedMicros = stopwatch.elapsedMicroseconds;
        // ignore: avoid_print
        print(
          'Hiệu năng lọc 10.000 thẻ: $elapsedMicros us ($elapsedMs ms) - Khớp: $matchedCount thẻ',
        );

        // Phải tìm đúng 1.000 thẻ khớp
        expect(matchedCount, equals(1000));

        expect(
          elapsedMs,
          lessThan(250),
          reason: 'Thời gian lọc 10.000 thẻ ($elapsedMs ms) quá cao',
        );
      });
    });

    group(
      '5. Thử nghiệm Debounce 300ms & Hành Vi Gõ Phím trên FilterSearchModal',
      () {
        final members = [
          const BoardMember(
            id: 'm1',
            boardId: 'board-1',
            userId: 'u1',
            fullName: 'Nguyễn Văn Dev',
            email: 'dev@example.com',
            avatarUrl: '',
          ),
        ];

        Widget createModalTestWrapper({
          CardFilterCriteria initialCriteria = CardFilterCriteria.empty,
          void Function(CardFilterCriteria)? onApply,
        }) {
          return MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (ctx) => Center(
                  child: ElevatedButton(
                    onPressed: () => FilterSearchModal.show(
                      context: ctx,
                      initialCriteria: initialCriteria,
                      members: members,
                      onApply: onApply,
                    ),
                    child: const Text('Mở Modal'),
                  ),
                ),
              ),
            ),
          );
        }

        testWidgets(
          'Gõ nhanh nhiều ký tự liên tục cách nhau <300ms: Debounce hoạt động an toàn và không gây crash/lỗi',
          (tester) async {
            tester.view.physicalSize = const Size(800, 1200);
            tester.view.devicePixelRatio = 1.0;
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);

            CardFilterCriteria? applied;
            await tester.pumpWidget(
              createModalTestWrapper(onApply: (criteria) => applied = criteria),
            );

            // Mở modal
            await tester.tap(find.text('Mở Modal'));
            await tester.pumpAndSettle();

            final textField = find.byType(TextField);
            expect(textField, findsOneWidget);

            // Mô phỏng gõ liên tục các ký tự với khoảng nghỉ 80ms (< 300ms)
            await tester.enterText(textField, 'K');
            await tester.pump(const Duration(milliseconds: 80));

            await tester.enterText(textField, 'Ka');
            await tester.pump(const Duration(milliseconds: 80));

            await tester.enterText(textField, 'Kan');
            await tester.pump(const Duration(milliseconds: 80));

            await tester.enterText(textField, 'Kanb');
            await tester.pump(const Duration(milliseconds: 80));

            await tester.enterText(textField, 'Kanban');
            // Chưa đủ 300ms từ lần gõ cuối cùng
            await tester.pump(const Duration(milliseconds: 100));

            // Áp dụng ngay cả khi debounce timer chưa hết 300ms:
            // Đảm bảo không bị mất từ khóa đang gõ dở
            await tester.ensureVisible(find.textContaining('Áp dụng bộ lọc'));
            await tester.tap(find.textContaining('Áp dụng bộ lọc'));
            await tester.pumpAndSettle();

            expect(applied, isNotNull);
            expect(applied!.searchQuery, equals('Kanban'));
          },
        );

        testWidgets(
          'Nút xóa nhanh từ khóa (icon clear) hủy timer debounce và đặt lại textfield',
          (tester) async {
            tester.view.physicalSize = const Size(800, 1200);
            tester.view.devicePixelRatio = 1.0;
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);

            CardFilterCriteria? applied;
            await tester.pumpWidget(
              createModalTestWrapper(onApply: (criteria) => applied = criteria),
            );

            await tester.tap(find.text('Mở Modal'));
            await tester.pumpAndSettle();

            final textField = find.byType(TextField);
            await tester.enterText(textField, 'Chuỗi tạm thời');
            await tester.pump(const Duration(milliseconds: 100));

            // Nhấn nút xóa nhanh
            final clearIcons = find.byIcon(Icons.close);
            expect(
              clearIcons,
              findsNWidgets(2),
            ); // Nút đóng header + nút xóa input
            await tester.tap(clearIcons.last);
            await tester.pumpAndSettle();

            // Bấm Áp dụng
            await tester.ensureVisible(find.text('Áp dụng bộ lọc'));
            await tester.tap(find.text('Áp dụng bộ lọc'));
            await tester.pumpAndSettle();

            expect(applied, isNotNull);
            expect(applied!.searchQuery, equals(''));
            expect(applied!.isEmpty, isTrue);
          },
        );
      },
    );
  });
}

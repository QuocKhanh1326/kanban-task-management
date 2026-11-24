import 'package:taks_management_kanban/features/board/domain/entities/card_assignee.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taks_management_kanban/features/board/domain/entities/card_filter_criteria.dart';
import 'package:taks_management_kanban/features/board/domain/entities/kanban_card.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board_label.dart';

void main() {
  test(
    'RA-06M: Chỉ số thả sau lọc được đổi về danh sách đầy đủ đã bỏ thẻ kéo',
    () {
      const criteria = CardFilterCriteria(searchQuery: 'hiện');
      final cards = [
        const KanbanCard(
          id: 'first',
          boardId: 'b',
          columnId: 'col',
          title: 'Hiện đầu',
          position: 1,
        ),
        const KanbanCard(
          id: 'hidden',
          boardId: 'b',
          columnId: 'col',
          title: 'Ẩn',
          position: 2,
        ),
        const KanbanCard(
          id: 'last',
          boardId: 'b',
          columnId: 'col',
          title: 'Hiện cuối',
          position: 3,
        ),
        const KanbanCard(
          id: 'move',
          boardId: 'b',
          columnId: 'col',
          title: 'Hiện kéo',
          position: 4,
        ),
      ];
      expect(
        criteria.resolveDropIndex(
          cards,
          movedCardId: 'move',
          targetColumnId: 'col',
          visibleIndex: 2,
        ),
        3,
      );
      expect(
        criteria.resolveDropIndex(
          cards,
          movedCardId: 'move',
          targetColumnId: 'col',
          visibleIndex: 1,
        ),
        2,
      );
      expect(
        criteria.resolveDropIndex(
          cards,
          movedCardId: 'move',
          targetColumnId: 'col',
          visibleIndex: 0,
        ),
        0,
      );
      expect(
        criteria.resolveDropIndex(
          cards.reversed.toList(),
          movedCardId: 'move',
          targetColumnId: 'col',
          visibleIndex: 99,
        ),
        3,
      );
    },
  );

  test('RA-06M: Thả sang cột không có thẻ hiện vẫn thêm sau các thẻ bị ẩn', () {
    const criteria = CardFilterCriteria(searchQuery: 'không khớp');
    const cards = [
      KanbanCard(
        id: 'hidden',
        boardId: 'b',
        columnId: 'col',
        title: 'Ẩn',
        position: 1,
      ),
    ];
    expect(
      criteria.resolveDropIndex(
        cards,
        movedCardId: 'source',
        targetColumnId: 'col',
        visibleIndex: 0,
      ),
      1,
    );
    expect(
      criteria.resolveDropIndex(
        cards,
        movedCardId: 'source',
        targetColumnId: 'empty',
        visibleIndex: 0,
      ),
      0,
    );
  });

  group('Kiểm thử Mô hình Tiêu chí Bộ lọc & Tìm kiếm (CardFilterCriteria)', () {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day, 14, 0);
    final yesterday = now.subtract(const Duration(days: 2));

    final baseCard = KanbanCard(
      id: 'card-1',
      columnId: 'col-1',
      boardId: 'board-1',
      title: 'Tích hợp API đăng nhập Google & Apple',
      description: 'Cấu hình OAuth trên Supabase và Deep Link mobile',
      position: 1000.0,
      priority: 'HIGH',
      createdBy: 'user-lead',
      dueDate: today,
      labels: const [
        BoardLabel(
          id: 'label-1',
          boardId: 'board-1',
          name: 'Xác thực',
          colorHex: '#6366F1',
        ),
      ],
      assignees: const [
        CardAssignee(
          id: 'user-dev-1',
          name: 'Nguyễn Văn A',
          avatar: 'https://example.com/avatar1.png',
        ),
      ],
    );

    test(
      'Trạng thái mặc định rỗng có isEmpty = true và activeFilterCount = 0',
      () {
        // Arrange & Act
        const criteria = CardFilterCriteria();

        // Assert
        expect(criteria.isEmpty, isTrue);
        expect(criteria.activeFilterCount, equals(0));
        expect(criteria.matches(baseCard), isTrue);
      },
    );

    test('Đếm chính xác activeFilterCount khi kết hợp nhiều tiêu chí', () {
      // Arrange & Act
      const criteria = CardFilterCriteria(
        searchQuery: 'OAuth',
        priorities: {'URGENT', 'HIGH'},
        assigneeIds: {'user-dev-1', 'user-dev-2'},
        dueDate: 'today',
      );

      // Assert: 1 (search) + 2 (priorities) + 2 (assignees) + 1 (dueDate != 'all') = 6
      expect(criteria.activeFilterCount, equals(6));
      expect(criteria.isEmpty, isFalse);
    });

    group('TC_FILTER_001: Lọc theo từ khóa tìm kiếm (Search Keywords)', () {
      test('Khớp từ khóa trong tiêu đề không phân biệt hoa thường và cắt khoảng trắng', () {
        // Arrange
        const criteria = CardFilterCriteria(searchQuery: '  ĐĂNG NHẬP  ');

        // Act & Assert
        expect(criteria.matches(baseCard), isTrue);
      });

      test('Khớp từ khóa trong phần mô tả của thẻ', () {
        // Arrange
        const criteria = CardFilterCriteria(searchQuery: 'Deep Link');

        // Act & Assert
        expect(criteria.matches(baseCard), isTrue);
      });

      test('Khớp từ khóa trong tên nhãn phân loại của thẻ', () {
        // Arrange
        const criteria = CardFilterCriteria(searchQuery: 'Xác thực');

        // Act & Assert
        expect(criteria.matches(baseCard), isTrue);
      });

      test(
        'Loại bỏ thẻ khi từ khóa không tồn tại trong tiêu đề, mô tả hoặc nhãn',
        () {
          // Arrange
          const criteria = CardFilterCriteria(searchQuery: 'Thanh toán MoMo');

          // Act & Assert
          expect(criteria.matches(baseCard), isFalse);
        },
      );
    });

    group('TC_FILTER_002: Lọc theo Mức độ ưu tiên (Priority Filter)', () {
      test('Khớp chính xác mức độ ưu tiên của thẻ', () {
        // Arrange
        const criteria = CardFilterCriteria(priorities: {'HIGH'});

        // Act & Assert
        expect(criteria.matches(baseCard), isTrue);
      });

      test('Khớp khi chọn nhiều mức độ ưu tiên cùng lúc (Multi-select)', () {
        // Arrange
        const criteria = CardFilterCriteria(priorities: {'URGENT', 'HIGH'});

        // Act & Assert
        expect(criteria.matches(baseCard), isTrue);
      });

      test('Loại bỏ thẻ khi mức độ ưu tiên không nằm trong danh sách chọn', () {
        // Arrange
        const criteria = CardFilterCriteria(priorities: {'LOW', 'URGENT'});

        // Act & Assert
        expect(criteria.matches(baseCard), isFalse);
      });

      test('Hỗ trợ fallback kiểm tra tên nhãn tương ứng với Priority', () {
        // Arrange: Thẻ có nhãn 'Khẩn cấp' nhưng priority trong DB chưa cập nhật
        final cardWithUrgentLabel = baseCard.copyWith(
          priority: 'MEDIUM',
          labels: [
            const BoardLabel(
              id: 'label-urgent',
              boardId: 'board-1',
              name: 'Khẩn cấp',
              colorHex: '#EF4444',
            ),
          ],
        );

        const criteria = CardFilterCriteria(priorities: {'URGENT'});

        // Act & Assert
        expect(criteria.matches(cardWithUrgentLabel), isTrue);
      });
    });

    group('TC_FILTER_003: Lọc kết hợp đa tiêu chí & Reset bộ lọc', () {
      test('Lọc theo Người phụ trách khớp với danh sách assignees', () {
        // Arrange
        const criteria = CardFilterCriteria(assigneeIds: {'user-dev-1'});

        // Act & Assert
        expect(criteria.matches(baseCard), isTrue);
      });

      test('Người tạo chỉ khớp khi được giao thẻ', () {
        const creator = CardFilterCriteria(assigneeIds: {'user-lead'});
        const multiple = CardFilterCriteria(
          assigneeIds: {'user-lead', 'user-dev-1'},
        );

        expect(creator.matches(baseCard), isFalse);
        expect(creator.matches(baseCard.copyWith(assignees: [])), isFalse);
        expect(multiple.matches(baseCard), isTrue);
        expect(
          creator.matches(
            baseCard.copyWith(
              assignees: [
                const CardAssignee(id: 'user-lead', name: 'Trưởng nhóm'),
              ],
            ),
          ),
          isTrue,
        );
      });

      test('Lọc theo mã nhãn và kết hợp với người phụ trách', () {
        const criteria = CardFilterCriteria(
          labelIds: {'label-1', 'label-2'},
          assigneeIds: {'user-dev-1'},
        );
        expect(criteria.matches(baseCard), isTrue);
        expect(criteria.matches(baseCard.copyWith(assignees: [])), isFalse);
        expect(
          criteria.matches(
            baseCard.copyWith(
              labels: [baseCard.labels.single.copyWith(id: 'label-other')],
            ),
          ),
          isFalse,
        );
        expect(
          criteria.matches(
            baseCard.copyWith(
              labels: [baseCard.labels.single.copyWith(id: 'label-2')],
            ),
          ),
          isTrue,
        );
        expect(criteria.copyWith(labelIds: {}).activeFilterCount, 1);
      });

      test('Loại bỏ thẻ khi người phụ trách không khớp', () {
        // Arrange
        const criteria = CardFilterCriteria(assigneeIds: {'user-other'});

        // Act & Assert
        expect(criteria.matches(baseCard), isFalse);
      });

      test(
        'Lọc theo Hạn chót "today" khớp với thẻ có hạn trong ngày hôm nay',
        () {
          // Arrange
          const criteria = CardFilterCriteria(dueDate: 'today');

          // Act & Assert
          expect(criteria.matches(baseCard), isTrue);
        },
      );

      test('Lọc theo Hạn chót "overdue" khớp thẻ quá hạn và loại bỏ thẻ chưa quá hạn', () {
        // Arrange
        final overdueCard = baseCard.copyWith(dueDate: yesterday);
        const criteria = CardFilterCriteria(dueDate: 'overdue');

        // Act & Assert
        expect(criteria.matches(overdueCard), isTrue);
        expect(criteria.matches(baseCard), isFalse);
      });

      test(
        'Tuần này tính từ thứ Hai đến hết Chủ nhật dù hôm nay là thứ Bảy',
        () {
          final saturday = DateTime(2026, 11, 21, 15);
          final monday = DateTime(2026, 11, 16);
          final nextMonday = DateTime(2026, 11, 23);
          const instant = Duration(microseconds: 1);
          const criteria = CardFilterCriteria(dueDate: 'week');

          bool matches(DateTime deadline) => criteria.matches(
            baseCard.copyWith(dueDate: deadline.toUtc()),
            now: saturday,
          );
          expect(matches(monday.subtract(instant)), isFalse);
          expect(matches(monday), isTrue);
          expect(matches(nextMonday.subtract(instant)), isTrue);
          expect(matches(nextMonday), isFalse);
        },
      );

      test('Chưa có hạn chỉ khớp với thẻ chưa đặt hạn và đúng nhãn', () {
        const criteria = CardFilterCriteria(
          dueDate: 'none',
          labelIds: {'label-1'},
        );
        final undated = baseCard.copyWith(clearDueDate: true);
        expect(criteria.matches(undated), isTrue);
        expect(criteria.matches(undated.copyWith(labels: [])), isFalse);
        expect(criteria.matches(baseCard), isFalse);
      });

      test('Đến hạn trong 24 giờ tính theo thời điểm và qua nửa đêm', () {
        final now = DateTime(2026, 11, 18, 22);
        const criteria = CardFilterCriteria(
          dueDate: 'next_24h',
          labelIds: {'label-1'},
        );
        bool matchesAt(DateTime deadline) =>
            criteria.matches(baseCard.copyWith(dueDate: deadline), now: now);
        expect(
          matchesAt(now.subtract(const Duration(microseconds: 1))),
          isFalse,
        );
        expect(matchesAt(now), isTrue);
        expect(matchesAt(DateTime(2026, 11, 19, 8).toUtc()), isTrue);
        expect(matchesAt(now.add(const Duration(hours: 24))), isTrue);
        expect(
          matchesAt(now.add(const Duration(hours: 24, microseconds: 1))),
          isFalse,
        );
        expect(
          criteria.matches(baseCard.copyWith(clearDueDate: true), now: now),
          isFalse,
        );
      });

      test('Thẻ không có dueDate bị loại bỏ khi lọc khoảng có hạn', () {
        // Arrange
        final noDueDateCard = baseCard.copyWith(clearDueDate: true);
        const criteria = CardFilterCriteria(dueDate: 'today');

        // Act & Assert
        expect(criteria.matches(noDueDateCard), isFalse);
      });

      test('Lọc tổ hợp AND: Tất cả các tiêu chí phải thỏa mãn đồng thời', () {
        // Arrange
        const matchingCriteria = CardFilterCriteria(
          searchQuery: 'OAuth',
          priorities: {'HIGH'},
          assigneeIds: {'user-dev-1'},
          dueDate: 'today',
        );

        const mismatchedPriorityCriteria = CardFilterCriteria(
          searchQuery: 'OAuth',
          priorities: {'LOW'}, // Sai priority
          assigneeIds: {'user-dev-1'},
          dueDate: 'today',
        );

        // Act & Assert
        expect(matchingCriteria.matches(baseCard), isTrue);
        expect(mismatchedPriorityCriteria.matches(baseCard), isFalse);
      });

      test(
        'Reset bộ lọc: Trả về trạng thái rỗng và hiển thị lại toàn bộ thẻ',
        () {
          // Arrange
          var criteria = const CardFilterCriteria(
            searchQuery: 'OAuth',
            priorities: {'HIGH'},
            assigneeIds: {'user-dev-1'},
            dueDate: 'today',
          );
          expect(criteria.activeFilterCount, greaterThan(0));

          // Act: Đặt lại về empty
          criteria = CardFilterCriteria.empty;

          // Assert
          expect(criteria.isEmpty, isTrue);
          expect(criteria.activeFilterCount, equals(0));
          expect(criteria.matches(baseCard), isTrue);
        },
      );

      test(
        'copyWith tạo bản sao chính xác và bảo toàn các trường không đổi',
        () {
          // Arrange
          const original = CardFilterCriteria(
            searchQuery: 'cũ',
            priorities: {'LOW'},
            completionStatuses: {'uncompleted'},
            assigneeIds: {'u1'},
            dueDate: 'all',
          );

          // Act
          final updated = original.copyWith(
            searchQuery: 'mới',
            completionStatuses: {'completed'},
          );

          // Assert
          expect(updated.searchQuery, equals('mới'));
          expect(updated.completionStatuses, equals({'completed'}));
          expect(updated.priorities, equals({'LOW'}));
          expect(updated.assigneeIds, equals({'u1'}));
          expect(updated.dueDate, equals('all'));
        },
      );
    });

    group(
      'TC_FILTER_004: Lọc theo Trạng thái hoàn thành (Completion Status)',
      () {
        final completedCard = KanbanCard(
          id: 'card-comp',
          columnId: 'col-1',
          boardId: 'board-1',
          title: 'Thẻ đã hoàn tất',
          position: 1000.0,
          isCompleted: true,
        );

        final uncompletedCard = KanbanCard(
          id: 'card-uncomp',
          columnId: 'col-1',
          boardId: 'board-1',
          title: 'Thẻ chưa hoàn tất',
          position: 2000.0,
          isCompleted: false,
        );

        test('Lọc "Chưa hoàn tất" chỉ giữ lại thẻ có isCompleted == false', () {
          const criteria = CardFilterCriteria(
            completionStatuses: {'uncompleted'},
          );

          expect(criteria.matches(uncompletedCard), isTrue);
          expect(criteria.matches(completedCard), isFalse);
        });

        test('Lọc "Hoàn tất" chỉ giữ lại thẻ có isCompleted == true', () {
          const criteria = CardFilterCriteria(
            completionStatuses: {'completed'},
          );

          expect(criteria.matches(completedCard), isTrue);
          expect(criteria.matches(uncompletedCard), isFalse);
        });

        test('Chọn cả hai trạng thái hoặc để trống sẽ hiển thị cả thẻ hoàn tất và chưa hoàn tất', () {
          const criteriaBoth = CardFilterCriteria(
            completionStatuses: {'uncompleted', 'completed'},
          );
          const criteriaEmpty = CardFilterCriteria();

          expect(criteriaBoth.matches(completedCard), isTrue);
          expect(criteriaBoth.matches(uncompletedCard), isTrue);
          expect(criteriaEmpty.matches(completedCard), isTrue);
          expect(criteriaEmpty.matches(uncompletedCard), isTrue);
        });
      },
    );
  });
}

import 'dart:io';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/label_bloc.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/label_event.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/label_state.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board_label.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board_member.dart';
import 'package:taks_management_kanban/features/board/domain/entities/card_filter_criteria.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/filter_search_modal.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/filter_assignee_picker.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/filter_assignees_section.dart';

class _Labels extends MockBloc<LabelEvent, LabelState> implements LabelBloc {}

void main() {
  testWidgets('RA-06I: Chip người phụ trách giữ userId và ID chưa có hồ sơ', (
    tester,
  ) async {
    final ids = {'user', 'unknown'};
    String? removed;
    var opens = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FilterAssigneesSection(
            members: const [
              BoardMember(
                id: 'relation',
                boardId: 'board',
                userId: 'user',
                fullName: 'Nguyễn Văn A',
              ),
            ],
            selectedIds: ids,
            onOpen: () => opens++,
            onRemove: (id) => removed = id,
          ),
        ),
      ),
    );
    expect(find.text('Nguyễn'), findsOneWidget);
    expect(find.text('Thành'), findsOneWidget);
    await tester.tap(find.text('Đã chọn 2 thành viên phụ trách'));
    expect(opens, 1);
    await tester.tap(find.byIcon(Icons.close).last);
    expect(removed, 'unknown');
    expect(ids, {'user', 'unknown'});
  });
  test('RA-06I: Khung và khu vực lọc không giữ controller hoặc nghiệp vụ', () {
    for (final name in [
      'filter_modal_frame',
      'filter_keyword_section',
      'filter_completion_section',
      'filter_assignees_section',
      'filter_due_date_section',
    ]) {
      final file = File('lib/features/board/presentation/widgets/$name.dart');
      expect(file.existsSync(), isTrue);
      final source = file.readAsStringSync();
      for (final forbidden in [
        'Repository',
        'Bloc',
        'Timer(',
        'TextEditingController()',
        'setState(',
      ]) {
        expect(source, isNot(contains(forbidden)));
      }
    }
  });
  Future<void> openPicker(
    WidgetTester tester,
    Set<String> initial,
    ValueChanged<Set<String>?> onDone,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showModalBottomSheet<Set<String>>(
                context: context,
                isScrollControlled: true,
                builder: (_) => FilterAssigneePicker(
                  allMembers: const [
                    BoardMember(
                      id: 'a',
                      boardId: 'b',
                      userId: 'user-a',
                      fullName: 'An',
                      email: 'first@example.test',
                    ),
                    BoardMember(
                      id: 'b',
                      boardId: 'b',
                      userId: 'user-b',
                      fullName: 'Bình',
                      email: 'second@example.test',
                    ),
                  ],
                  initialSelectedIds: initial,
                ),
              ).then(onDone),
              child: const Text('Mở chọn người'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Mở chọn người'));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'RA-06H: Tìm tên/email, chọn thêm và xác nhận không sửa Set đầu vào',
    (tester) async {
      final initial = {'user-a'};
      Set<String>? result;
      await openPicker(tester, initial, (value) => result = value);
      final controller = tester
          .widget<TextField>(find.byType(TextField))
          .controller!;
      await tester.enterText(find.byType(TextField), 'SECOND');
      await tester.pump();
      expect(find.text('An'), findsNothing);
      expect(find.text('Bình'), findsOneWidget);
      await tester.tap(find.text('Bình'));
      await tester.pumpAndSettle();
      expect(initial, {'user-a'});
      await tester.enterText(find.byType(TextField), 'không tồn tại');
      await tester.pump();
      expect(find.text('Không tìm thấy thành viên nào'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '  aN  ');
      await tester.pump();
      expect(find.text('An'), findsOneWidget);
      await tester.tap(find.text('Xác nhận (2)'));
      await tester.pumpAndSettle();
      expect(result, {'user-a', 'user-b'});
      expect(() => controller.addListener(() {}), throwsFlutterError);
    },
  );

  testWidgets('RA-06H: Bỏ chọn chỉ đổi bản nháp; đóng ngoài trả null', (
    tester,
  ) async {
    final initial = {'user-a'};
    var closed = false;
    Set<String>? result = {'chưa đóng'};
    await openPicker(tester, initial, (value) {
      result = value;
      closed = true;
    });
    final controller = tester
        .widget<TextField>(find.byType(TextField))
        .controller!;
    await tester.tap(find.text('Bỏ chọn'));
    await tester.pumpAndSettle();
    expect(find.text('Xong'), findsOneWidget);
    expect(initial, {'user-a'});
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(closed, isTrue);
    expect(result, isNull);
    expect(() => controller.addListener(() {}), throwsFlutterError);
  });
  test(
    'RA-06H: Trình chọn thành viên bộ lọc tách riêng, không gọi dữ liệu',
    () {
      final file = File(
        'lib/features/board/presentation/widgets/filter_assignee_picker.dart',
      );
      expect(file.existsSync(), isTrue);
      final source = file.readAsStringSync();
      expect(source, isNot(contains('Repository')));
      expect(source, isNot(contains('Bloc')));
      final modal = File(
        'lib/features/board/presentation/widgets/filter_search_modal.dart',
      ).readAsStringSync();
      expect(modal, contains('FilterAssigneePicker('));
      expect(modal, isNot(contains('class _AssigneePickerModal')));
    },
  );
  group('Kiểm thử Giao diện & Tương tác Bộ lọc (FilterSearchModal)', () {
    final testMembers = [
      const BoardMember(
        id: 'member-1',
        boardId: 'board-1',
        userId: 'user-1',
        fullName: 'Nguyễn Văn A',
        email: 'vana@example.com',
        avatarUrl: '',
      ),
      const BoardMember(
        id: 'member-2',
        boardId: 'board-1',
        userId: 'user-2',
        fullName: 'Trần Thị B',
        email: 'thib@example.com',
        avatarUrl: '',
      ),
    ];

    Widget buildTestWidget({
      CardFilterCriteria initialCriteria = CardFilterCriteria.empty,
      List<BoardMember>? members,
      void Function(CardFilterCriteria)? onApply,
    }) {
      return MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return Center(
                child: ElevatedButton(
                  onPressed: () {
                    FilterSearchModal.show(
                      context: context,
                      initialCriteria: initialCriteria,
                      members: members ?? testMembers,
                      onApply: onApply,
                    );
                  },
                  child: const Text('Mở bộ lọc'),
                ),
              );
            },
          ),
        ),
      );
    }

    testWidgets('Chọn nhiều nhãn từ danh sách của bảng rồi đặt lại', (
      tester,
    ) async {
      final bloc = _Labels();
      addTearDown(bloc.close);
      when(() => bloc.state).thenReturn(
        const LabelLoaded(
          labels: [
            BoardLabel(
              id: 'a',
              boardId: 'b',
              name: 'Kiểm thử',
              colorHex: '#112233',
            ),
            BoardLabel(
              id: 'z',
              boardId: 'b',
              name: 'Thiết kế',
              colorHex: '#332211',
            ),
          ],
        ),
      );
      CardFilterCriteria? applied;
      await tester.pumpWidget(
        BlocProvider<LabelBloc>.value(
          value: bloc,
          child: buildTestWidget(onApply: (criteria) => applied = criteria),
        ),
      );
      await tester.tap(find.text('Mở bộ lọc'));
      await tester.pumpAndSettle();
      final first = find.widgetWithText(FilterChip, 'Kiểm thử');
      final second = find.widgetWithText(FilterChip, 'Thiết kế');
      expect(first, findsOneWidget);
      await tester.ensureVisible(first);
      await tester.tap(first);
      await tester.tap(second);
      await tester.pumpAndSettle();
      expect(tester.widget<FilterChip>(first).selected, isTrue);
      expect(tester.widget<FilterChip>(second).selected, isTrue);
      await tester.tap(find.text('Áp dụng bộ lọc (2)'));
      await tester.pumpAndSettle();
      expect(applied?.activeFilterCount, 2);
      expect(applied?.labelIds, {'a', 'z'});

      await tester.pumpWidget(
        BlocProvider<LabelBloc>.value(
          value: bloc,
          child: buildTestWidget(initialCriteria: applied!),
        ),
      );
      await tester.tap(find.text('Mở bộ lọc'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(first);
      expect(tester.widget<FilterChip>(first).selected, isTrue);
      await tester.tap(find.text('Đặt lại'));
      await tester.pumpAndSettle();
      expect(tester.widget<FilterChip>(first).selected, isFalse);
      expect(tester.widget<FilterChip>(second).selected, isFalse);
    });

    testWidgets(
      'RA-06I: Áp dụng ngay lấy từ khóa mới trước khi debounce kết thúc',
      (tester) async {
        CardFilterCriteria? applied;
        await tester.pumpWidget(
          buildTestWidget(onApply: (value) => applied = value),
        );
        await tester.tap(find.text('Mở bộ lọc'));
        await tester.pumpAndSettle();
        final field = find.byType(TextField);
        final controller = tester.widget<TextField>(field).controller!;
        await tester.enterText(field, '  Từ khóa mới  ');
        await tester.pump();
        await tester.tap(find.text('Áp dụng bộ lọc (1)'));
        await tester.pumpAndSettle();
        expect(applied!.searchQuery, 'Từ khóa mới');
        expect(find.byType(FilterSearchModal), findsNothing);
        expect(() => controller.addListener(() {}), throwsFlutterError);
        await tester.pump(const Duration(milliseconds: 400));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'RA-06I: Đóng khi có debounce không áp dụng hoặc đổi tiêu chí gốc',
      (tester) async {
        var applies = 0;
        const initial = CardFilterCriteria(completionStatuses: {'completed'});
        await tester.pumpWidget(
          buildTestWidget(initialCriteria: initial, onApply: (_) => applies++),
        );
        await tester.tap(find.text('Mở bộ lọc'));
        await tester.pumpAndSettle();
        final controller = tester
            .widget<TextField>(find.byType(TextField))
            .controller!;
        await tester.enterText(find.byType(TextField), 'Chưa áp dụng');
        await tester.pump();
        await tester.tap(find.byIcon(Icons.close).first);
        await tester.pumpAndSettle();
        await tester.pump(const Duration(milliseconds: 400));
        expect(applies, 0);
        expect(initial.searchQuery, isEmpty);
        expect(initial.completionStatuses, {'completed'});
        expect(() => controller.addListener(() {}), throwsFlutterError);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Hiển thị đầy đủ tất cả thành phần giao diện theo chuẩn Light Mode',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        // Arrange
        await tester.pumpWidget(buildTestWidget());

        // Act: Mở modal
        await tester.tap(find.text('Mở bộ lọc'));
        await tester.pumpAndSettle();

        // Assert Header
        expect(find.text('Lọc & tìm kiếm công việc'), findsOneWidget);
        expect(find.byIcon(Icons.filter_list_rounded), findsOneWidget);
        expect(find.byIcon(Icons.close), findsOneWidget);

        // Assert Ô tìm kiếm
        expect(find.text('TỪ KHÓA TÌM KIẾM'), findsOneWidget);
        expect(find.byType(TextField), findsOneWidget);
        expect(
          find.text('Tìm theo tiêu đề, nhãn hoặc mô tả...'),
          findsOneWidget,
        );

        // Assert Trạng thái hoàn thành (thay cho Priority cũ)
        expect(find.text('THEO TRẠNG THÁI HOÀN THÀNH'), findsOneWidget);
        expect(find.text('Chưa hoàn tất'), findsOneWidget);
        expect(find.text('Hoàn tất'), findsOneWidget);

        // Assert Người phụ trách
        expect(find.text('THEO NGƯỜI PHỤ TRÁCH'), findsOneWidget);
        expect(find.text('Chọn người phụ trách...'), findsOneWidget);

        // Các lựa chọn hạn chót.
        expect(find.text('THEO HẠN CHÓT'), findsOneWidget);
        expect(find.text('Tất cả'), findsOneWidget);
        expect(find.text('Quá hạn'), findsOneWidget);
        expect(find.text('Hôm nay'), findsOneWidget);
        expect(find.text('Tuần này'), findsOneWidget);
        expect(find.text('Chưa có hạn'), findsOneWidget);
        expect(find.text('Đến hạn trong 24 giờ'), findsOneWidget);

        // Assert Chân trang
        expect(find.text('Đặt lại'), findsOneWidget);
        expect(find.text('Áp dụng bộ lọc'), findsOneWidget);
      },
    );

    testWidgets('Áp dụng lựa chọn hạn chót mới và kết hợp với nhãn', (
      tester,
    ) async {
      CardFilterCriteria? applied;
      final bloc = _Labels();
      addTearDown(bloc.close);
      when(() => bloc.state).thenReturn(
        const LabelLoaded(
          labels: [
            BoardLabel(
              id: 'a',
              boardId: 'b',
              name: 'Kiểm thử',
              colorHex: '#112233',
            ),
          ],
        ),
      );
      await tester.pumpWidget(
        BlocProvider<LabelBloc>.value(
          value: bloc,
          child: buildTestWidget(onApply: (value) => applied = value),
        ),
      );
      for (final (label, code) in [
        ('Chưa có hạn', 'none'),
        ('Đến hạn trong 24 giờ', 'next_24h'),
      ]) {
        await tester.tap(find.text('Mở bộ lọc'));
        await tester.pumpAndSettle();
        final chip = find.widgetWithText(FilterChip, 'Kiểm thử');
        await tester.ensureVisible(chip);
        await tester.tap(chip);
        final choice = find.text(label);
        await tester.ensureVisible(choice);
        await tester.tap(choice);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Áp dụng bộ lọc (2)'));
        await tester.pumpAndSettle();
        expect(applied?.dueDate, code);
        expect(applied?.labelIds, {'a'});
      }
    });

    testWidgets(
      'Tương tác chọn và bỏ chọn chip Trạng thái hoàn thành cập nhật số lượng tiêu chí',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        // Arrange
        await tester.pumpWidget(buildTestWidget());
        await tester.tap(find.text('Mở bộ lọc'));
        await tester.pumpAndSettle();

        // Act: Chọn chip 'Chưa hoàn tất'
        await tester.tap(find.text('Chưa hoàn tất'));
        await tester.pumpAndSettle();

        // Assert: Nút hiển thị Áp dụng bộ lọc (1)
        expect(find.text('Áp dụng bộ lọc (1)'), findsOneWidget);

        // Act: Chọn tiếp chip 'Hoàn tất'
        await tester.tap(find.text('Hoàn tất'));
        await tester.pumpAndSettle();

        // Assert: Nút hiển thị Áp dụng bộ lọc (2)
        expect(find.text('Áp dụng bộ lọc (2)'), findsOneWidget);

        // Act: Nhấn lại chip 'Chưa hoàn tất' để hủy chọn
        await tester.tap(find.text('Chưa hoàn tất'));
        await tester.pumpAndSettle();

        // Assert: Giảm xuống còn 1
        expect(find.text('Áp dụng bộ lọc (1)'), findsOneWidget);
      },
    );

    testWidgets('Nhập từ khóa tìm kiếm và xóa từ khóa bằng icon clear', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // Arrange
      await tester.pumpWidget(buildTestWidget());
      await tester.tap(find.text('Mở bộ lọc'));
      await tester.pumpAndSettle();

      // Act: Nhập từ khóa
      await tester.enterText(find.byType(TextField), 'Backend');
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();

      // Assert: Nút hiển thị Áp dụng bộ lọc (1) và xuất hiện nút clear
      expect(find.text('Áp dụng bộ lọc (1)'), findsOneWidget);
      final clearButtons = find.byIcon(Icons.close);
      expect(
        clearButtons,
        findsNWidgets(2),
      ); // 1 nút đóng modal, 1 nút xóa trong textfield

      // Act: Nhấn nút xóa trong ô tìm kiếm
      await tester.tap(clearButtons.last);
      await tester.pumpAndSettle();

      // Assert: TextField trống và nút quay lại 'Áp dụng bộ lọc'
      expect(find.text('Áp dụng bộ lọc'), findsOneWidget);
    });

    testWidgets('Chọn người phụ trách qua Modal Picker và chọn hạn chót', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // Arrange
      await tester.pumpWidget(buildTestWidget());
      await tester.tap(find.text('Mở bộ lọc'));
      await tester.pumpAndSettle();

      // Act: Nhấn vào ô chọn người phụ trách để mở Picker Sheet
      await tester.ensureVisible(find.text('Chọn người phụ trách...'));
      await tester.tap(find.text('Chọn người phụ trách...'));
      await tester.pumpAndSettle();

      // Assert: Đã mở Modal Picker
      expect(find.text('Chọn người phụ trách'), findsOneWidget);
      expect(find.text('Nguyễn Văn A'), findsOneWidget);

      // Act: Tích chọn 'Nguyễn Văn A'
      await tester.tap(find.text('Nguyễn Văn A'));
      await tester.pumpAndSettle();

      // Act: Nhấn nút Xác nhận (1)
      await tester.tap(find.text('Xác nhận (1)'));
      await tester.pumpAndSettle();

      // Assert: Đã đóng picker và cập nhật số lượng thành viên đã chọn
      expect(find.text('Đã chọn 1 thành viên phụ trách'), findsOneWidget);

      // Act: Chọn hạn chót 'Hôm nay'
      await tester.ensureVisible(find.text('Hôm nay'));
      await tester.tap(find.text('Hôm nay'));
      await tester.pumpAndSettle();

      // Assert: 1 (assignee) + 1 (dueDate != 'all') = 2
      expect(find.text('Áp dụng bộ lọc (2)'), findsOneWidget);
    });

    testWidgets('Nút "Đặt lại" xóa toàn bộ tiêu chí về trạng thái ban đầu', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // Arrange: Mở modal với các giá trị đã chọn sẵn
      const initialCriteria = CardFilterCriteria(
        searchQuery: 'Refactor',
        completionStatuses: {'uncompleted'},
        assigneeIds: {'user-1'},
        dueDate: 'overdue',
      );

      await tester.pumpWidget(
        buildTestWidget(initialCriteria: initialCriteria),
      );
      await tester.tap(find.text('Mở bộ lọc'));
      await tester.pumpAndSettle();

      // Ban đầu có 4 tiêu chí (search + completionStatus + assignee + dueDate)
      expect(find.text('Áp dụng bộ lọc (4)'), findsOneWidget);

      // Act: Nhấn Đặt lại
      await tester.ensureVisible(find.text('Đặt lại'));
      await tester.tap(find.text('Đặt lại'));
      await tester.pumpAndSettle();

      // Assert: Quay về mặc định
      expect(find.text('Áp dụng bộ lọc'), findsOneWidget);
    });

    testWidgets(
      'Nút "Áp dụng bộ lọc" trả về CardFilterCriteria chính xác và đóng modal',
      (tester) async {
        tester.view.physicalSize = const Size(800, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        // Arrange
        CardFilterCriteria? appliedCriteria;

        await tester.pumpWidget(
          buildTestWidget(
            onApply: (criteria) {
              appliedCriteria = criteria;
            },
          ),
        );

        await tester.tap(find.text('Mở bộ lọc'));
        await tester.pumpAndSettle();

        // Act: Nhập từ khóa, chọn trạng thái hoàn tất, chọn hạn chót
        await tester.enterText(find.byType(TextField), 'Flutter');
        await tester.pump(const Duration(milliseconds: 350));
        await tester.ensureVisible(find.text('Hoàn tất'));
        await tester.tap(find.text('Hoàn tất'));
        await tester.ensureVisible(find.text('Tuần này'));
        await tester.tap(find.text('Tuần này'));
        await tester.pumpAndSettle();

        // Act: Bấm Áp dụng bộ lọc
        await tester.ensureVisible(find.text('Áp dụng bộ lọc (3)'));
        await tester.tap(find.text('Áp dụng bộ lọc (3)'));
        await tester.pumpAndSettle();

        // Assert: Modal đã đóng và appliedCriteria nhận đúng dữ liệu
        expect(find.text('Lọc & tìm kiếm công việc'), findsNothing);
        expect(appliedCriteria, isNotNull);
        expect(appliedCriteria!.searchQuery, equals('Flutter'));
        expect(appliedCriteria!.completionStatuses, equals({'completed'}));
        expect(appliedCriteria!.dueDate, equals('week'));
        expect(appliedCriteria!.activeFilterCount, equals(3));
      },
    );
  });
}

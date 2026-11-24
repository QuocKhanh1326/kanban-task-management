import 'package:taks_management_kanban/features/board/domain/entities/board_column.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:taks_management_kanban/features/auth/domain/repositories/auth_repository.dart';
import 'package:taks_management_kanban/features/board/domain/repositories/board_repository.dart';
import 'package:taks_management_kanban/app/kanban_app.dart';

class MockAuthRepository extends Mock implements AuthRepository {}

class MockBoardRepository extends Mock implements BoardRepository {
  @override
  Stream<List<BoardColumn>> watchColumns(String boardId) =>
      Stream.fromFuture(fetchColumns(boardId));

  @override
  Stream<List<Board>> watchBoards() => Stream.fromFuture(fetchBoards());
}

void main() {
  testWidgets('Lịch hệ thống trong ứng dụng dùng tiếng Việt', (tester) async {
    final auth = MockAuthRepository();
    when(() => auth.sessionChanges).thenAnswer((_) => const Stream.empty());
    when(() => auth.checkCurrentSession()).thenAnswer((_) async => null);
    late MaterialLocalizations labels;
    await tester.pumpWidget(
      KanbanApp(
        authRepository: auth,
        boardRepository: MockBoardRepository(),
        home: Builder(
          builder: (context) {
            labels = MaterialLocalizations.of(context);
            return const Scaffold();
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(labels.datePickerHelpText.toLowerCase(), contains('ngày'));
    expect(labels.cancelButtonLabel.toLowerCase(), contains('huỷ'));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Ứng dụng hiển thị đăng nhập khi chưa có phiên', (
    WidgetTester tester,
  ) async {
    final mockAuthRepository = MockAuthRepository();
    final mockBoardRepository = MockBoardRepository();

    when(() => mockAuthRepository.sessionChanges)
        .thenAnswer((_) => const Stream.empty());

    when(() => mockAuthRepository.checkCurrentSession())
        .thenAnswer((_) async => null);

    await tester.pumpWidget(
      KanbanApp(
        authRepository: mockAuthRepository,
        boardRepository: mockBoardRepository,
      ),
    );
    await tester.pumpAndSettle();

    // Kiểm tra thương hiệu và các ô nhập liệu.
    expect(find.text('KBoard'), findsOneWidget);
    expect(find.text('Quản lý công việc'), findsOneWidget);
    expect(find.byType(TextFormField), findsNWidgets(2));
    expect(find.text('Đăng nhập'), findsOneWidget);
  });
}

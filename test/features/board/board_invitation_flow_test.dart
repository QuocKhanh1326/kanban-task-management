import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:taks_management_kanban/core/errors/failures.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board_invitation.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board_member.dart';
import 'package:taks_management_kanban/features/board/domain/repositories/board_member_repository.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/board_invitation_dialog.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/board_members_sheet.dart';

class _Members extends Mock implements BoardMemberRepository {}

const _invite = BoardInvitation(
  id: 'invite',
  boardId: 'b',
  boardTitle: 'Bảng riêng tư',
  inviteeEmail: 'recipient@example.com',
  role: 'OBSERVER',
  status: 'PENDING',
);

void main() {
  for (final dark in [false, true]) {
    testWidgets(
      'Lời mời gọn trên điện thoại: hai nút cùng hàng, đóng bằng dấu nhân, tối=$dark',
      (tester) async {
        tester.view.physicalSize = const Size(393, 852);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final repository = _Members();
        when(() => repository.getBoardInvitation('invite'))
            .thenAnswer((_) async => _invite);
        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? ThemeData.dark() : ThemeData.light(),
            home: Scaffold(
              body: BoardInvitationDialog(
                invitationId: 'invite',
                repository: repository,
                isCurrentAccount: () => true,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byTooltip('Đóng'), findsOneWidget);
        expect(find.text('Đóng'), findsNothing);
        final decline = tester.getRect(
          find.widgetWithText(TextButton, 'Từ chối'),
        );
        final accept = tester.getRect(
          find.widgetWithText(FilledButton, 'Chấp nhận'),
        );
        expect(decline.center.dy, closeTo(accept.center.dy, 1));
        expect(decline.right, lessThan(accept.left));
        expect(
          tester
              .getSize(
                find
                    .descendant(
                      of: find.byType(AlertDialog),
                      matching: find.byType(Material),
                    )
                    .first,
              )
              .height,
          lessThan(300),
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
  for (final accept in [true, false]) {
    testWidgets(
      'INV-UI: ${accept ? 'Chấp nhận' : 'Từ chối'} chỉ đóng sau khi máy chủ xác nhận',
      (tester) async {
        final repository = _Members();
        final response = Completer<void>();
        when(() => repository.getBoardInvitation('invite'))
            .thenAnswer((_) async => _invite);
        when(
          () => repository.respondToBoardInvitation('invite', accept: accept),
        ).thenAnswer((_) => response.future);
        bool? result;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () async {
                    result = await showDialog<bool>(
                      context: context,
                      builder: (_) => BoardInvitationDialog(
                        invitationId: 'invite',
                        repository: repository,
                        isCurrentAccount: () => true,
                      ),
                    );
                  },
                  child: const Text('Mở'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Mở'));
        await tester.pumpAndSettle();
        expect(find.text('Bảng riêng tư'), findsOneWidget);
        expect(find.textContaining('Người quan sát'), findsOneWidget);
        await tester.tap(find.text(accept ? 'Chấp nhận' : 'Từ chối'));
        await tester.pump();
        expect(result, isNull);
        expect(find.text('Đang xử lý…'), findsOneWidget);
        expect(
          tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
          isNull,
        );
        response.complete();
        await tester.pumpAndSettle();
        expect(result, accept);
        verify(
          () => repository.respondToBoardInvitation('invite', accept: accept),
        ).called(1);
      },
    );
  }

  testWidgets('INV-UI: Lỗi mạng giữ lời mời và cho phép thử lại', (
    tester,
  ) async {
    final repository = _Members();
    when(() => repository.getBoardInvitation('invite'))
        .thenAnswer((_) async => _invite);
    when(() => repository.respondToBoardInvitation('invite', accept: true))
        .thenThrow(const ServerFailure('Cần kết nối mạng để xử lý lời mời.'));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BoardInvitationDialog(
            invitationId: 'invite',
            repository: repository,
            isCurrentAccount: () => true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chấp nhận'));
    await tester.pumpAndSettle();
    expect(find.text('Cần kết nối mạng để xử lý lời mời.'), findsOneWidget);
    expect(find.text('Chấp nhận'), findsOneWidget);
    expect(find.text('Tải lại'), findsOneWidget);
  });

  testWidgets('INV-UI: Gửi mời hiện trạng thái chờ, chưa tăng số thành viên', (
    tester,
  ) async {
    final repository = _Members();
    var sent = false;
    when(() => repository.fetchBoardMembers('b'))
        .thenAnswer((_) async => <BoardMember>[]);
    when(() => repository.getPendingBoardInvitations('b'))
        .thenAnswer((_) async => sent ? [_invite] : []);
    when(
      () => repository.inviteMemberByEmail(
        boardId: 'b',
        email: 'recipient@example.com',
        role: 'MEMBER',
      ),
    ).thenAnswer((_) async {
      sent = true;
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BoardMembersSheet(
            board: const Board(id: 'b', title: 'Bảng', ownerId: 'owner'),
            currentUserId: 'owner',
            memberRepository: repository,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'recipient@example.com');
    await tester.tap(find.text('Mời'));
    await tester.pumpAndSettle();
    expect(find.text('recipient@example.com'), findsOneWidget);
    expect(find.textContaining('Đang chờ xác nhận'), findsOneWidget);
    verify(() => repository.fetchBoardMembers('b')).called(1);
  });
}

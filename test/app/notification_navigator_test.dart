import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:taks_management_kanban/app/notification_navigator.dart';
import 'package:taks_management_kanban/core/errors/failures.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board_invitation.dart';
import 'package:taks_management_kanban/features/board/domain/repositories/board_repository.dart';
import 'package:taks_management_kanban/features/board/domain/repositories/card_repository.dart';
import 'package:taks_management_kanban/features/board/domain/repositories/label_repository.dart';
import 'package:taks_management_kanban/features/board/presentation/board_detail_builder.dart';
import 'package:taks_management_kanban/features/notification/domain/entities/app_notification.dart';

class _Boards extends Mock implements BoardRepository {}

class _Cards extends Mock implements CardRepository {}

class _Labels extends Mock implements LabelRepository {}

void main() {
  for (final accept in [true, false]) {
    testWidgets(
      'INV-NAV: Không đọc bảng trước khi người nhận ${accept ? 'chấp nhận' : 'từ chối'}',
      (tester) async {
        final boards = _Boards();
        when(() => boards.getBoardInvitation('invite')).thenAnswer(
          (_) async => const BoardInvitation(
            id: 'invite',
            boardId: 'b',
            boardTitle: 'Bảng riêng tư',
            inviteeEmail: 'a@example.com',
            role: 'MEMBER',
            status: 'PENDING',
          ),
        );
        when(() => boards.respondToBoardInvitation('invite', accept: accept))
            .thenAnswer((_) async {});
        when(() => boards.getBoardById('b')).thenAnswer(
          (_) async => const Board(
            id: 'b',
            title: 'Đã được cấp quyền',
            ownerId: 'owner',
          ),
        );
        final router = NotificationNavigator(
          boards: boards,
          cardRepository: () => _Cards(),
          labelRepository: () => _Labels(),
          currentAccountId: () => 'a',
        );
        final item = AppNotification(
          id: 'invite',
          userId: 'a',
          actorId: 'owner',
          boardId: 'b',
          title: 'Lời mời',
          type: 'BOARD_INVITATION_REQUEST',
          message: 'Mời vào bảng',
          createdAt: DateTime.utc(2026),
        );
        await tester.pumpWidget(
          RepositoryProvider<BoardDetailBuilder>.value(
            value: (board) => Scaffold(body: Text(board.title)),
            child: MaterialApp(
              home: Builder(
                builder: (context) => Scaffold(
                  body: TextButton(
                    onPressed: () => unawaited(router.open(context, item)),
                    child: const Text('Mở lời mời'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Mở lời mời'));
        await tester.pumpAndSettle();
        verifyNever(() => boards.getBoardById(any()));
        await tester.tap(find.text(accept ? 'Chấp nhận' : 'Từ chối'));
        await tester.pumpAndSettle();
        if (accept) {
          verify(() => boards.getBoardById('b')).called(1);
          expect(find.text('Đã được cấp quyền'), findsOneWidget);
        } else {
          verifyNever(() => boards.getBoardById(any()));
          expect(find.text('Đã được cấp quyền'), findsNothing);
        }
      },
    );
  }
  for (final scenario in ['success', 'changed', 'denied', 'signed-out']) {
    testWidgets(
      'RA09: mở bảng qua Repository, chặn bấm trùng và phiên lỗi ($scenario)',
      (tester) async {
        final boards = _Boards();
        final result = Completer<Board>();
        String? account = scenario == 'signed-out' ? null : 'a';
        when(() => boards.getBoardById('b')).thenAnswer((_) => result.future);
        final router = NotificationNavigator(
          boards: boards,
          cardRepository: () => _Cards(),
          labelRepository: () => _Labels(),
          currentAccountId: () => account,
        );
        final item = AppNotification(
          id: 'n',
          userId: 'a',
          actorId: 'actor',
          boardId: 'b',
          title: 'Tiêu đề thông báo',
          type: 'INVITED',
          message: 'Chào',
          createdAt: DateTime.utc(2026),
        );
        await tester.pumpWidget(
          RepositoryProvider<BoardDetailBuilder>.value(
            value: (board) => Scaffold(body: Text('Đích ${board.title}')),
            child: MaterialApp(
              home: Builder(
                builder: (context) => Scaffold(
                  body: TextButton(
                    onPressed: () => unawaited(router.open(context, item)),
                    child: const Text('Mở thông báo'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Mở thông báo'));
        await tester.pump();
        await tester.tap(find.text('Mở thông báo'));
        await tester.pump();
        if (scenario == 'signed-out') {
          verifyNever(() => boards.getBoardById(any()));
        } else {
          verify(() => boards.getBoardById('b')).called(1);
          if (scenario == 'changed') account = 'b';
          if (scenario == 'denied') {
            result.completeError(
              const AuthFailure('Bạn không còn quyền truy cập bảng.'),
            );
          } else {
            result.complete(
              const Board(id: 'b', title: 'Tên bảng thực', ownerId: 'owner'),
            );
          }
          await tester.pumpAndSettle();
        }
        expect(
          find.text('Đích Tên bảng thực'),
          scenario == 'success' ? findsOneWidget : findsNothing,
        );
        if (scenario == 'denied') {
          expect(
            find.text('Bạn không còn quyền truy cập bảng.'),
            findsOneWidget,
          );
        }
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}

import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:taks_management_kanban/app/board_invite_link_inbox.dart';
import 'package:taks_management_kanban/app/board_invite_link_scope.dart';
import 'package:taks_management_kanban/features/auth/domain/entities/user_profile.dart';
import 'package:taks_management_kanban/features/auth/domain/repositories/auth_repository.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_event.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_state.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/board_bloc.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/board_event.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/board_state.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board_invitation.dart';
import 'package:taks_management_kanban/features/board/domain/repositories/board_repository.dart';
import 'package:taks_management_kanban/features/board/domain/repositories/board_invite_link_repository.dart';
import 'package:taks_management_kanban/features/board/presentation/board_detail_builder.dart';

class _Auth extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

class _Boards extends MockBloc<BoardEvent, BoardState> implements BoardBloc {}

class _AuthRepository extends Mock implements AuthRepository {}

class _BoardRepository extends Mock implements BoardRepository {}

class _Links extends Mock implements BoardInviteLinkRepository {}

void main() {
  final token = 'a' * 64;
  for (final scenario in ['accept', 'decline', 'changed', 'late', 'login']) {
    testWidgets('Điều hướng liên kết bảo vệ phiên: $scenario', (tester) async {
      final auth = _Auth();
      final boards = _Boards();
      final authRepository = _AuthRepository();
      final boardRepository = _BoardRepository();
      final links = _Links();
      final inbox = BoardInviteLinkInbox();
      addTearDown(inbox.dispose);
      String? account = scenario == 'login' ? null : 'a';
      AuthState state = account == null
          ? const AuthUnauthenticated()
          : const AuthAuthenticated(UserProfile(id: 'a', email: ''));
      when(() => auth.state).thenAnswer((_) => state);
      when(() => auth.repository).thenReturn(authRepository);
      when(() => authRepository.currentAccountId).thenAnswer((_) => account);
      when(() => boards.repository).thenReturn(boardRepository);
      final board = Completer<Board>();
      when(() => boardRepository.getBoardById('b'))
          .thenAnswer((_) => board.future);
      when(() => links.preview(token)).thenAnswer(
        (_) async => BoardInvitation(
          id: token,
          boardId: 'b',
          boardTitle: 'Lời mời thử',
          inviteeEmail: '',
          role: 'OBSERVER',
          status: 'PENDING',
        ),
      );
      when(() => links.accept(token)).thenAnswer((_) async => 'b');
      Widget app() => MultiBlocProvider(
        providers: [
          BlocProvider<AuthBloc>.value(value: auth),
          BlocProvider<BoardBloc>.value(value: boards),
        ],
        child: MultiRepositoryProvider(
          providers: [
            RepositoryProvider<BoardInviteLinkRepository>.value(value: links),
            RepositoryProvider<BoardDetailBuilder>.value(
              value: (value) => Scaffold(body: Text('Đã mở ${value.title}')),
            ),
          ],
          child: MaterialApp(
            home: BoardInviteLinkScope(
              inbox: inbox,
              accountId: 'a',
              child: const Scaffold(body: Text('Bảng việc')),
            ),
          ),
        ),
      );
      inbox.receive('https://kboard-links.pages.dev/invite/$token');
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      if (scenario == 'login') {
        verifyNever(() => links.preview(any()));
        account = 'a';
        state = const AuthAuthenticated(UserProfile(id: 'a', email: ''));
        await tester.pumpWidget(app());
        await tester.pumpAndSettle();
      }
      expect(find.text('Lời mời thử'), findsOneWidget);
      verifyNever(() => boardRepository.getBoardById(any()));
      if (scenario == 'changed') account = 'other';
      await tester.tap(
        find.text(scenario == 'decline' ? 'Từ chối' : 'Chấp nhận'),
      );
      await tester.pumpAndSettle();
      if (scenario == 'decline' || scenario == 'changed') {
        verifyNever(() => links.accept(any()));
        verifyNever(() => boardRepository.getBoardById(any()));
      } else {
        if (scenario == 'late') account = 'other';
        board.complete(
          const Board(id: 'b', title: 'Bảng thử', ownerId: 'owner'),
        );
        await tester.pumpAndSettle();
        expect(
          find.text('Đã mở Bảng thử'),
          scenario == 'late' ? findsNothing : findsOneWidget,
        );
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });
  }
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/errors/failures.dart';
import '../core/widgets/app_snack_bar.dart';
import '../features/auth/presentation/bloc/auth_bloc.dart';
import '../features/auth/presentation/bloc/auth_state.dart';
import '../features/board/presentation/bloc/board_bloc.dart';
import '../features/board/presentation/bloc/board_event.dart';
import '../features/board/domain/repositories/board_invite_link_repository.dart';
import '../features/board/presentation/board_detail_builder.dart';
import '../features/board/presentation/widgets/board_invitation_dialog.dart';
import 'board_invite_link_inbox.dart';
import 'public_board_route.dart';
import '../core/services/supabase_service.dart';
import '../features/board/domain/entities/public_board_link.dart';

class BoardInviteLinkScope extends StatefulWidget {
  const BoardInviteLinkScope({
    super.key,
    required this.inbox,
    required this.accountId,
    required this.child,
  });
  final BoardInviteLinkInbox inbox;
  final String accountId;
  final Widget child;
  @override
  State<BoardInviteLinkScope> createState() => _BoardInviteLinkScopeState();
}

class _BoardInviteLinkScopeState extends State<BoardInviteLinkScope> {
  bool _scheduled = false;
  bool get _current {
    if (!mounted) return false;
    final auth = context.read<AuthBloc>();
    final state = auth.state;
    return state is AuthAuthenticated &&
        !state.loggingOut &&
        state.user.id == widget.accountId &&
        auth.repository.currentAccountId == widget.accountId;
  }

  @override
  void initState() {
    super.initState();
    widget.inbox.addListener(_schedule);
    _schedule();
  }

  void _schedule() {
    if (_scheduled ||
        widget.inbox.pendingToken == null ||
        widget.inbox.activeToken != null) {
      return;
    }
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (_current) unawaited(_open());
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> _open() async {
    final token = widget.inbox.take();
    if (token == null) return;
    try {
      final boardId = PublicBoardLink.boardId(token);
      if (boardId != null) {
        final authRepository = context.read<AuthBloc>().repository;
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => PublicBoardRoute(
              boardId: boardId,
              accountId: widget.accountId,
              client: SupabaseService.instance.client,
              currentAccountId: () => authRepository.currentAccountId,
            ),
          ),
        );
        return;
      }
      final repository = context.read<BoardInviteLinkRepository>();
      final accepted = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => BoardInvitationDialog.link(
          invitationId: token,
          repository: repository,
          isCurrentAccount: () => _current,
        ),
      );
      if (!mounted || accepted != true || !_current) return;
      final invitation = await repository.preview(token);
      if (!mounted || !_current) return;
      final bloc = context.read<BoardBloc>();
      final board = await bloc.repository.getBoardById(invitation.boardId);
      if (!mounted || !_current) return;
      bloc.add(const BoardFetchListRequested(silent: true));
      final builder = context.read<BoardDetailBuilder>();
      await Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => builder(board)));
    } catch (error) {
      if (mounted && _current) {
        showAppSnackBar(
          context,
          error is Failure ? error.message : 'Không thể mở liên kết mời.',
        );
      }
    } finally {
      widget.inbox.finish();
    }
  }

  @override
  void dispose() {
    widget.inbox.removeListener(_schedule);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _schedule();
    return widget.child;
  }
}

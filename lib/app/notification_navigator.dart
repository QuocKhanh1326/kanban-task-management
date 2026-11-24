import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/errors/failures.dart';
import '../core/widgets/app_snack_bar.dart';
import '../core/theme/app_colors.dart';
import '../features/notification/domain/entities/app_notification.dart';
import '../features/board/domain/entities/kanban_card.dart';
import '../features/board/domain/repositories/board_repository.dart';
import '../features/board/domain/repositories/card_repository.dart';
import '../features/board/domain/repositories/label_repository.dart';
import '../features/board/presentation/bloc/card_bloc.dart';
import '../features/board/presentation/bloc/card_event.dart';
import '../features/board/presentation/bloc/card_state.dart';
import '../features/board/presentation/bloc/label_bloc.dart';
import '../features/board/presentation/board_detail_builder.dart';
import '../features/board/presentation/card_detail_builder.dart';
import '../features/board/presentation/widgets/board_invitation_dialog.dart';

// App nối thông báo với dữ liệu có quyền và đường mở bảng/thẻ dùng chung.
class NotificationNavigator {
  final BoardRepository boards;
  final CardRepository Function() cardRepository;
  final LabelRepository Function() labelRepository;
  final String? Function() currentAccountId;
  NotificationNavigator({
    required this.boards,
    required this.cardRepository,
    required this.labelRepository,
    required this.currentAccountId,
  });
  bool _opening = false;
  Future<void> open(
    BuildContext context,
    AppNotification item, {
    bool isReply = false,
  }) async {
    if (_opening || !context.mounted) return;
    final account = currentAccountId();
    if (account == null || (item.userId.isNotEmpty && item.userId != account)) {
      showAppSnackBar(
        context,
        'Phiên đăng nhập không phù hợp với thông báo này.',
      );
      return;
    }
    _opening = true;
    try {
      await _open(context, item, isReply: isReply);
    } finally {
      _opening = false;
    }
  }

  Future<void> _open(
    BuildContext context,
    AppNotification item, {
    bool isReply = false,
  }) async {
    if (!context.mounted) return;

    if (item.type == 'BOARD_INVITATION_REQUEST') {
      final account = currentAccountId();
      final accepted = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => BoardInvitationDialog(
          invitationId: item.id,
          repository: boards,
          isCurrentAccount: () => currentAccountId() == account,
        ),
      );
      if (accepted != true ||
          !context.mounted ||
          account != currentAccountId()) {
        return;
      }
    }

    // Trường hợp 1: Thông báo gắn liền với Thẻ công việc (nhắc tên, bình luận, phân công...)
    if (item.cardId != null && item.cardId!.isNotEmpty) {
      final navigator = Navigator.of(context, rootNavigator: true);
      final loading = DialogRoute<void>(
        context: context,
        barrierDismissible: false,
        barrierColor: Colors.black26,
        builder: (_) => const Center(
          child: CircularProgressIndicator(color: AppColors.primary),
        ),
      );
      navigator.push(loading);
      CardBloc? cardBloc;
      try {
        final account = currentAccountId();
        if (item.userId.isNotEmpty &&
            account != null &&
            item.userId != account) {
          throw const AuthFailure('Thông báo không thuộc tài khoản hiện tại.');
        }
        final repository = cardRepository();
        final board = await boards.getBoardById(item.boardId);
        final columns = await boards.fetchColumns(item.boardId);
        final members = await boards.fetchBoardMembers(item.boardId);
        final cards = await repository.fetchCards(item.boardId);
        if (!context.mounted) return;
        if (account != currentAccountId()) {
          throw const AuthFailure('Phiên đăng nhập đã thay đổi.');
        }
        if (loading.isActive) navigator.removeRoute(loading);
        final card = cards.where((card) => card.id == item.cardId).firstOrNull;
        if (card == null) {
          showAppSnackBar(
            context,
            'Không tìm thấy dữ liệu thẻ có thể truy cập. Hãy kết nối mạng và thử lại.',
          );
          return;
        }
        final controller = CardBloc(repository: repository)
          ..add(CardsFetchRequested(item.boardId));
        cardBloc = controller;
        var editBase = card;
        final shouldScrollToComments =
            isReply ||
            item.isMention ||
            item.type.toUpperCase().contains('COMMENT');
        await navigator.push<KanbanCard>(
          MaterialPageRoute(
            builder: (_) => MultiBlocProvider(
              providers: [
                BlocProvider<CardBloc>.value(value: controller),
                BlocProvider<LabelBloc>(
                  create: (_) => LabelBloc(repository: labelRepository()),
                ),
              ],
              child: context.read<CardDetailBuilder>()(
                card: card,
                boardTitle: board.title,
                columns: columns,
                members: members,
                initialScrollToComments: shouldScrollToComments,
                targetCommentId: item.commentId,
                autoFocusComment: isReply,
                initialReplyUserName: isReply ? item.actorName : null,
                onUpdateCard: (updated) {
                  if (controller.isClosed) return;
                  final state = controller.state;
                  if (state is CardLoaded) {
                    for (final latest in state.cards) {
                      if (latest.id == updated.id) {
                        editBase = latest;
                        break;
                      }
                    }
                  }
                  controller.add(
                    CardUpdated(
                      card: updated,
                      boardId: item.boardId,
                      base: editBase,
                    ),
                  );
                  editBase = updated;
                },
                onDeleteCard: () {
                  if (!controller.isClosed) {
                    controller.add(
                      CardDeleted(cardId: card.id, boardId: item.boardId),
                    );
                  }
                },
              ),
            ),
          ),
        );
      } catch (error) {
        if (!context.mounted) return;
        if (loading.isActive) navigator.removeRoute(loading);
        showAppSnackBar(
          context,
          error is Failure
              ? error.message
              : 'Không thể tải chi tiết thẻ công việc.',
        );
      } finally {
        if (navigator.mounted && loading.isActive) {
          navigator.removeRoute(loading);
        }
        await cardBloc?.close();
      }
      return;
    }

    // Trường hợp 2: Thông báo cấp Bảng (như được mời vào Bảng)
    if (item.boardId.isNotEmpty) {
      try {
        final account = currentAccountId();
        if (item.userId.isNotEmpty &&
            account != null &&
            item.userId != account) {
          return;
        }
        final board = await boards.getBoardById(item.boardId);
        if (account != currentAccountId()) return;

        if (!context.mounted) return;
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => context.read<BoardDetailBuilder>()(board),
          ),
        );
      } catch (error) {
        if (context.mounted) {
          showAppSnackBar(
            context,
            error is Failure ? error.message : 'Không thể mở bảng công việc.',
          );
        }
      }
    }
  }
}

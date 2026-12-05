import '../widgets/card_delete_dialog.dart';
import '../widgets/card_dependencies_section.dart';
import '../widgets/card_detail_header.dart';
import '../widgets/card_cover_section.dart';
import '../widgets/card_editor.dart';
import '../widgets/card_discussion_panel.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_snack_bar.dart';
import '../bloc/board_bloc.dart';
import '../bloc/board_state.dart';
import '../bloc/card_bloc.dart';
import '../bloc/card_state.dart';
import '../../domain/entities/board_member.dart';
import '../../domain/entities/kanban_card.dart';
import '../../domain/entities/board_column.dart';
import '../../domain/repositories/card_dependency_repository.dart';
import '../../../attachment/presentation/bloc/attachment_bloc.dart';
import '../../../attachment/presentation/bloc/attachment_event.dart';
import '../../../attachment/presentation/widgets/attachment_section_widget.dart';
import '../../../comment/presentation/bloc/comment_bloc.dart';
import '../../../comment/presentation/bloc/comment_event.dart';

class CardDetailScreen extends StatefulWidget {
  final KanbanCard card;
  final String boardTitle;
  final List<BoardColumn> columns;
  final List<BoardMember> members;
  final ValueChanged<KanbanCard> onUpdateCard;
  final VoidCallback onDeleteCard;
  final AttachmentBloc attachmentBloc;
  final CommentBloc commentBloc;
  final String? currentUserId, currentUserAvatar;
  final bool initialScrollToComments;
  final String? targetCommentId;
  final bool autoFocusComment;
  final bool publicView;
  final String? initialReplyUserName;

  const CardDetailScreen({
    super.key,
    required this.card,
    required this.boardTitle,
    required this.columns,
    this.members = const [],
    required this.onUpdateCard,
    required this.onDeleteCard,
    required this.attachmentBloc,
    required this.commentBloc,
    this.currentUserId,
    this.currentUserAvatar,
    this.initialScrollToComments = false,
    this.targetCommentId,
    this.autoFocusComment = false,
    this.publicView = false,
    this.initialReplyUserName,
  });

  @override
  State<CardDetailScreen> createState() => _CardDetailScreenState();
}

class _CardDetailScreenState extends State<CardDetailScreen> {
  StreamSubscription<CardState>? _cardSubscription;
  bool _unavailable = false;
  String _unavailableMessage = 'Thẻ đã được xóa.';
  late KanbanCard _currentCard;
  final _editorKey = GlobalKey<CardEditorState>();
  bool _isEditingDescription = false;
  late List<BoardMember> _currentMembers;
  bool get _hasWritePermission {
    if (widget.publicView) return false;
    final user = widget.currentUserId;
    final boardId = widget.card.boardId;
    if (user == null ||
        BoardMember.canWriteBoard(user, boardId, _currentMembers)) {
      return true;
    }
    final boards = context.read<BoardBloc?>()?.state;
    return boards is BoardLoaded &&
        boards.boards.any(
          (board) => board.id == boardId && board.ownerId == user,
        );
  }

  bool get _canWrite => !_unavailable && _hasWritePermission;
  late AttachmentBloc _attachmentBloc;

  late CommentBloc _commentBloc;

  @override
  void initState() {
    super.initState();
    _currentCard = widget.card;
    try {
      final cards = context.read<CardBloc>();
      _cardSubscription = cards.stream.listen(_handleCardState);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _handleCardState(cards.state);
      });
    } catch (_) {
    }
    _attachmentBloc = widget.attachmentBloc;
    _commentBloc = widget.commentBloc;
    _currentMembers = List.from(widget.members);

    if (!widget.publicView) _loadMembersIfNeeded();
  }

  void _notifyCardChanged(KanbanCard card) {
    if (mounted && _canWrite) widget.onUpdateCard(card);
  }

  void _handleCardState(CardState state) {
    if (!mounted) return;
    if (state is CardFailureState && state.accessDenied) {
      _markUnavailable(state.message);
      return;
    }
    if (_unavailable) return;
    if (state is CardFailureState) {
      showAppSnackBar(context, state.message);
      return;
    }
    if (state is! CardLoaded) return;
    for (final card in state.cards) {
      if (card.id == widget.card.id) {
        if (card != _currentCard) setState(() => _currentCard = card);
        return;
      }
    }
    _markUnavailable('Thẻ đã được xóa.');
  }

  void _markUnavailable(String message) {
    if (_unavailable && _unavailableMessage == message) return;
    setState(() {
      _unavailable = true;
      _unavailableMessage = message;
    });
    FocusScope.of(context).unfocus();
    dismissScreenSnackBars(context);
    final route = ModalRoute.of(context);
    if (route != null && route.isActive) {
      Navigator.of(context).popUntil((candidate) => candidate == route);
    }
  }

  @override
  void dispose() {
    _cardSubscription?.cancel();
    super.dispose();
  }

  void _confirmDeleteCard() {
    showDialog(
      context: context,
      builder: (dialogCtx) => CardDeleteDialog(
        title: _currentCard.title,
        onConfirm: () {
          if (!_canWrite) return;
          Navigator.of(dialogCtx).pop();
          Navigator.of(context).pop();
          widget.onDeleteCard();
        },
      ),
    );
  }

  String _getColumnTitle(String colId) {
    for (final col in widget.columns) {
      if (col.id == colId) return col.title;
    }
    return 'Cột';
  }

  void _scheduleActivityLogSync() {
    Future.delayed(const Duration(milliseconds: 450), () {
      if (mounted) _syncLatestActivityLogs();
    });
    Future.delayed(const Duration(milliseconds: 1200), () {
      if (mounted) _syncLatestActivityLogs();
    });
  }

  Future<void> _syncLatestActivityLogs() async {
    try {
      final logs = await _commentBloc.repository.getActivityLogs(
        _currentCard.id,
      );
      if (!mounted) return;
      for (final log in logs) {
        _commentBloc.add(ActivityLogRealtimeReceived(log));
      }
    } catch (_) {}
  }

  Future<void> _loadMembersIfNeeded() async {
    final user = widget.currentUserId;
    if (_currentMembers.isNotEmpty &&
        (user == null ||
            _currentMembers.any((member) => member.userId == user))) {
      return;
    }
    try {
      final members = await context
          .read<BoardBloc>()
          .repository
          .fetchBoardMembers(widget.card.boardId);
      if (mounted) {
        setState(() {
          _currentMembers = members;
        });
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final currentColumnTitle = _getColumnTitle(_currentCard.columnId);
    final dependencyRepository = context.read<CardDependencyRepository?>();
    final boardCardState = context.watch<CardBloc?>()?.state;
    final boardCards = boardCardState is CardLoaded
        ? boardCardState.cards
        : const <KanbanCard>[];
    final header = CardDetailHeader(
      boardTitle: widget.boardTitle,
      columnTitle: currentColumnTitle,
      editingDescription: _canWrite && _isEditingDescription,
      onBack: () {
        if (_canWrite) _editorKey.currentState?.saveTitle();
        Navigator.of(context).pop(_canWrite ? _currentCard : null);
      },
      onDelete: _canWrite ? _confirmDeleteCard : null,
      showDelete: _hasWritePermission,
      onCancelDescription: () => _editorKey.currentState?.cancelDescription(),
      onConfirmDescription: () => _editorKey.currentState?.confirmDescription(),
      onBeginConfirmation: () =>
          _editorKey.currentState?.beginDescriptionConfirmation(),
    );

    return BlocProvider.value(
      value: _attachmentBloc,
      child: PopScope(
        canPop: true,
        onPopInvokedWithResult: (didPop, result) {
          if (_canWrite) _editorKey.currentState?.saveTitle();
        },
        child: _unavailable
            ? Scaffold(
                backgroundColor: Theme.of(context).scaffoldBackgroundColor,
                appBar: header,
                body: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      _unavailableMessage,
                      textAlign: TextAlign.center,
                      style: AppTypography.bodyMedium.copyWith(
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                  ),
                ),
              )
            : CardDiscussionPanel(
                allowComments: !widget.publicView,
                appBar: header,
                cardId: _currentCard.id,
                bloc: _commentBloc,
                members: _currentMembers,
                permissionMembers: widget.members,
                currentUserId: widget.currentUserId,
                currentUserAvatar: widget.currentUserAvatar,
                initialScrollToComments: widget.initialScrollToComments,
                targetCommentId: widget.targetCommentId,
                autoFocusComment: widget.autoFocusComment,
                initialReplyUserName: widget.initialReplyUserName,
                onCountChanged: (count) {
                  if (_currentCard.commentsCount != count) {
                    setState(() {
                      _currentCard = _currentCard.copyWith(
                        commentsCount: count,
                      );
                    });
                    _notifyCardChanged(_currentCard);
                  }
                },
                leading: SliverMainAxisGroup(
                  slivers: [
                    if (_currentCard.coverUrl != null &&
                        _currentCard.coverUrl!.isNotEmpty) ...[
                      SliverToBoxAdapter(
                        child: CardCoverSection(
                          coverUrl: _currentCard.coverUrl!,
                          onRemove: !_canWrite
                              ? null
                              : () {
                                  _attachmentBloc.add(
                                    RemoveCoverEvent(
                                      cardId: _currentCard.id,
                                      coverPath: _currentCard.coverUrl!,
                                    ),
                                  );
                                  setState(() {
                                    _currentCard = _currentCard.copyWith(
                                      clearCoverUrl: true,
                                    );
                                  });
                                  _notifyCardChanged(_currentCard);
                                  _scheduleActivityLogSync();
                                },
                        ),
                      ),
                    ],

                    CardEditor(
                      key: _editorKey,
                      asSliver: true,
                      card: _currentCard,
                      members: _currentMembers,
                      enabled: _canWrite,
                      onChanged: (card) {
                        setState(() {
                          _currentCard = card;
                        });
                        _notifyCardChanged(card);
                      },
                      onDescriptionEditingChanged: (editing) {
                        setState(() {
                          _isEditingDescription = editing;
                        });
                      },
                      onActivityChanged: _scheduleActivityLogSync,
                    ),
                    if (dependencyRepository != null)
                      SliverToBoxAdapter(
                        child: CardDependenciesSection(
                          boardId: _currentCard.boardId,
                          card: _currentCard,
                          boardCards: boardCards,
                          canWrite: _canWrite,
                          repository: dependencyRepository,
                        ),
                      ),
                  ],
                ),
                attachmentSliver: AttachmentSectionWidget(
                  asSliver: true,
                  readOnly: !_canWrite,
                  boardId: widget.card.boardId,
                  cardId: _currentCard.id,
                  coverUrl: _currentCard.coverUrl,
                  onCoverChanged: (newCoverUrl) {
                    setState(() {
                      if (newCoverUrl == null) {
                        _currentCard = _currentCard.copyWith(
                          clearCoverUrl: true,
                        );
                      } else {
                        _currentCard = _currentCard.copyWith(
                          coverUrl: newCoverUrl,
                        );
                      }
                    });
                    _notifyCardChanged(_currentCard);
                    _scheduleActivityLogSync();
                  },
                  onAttachmentCountChanged: (count) {
                    if (_currentCard.attachmentsCount == count) return;
                    setState(() {
                      _currentCard = _currentCard.copyWith(
                        attachmentsCount: count,
                      );
                    });
                    _notifyCardChanged(_currentCard);
                    _scheduleActivityLogSync();
                  },
                ),
              ),
      ),
    );
  }
}

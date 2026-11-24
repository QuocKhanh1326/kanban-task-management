import 'card_discussion_feed.dart';
import 'card_feed_avatar.dart';
import 'card_activity_text.dart';
import 'card_comment_tile.dart';
import 'card_mention_picker.dart';
import 'card_comment_bar.dart';

import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/widgets/delete_confirmation_dialog.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/widgets/app_snack_bar.dart';
import '../../domain/entities/board_member.dart';
import '../../../comment/presentation/bloc/comment_bloc.dart';
import '../../../comment/presentation/bloc/comment_event.dart';
import '../../../comment/presentation/bloc/comment_state.dart';
import '../../../comment/domain/entities/activity_log.dart';
import '../../../comment/domain/entities/comment.dart';

class CardDiscussionPanel extends StatefulWidget {
  final PreferredSizeWidget appBar;
  final String cardId;
  final CommentBloc bloc;
  final Widget leading;
  final Widget attachmentSliver;
  final List<BoardMember> members, permissionMembers;
  final ValueChanged<int> onCountChanged;
  final bool initialScrollToComments, autoFocusComment;
  final bool allowComments;
  final String? targetCommentId, initialReplyUserName;
  final String? currentUserId, currentUserAvatar;
  const CardDiscussionPanel({
    super.key,
    required this.appBar,
    this.currentUserId,
    this.currentUserAvatar,
    required this.cardId,
    required this.bloc,
    required this.leading,
    required this.attachmentSliver,
    required this.members,
    required this.permissionMembers,
    required this.onCountChanged,
    this.initialScrollToComments = false,
    this.autoFocusComment = false,
    this.allowComments = true,
    this.targetCommentId,
    this.initialReplyUserName,
  });
  @override
  State<CardDiscussionPanel> createState() => _CardDiscussionPanelState();
}

class _CardDiscussionPanelState extends State<CardDiscussionPanel> {
  late TextEditingController _commentController;
  // Trạng thái gợi ý nhắc tên thành viên (@mention), chỉnh sửa và trả lời bình luận
  bool _showMentionPopup = false;
  String _mentionQuery = '';
  String? _editingCommentId;
  String? _replyingToUserName;
  late FocusNode _commentFocusNode;
  final TextEditingController _editCommentController = TextEditingController();

  // Quản lý cuộn trang và vị trí mục bình luận
  late final ScrollController _scrollController;
  final GlobalKey _commentsSectionKey = GlobalKey();
  final Map<String, GlobalKey> _commentItemKeys = {};
  bool _hasScrolledToTargetComment = false;

  void _scrollToTargetCommentIfNeeded() {
    if (_hasScrolledToTargetComment) return;
    final targetId = widget.targetCommentId;
    if (targetId == null || targetId.isEmpty) return;

    final key = _commentItemKeys[targetId];
    if (key?.currentContext != null) {
      _hasScrolledToTargetComment = true;
      Scrollable.ensureVisible(
        key!.currentContext!,
        alignment: 0.3,
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeInOut,
      );
    } else if (_commentsSectionKey.currentContext != null) {
      // Phần tử bình luận mục tiêu chưa được dựng do nằm ngoài khung nhìn ảo hóa.
      // Bước 1: Cuộn tới vùng đầu danh sách bình luận để SliverList dựng các phần tử lân cận.
      Scrollable.ensureVisible(
        _commentsSectionKey.currentContext!,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      ).then((_) {
        if (!mounted || _hasScrolledToTargetComment) return;
        // Bước 2: Sau khi vùng bình luận vào khung nhìn, kiểm tra lại nếu phần tử mục tiêu đã dựng.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || _hasScrolledToTargetComment) return;
          final retryKey = _commentItemKeys[targetId];
          if (retryKey?.currentContext != null) {
            _hasScrolledToTargetComment = true;
            Scrollable.ensureVisible(
              retryKey!.currentContext!,
              alignment: 0.3,
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeInOut,
            );
          }
        });
      });
    }
  }

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();
    _commentController = TextEditingController();
    _commentFocusNode = FocusNode();
    _commentController.addListener(_handleCommentInputChanged);
    // Tự động cuộn đến đúng bình luận mục tiêu hoặc khu vực bình luận
    if (widget.initialScrollToComments || widget.targetCommentId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        Future.delayed(const Duration(milliseconds: 350), () {
          if (!mounted) return;
          _scrollToTargetCommentIfNeeded();
          if (!_hasScrolledToTargetComment &&
              _commentsSectionKey.currentContext != null) {
            Scrollable.ensureVisible(
              _commentsSectionKey.currentContext!,
              duration: const Duration(milliseconds: 400),
              curve: Curves.easeInOut,
            );
          } else if (!_hasScrolledToTargetComment &&
              _scrollController.hasClients) {
            _scrollController.animateTo(
              _scrollController.position.maxScrollExtent,
              duration: const Duration(milliseconds: 400),
              curve: Curves.easeInOut,
            );
          }
        });
      });
    }

    // Tự động kích hoạt phản hồi bình luận khi mở từ nút Trả lời trên thông báo
    if (widget.autoFocusComment && widget.allowComments) {
      if (widget.initialReplyUserName != null &&
          widget.initialReplyUserName!.trim().isNotEmpty) {
        final target = widget.initialReplyUserName!.trim();
        _replyingToUserName = target;
        _commentController.text = '@$target ';
        _commentController.selection = TextSelection.collapsed(
          offset: _commentController.text.length,
        );
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _commentFocusNode.requestFocus();
        }
      });
    }
  }

  @override
  void dispose() {
    _commentController.removeListener(_handleCommentInputChanged);
    _commentController.dispose();
    _commentFocusNode.dispose();
    _editCommentController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _handleCommentInputChanged() {
    final text = _commentController.text;
    final pos = _commentController.selection.baseOffset;
    final effectivePos = pos >= 0 && pos <= text.length ? pos : text.length;
    final textBefore = text.substring(0, effectivePos);
    final atIndex = textBefore.lastIndexOf('@');

    if (atIndex != -1) {
      final query = textBefore.substring(atIndex + 1);
      if (!query.contains('\n') && !query.contains(' ')) {
        if (!_showMentionPopup || _mentionQuery != query) {
          setState(() {
            _showMentionPopup = true;
            _mentionQuery = query.toLowerCase();
          });
        }
        return;
      }
    }

    if (_showMentionPopup) {
      setState(() {
        _showMentionPopup = false;
        _mentionQuery = '';
      });
    }
  }

  void _onMentionIconTapped() {
    final text = _commentController.text;
    if (!text.endsWith('@')) {
      final appendText = text.isEmpty || text.endsWith(' ') ? '@' : ' @';
      _commentController.text = '$text$appendText';
      _commentController.selection = TextSelection.collapsed(
        offset: _commentController.text.length,
      );
    }
    setState(() {
      _showMentionPopup = true;
      _mentionQuery = '';
    });
  }

  void _onSelectMentionMember(BoardMember member) {
    final text = _commentController.text;
    final pos = _commentController.selection.baseOffset;
    final effectivePos = pos >= 0 && pos <= text.length ? pos : text.length;
    final textBefore = text.substring(0, effectivePos);
    final textAfter = text.substring(effectivePos);
    final atIndex = textBefore.lastIndexOf('@');

    final prefix = atIndex != -1
        ? textBefore.substring(0, atIndex)
        : textBefore;
    final memberName = member.name;
    final insertText = '@$memberName ';
    final newText = '$prefix$insertText$textAfter';

    _commentController.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(
        offset: prefix.length + insertText.length,
      ),
    );

    setState(() {
      _showMentionPopup = false;
      _mentionQuery = '';
    });
  }

  void _addComment() {
    FocusManager.instance.primaryFocus?.unfocus();
    final text = _commentController.text.trim();
    if (text.isNotEmpty) {
      widget.bloc.add(
        CommentAddSubmitted(cardId: widget.cardId, content: text),
      );
      _commentController.clear();
      setState(() {
        _showMentionPopup = false;
        _mentionQuery = '';
        _replyingToUserName = null;
      });
    }
  }

  // Bắt đầu luồng phản hồi bình luận: điền sẵn @tên và focus vào ô nhập
  void _replyToComment(Comment comment) {
    final targetName = comment.userName ?? 'Thành viên';
    setState(() {
      _replyingToUserName = targetName;
      final mentionTag = '@$targetName ';
      if (!_commentController.text.contains(mentionTag)) {
        _commentController.text = '$mentionTag${_commentController.text}';
      }
      _commentController.selection = TextSelection.collapsed(
        offset: _commentController.text.length,
      );
    });
    _commentFocusNode.requestFocus();
  }

  // Hủy trạng thái phản hồi bình luận
  void _cancelReply() {
    setState(() {
      if (_replyingToUserName != null) {
        final mentionTag = '@$_replyingToUserName ';
        if (_commentController.text.startsWith(mentionTag)) {
          _commentController.text = _commentController.text.substring(
            mentionTag.length,
          );
        }
      }
      _replyingToUserName = null;
    });
  }

  void _deleteComment(String commentId) {
    showDialog(
      context: context,
      builder: (dialogCtx) => DeleteConfirmationDialog(
        title: 'Xác nhận xóa bình luận',
        confirmLabel: 'Xóa bình luận',
        message: const [
          TextSpan(text: 'Bạn có chắc chắn muốn xóa bình luận này không?'),
        ],
        onConfirm: () {
          Navigator.pop(dialogCtx);
          widget.bloc.add(CommentDeleteSubmitted(commentId));
        },
      ),
    );
  }

  void _startEditComment(Comment comment) {
    setState(() {
      _editingCommentId = comment.id;
      _editCommentController.text = comment.content;
    });
  }

  void _cancelEditComment() {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _editingCommentId = null;
      _editCommentController.clear();
    });
  }

  void _submitEditComment(String commentId) {
    FocusManager.instance.primaryFocus?.unfocus();
    final updatedText = _editCommentController.text.trim();
    if (updatedText.isEmpty) return;

    widget.bloc.add(
      CommentUpdateSubmitted(commentId: commentId, content: updatedText),
    );
    setState(() {
      _editingCommentId = null;
      _editCommentController.clear();
    });
  }

  Widget _buildCommentCard(
    Comment comment, {
    required bool canEdit,
    required bool canDelete,
  }) => CardCommentTile(
    key: _commentItemKeys.putIfAbsent(comment.id, () => GlobalKey()),
    comment: comment,
    members: widget.members,
    canEdit: widget.allowComments && canEdit,
    canDelete: widget.allowComments && canDelete,
    isEditing: _editingCommentId == comment.id,
    editController: _editCommentController,
    onEdit: () => _startEditComment(comment),
    onDelete: () => _deleteComment(comment.id),
    onSubmit: () => _submitEditComment(comment.id),
    onCancel: _cancelEditComment,
    onReply: widget.allowComments ? () => _replyToComment(comment) : null,
  );
  Widget _buildActivityLogItem(ActivityLog log) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CardFeedAvatar(avatarUrl: log.userAvatar, userName: log.userName),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CardActivityText(log: log),
                const SizedBox(height: 3),
                Text(
                  formatFeedTimestamp(log.createdAt),
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMentionPickerPopup() => CardMentionPicker(
    members: widget.members,
    query: _mentionQuery,
    onSelect: _onSelectMentionMember,
    onClose: () {
      setState(() {
        _showMentionPopup = false;
        _mentionQuery = '';
      });
    },
  );
  @override
  Widget build(BuildContext context) {
    final isDesktop = MediaQuery.sizeOf(context).width > 600;
    final width = BoxConstraints(maxWidth: isDesktop ? 680 : double.infinity);
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: widget.appBar,
      resizeToAvoidBottomInset: false,
      body: SafeArea(
        top: false,
        bottom: false,
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () => FocusScope.of(context).unfocus(),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: width,
              child: BlocConsumer<CommentBloc, CommentState>(
                bloc: widget.bloc,
                listener: (context, state) {
                  if (state is CommentFailureState) {
                    showAppSnackBar(context, state.message);
                  }
                  if (state is CommentLoaded) {
                    if (state.errorMessage != null) {
                      showAppSnackBar(context, state.errorMessage!);
                    }
                    if (widget.targetCommentId != null &&
                        !_hasScrolledToTargetComment) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        Future.delayed(const Duration(milliseconds: 200), () {
                          if (mounted) {
                            _scrollToTargetCommentIfNeeded();
                          }
                        });
                      });
                    }
                    widget.onCountChanged(state.comments.length);
                  }
                },
                builder: (context, state) {
                  return CustomScrollView(
                    controller: _scrollController,
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    slivers: [
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                        sliver: widget.leading,
                      ),
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                        sliver: widget.attachmentSliver,
                      ),
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                        sliver: CardDiscussionFeed(
                          headerKey: _commentsSectionKey,
                          asSliver: true,
                          state: state,
                          currentUserId: widget.currentUserId,
                          currentUserAvatar: widget.currentUserAvatar,
                          bloc: widget.bloc,
                          permissionMembers: widget.permissionMembers,
                          commentBuilder: (comment, canEdit, canDelete) =>
                              _buildCommentCard(
                                comment,
                                canEdit: canEdit,
                                canDelete: canDelete,
                              ),
                          activityBuilder: _buildActivityLogItem,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: !widget.allowComments
          ? null
          : SafeArea(
              top: false,
              bottom: false,
              child: Align(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: width,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_showMentionPopup) _buildMentionPickerPopup(),
                      CardCommentBar(
                        controller: _commentController,
                        focusNode: _commentFocusNode,
                        replyingToUserName: _replyingToUserName,
                        onCancelReply: _cancelReply,
                        onAddComment: _addComment,
                        onMentionPressed: _onMentionIconTapped,
                        currentUserAvatar: widget.currentUserAvatar,
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

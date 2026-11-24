import 'package:flutter/material.dart';

import '../../../../core/services/account_image_cache.dart';
import '../../domain/entities/board_member.dart';
import '../../../comment/presentation/bloc/comment_bloc.dart';
import '../../../comment/presentation/bloc/comment_event.dart';
import '../../../comment/presentation/bloc/comment_state.dart';
import '../../../comment/domain/entities/activity_log.dart';
import '../../../comment/domain/entities/comment.dart';

class CardDiscussionFeed extends StatefulWidget {
  final CommentState state;
  final CommentBloc bloc;
  final List<BoardMember> permissionMembers;
  final Widget Function(Comment, bool, bool) commentBuilder;
  final Widget Function(ActivityLog) activityBuilder;
  final String? currentUserId, currentUserAvatar;
  final Key? headerKey;
  final bool asSliver;

  const CardDiscussionFeed({
    super.key,
    this.currentUserId,
    this.currentUserAvatar,
    this.headerKey,
    this.asSliver = false,
    required this.state,
    required this.bloc,
    required this.permissionMembers,
    required this.commentBuilder,
    required this.activityBuilder,
  });

  @override
  State<CardDiscussionFeed> createState() => _CardDiscussionFeedState();
}

class _CardDiscussionFeedState extends State<CardDiscussionFeed> {
  List<_FeedItem> _feedItems = const [];
  bool _showActivity = true;

  @override
  void initState() {
    super.initState();
    _recomputeFeedItems();
  }

  @override
  void didUpdateWidget(covariant CardDiscussionFeed oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state != widget.state ||
        oldWidget.currentUserAvatar != widget.currentUserAvatar ||
        oldWidget.currentUserId != widget.currentUserId) {
      _recomputeFeedItems();
    }
  }

  void _recomputeFeedItems() {
    final state = widget.state;
    if (state is! CommentLoaded) {
      _feedItems = const [];
      _showActivity = true;
      return;
    }
    _showActivity = state.showActivityLogs;
    final sortedComments = List<Comment>.from(state.comments)
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final sortedActivityLogs = List<ActivityLog>.from(state.activityLogs)
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    _feedItems = [
      ...sortedComments.map(_FeedItem.comment),
      if (_showActivity) ...sortedActivityLogs.map(_FeedItem.activityLog),
    ];
  }

  Widget _buildHeader(BuildContext context) {
    return Container(
      key: widget.headerKey,
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Icon(
                Icons.chat_bubble_outline_rounded,
                size: 16,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Text(
                'Hoạt động',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ],
          ),
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () {
              widget.bloc.add(const ToggleActivityLogsVisibility());
            },
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 5,
              ),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: Theme.of(context).colorScheme.outlineVariant,
                  width: 1,
                ),
              ),
              child: Text(
                _showActivity ? 'Ẩn chi tiết' : 'Hiện chi tiết',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildItem(BuildContext context, int index) {
    final item = _feedItems[index];
    if (item.comment != null) {
      final comment = item.comment!;
      final currentUserId = widget.currentUserId ?? '';
      final isOwner = widget.permissionMembers.any(
        (m) => m.userId == currentUserId && m.role == 'owner',
      );
      final canEdit = comment.userId == currentUserId;
      final canDelete = comment.userId == currentUserId || isOwner;
      final hasAvatar = comment.userAvatar?.trim().isNotEmpty == true;
      final avatar = widget.currentUserAvatar?.trim();
      // Ảnh vừa đổi trong hồ sơ được ưu tiên hơn ảnh còn trong bộ nhớ đệm.
      final displayed =
          canEdit &&
              avatar != null &&
              avatar.isNotEmpty &&
              (!hasAvatar ||
                  avatar.startsWith(
                    AccountImageCache.privateAvatarPrefix,
                  ))
          ? comment.copyWith(userAvatar: avatar)
          : comment;
      return widget.commentBuilder(displayed, canEdit, canDelete);
    } else {
      final log = item.activityLog!;
      return widget.activityBuilder(log);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    if (widget.asSliver) {
      if (state is CommentLoading) {
        return SliverMainAxisGroup(
          slivers: [
            SliverToBoxAdapter(child: _buildHeader(context)),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      }
      return SliverMainAxisGroup(
        slivers: [
          SliverToBoxAdapter(child: _buildHeader(context)),
          if (_feedItems.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  'Chưa có bình luận hoặc hoạt động nào.',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 12,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
            )
          else
            SliverList.builder(
              itemCount: _feedItems.length,
              itemBuilder: _buildItem,
            ),
        ],
      );
    }

    if (state is CommentLoading) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: SizedBox(
            height: 20,
            width: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildHeader(context),
        if (_feedItems.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(
              'Chưa có bình luận hoặc hoạt động nào.',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 12,
                fontStyle: FontStyle.italic,
              ),
            ),
          )
        else
          ...List.generate(
            _feedItems.length,
            (index) => _buildItem(context, index),
          ),
      ],
    );
  }
}

// Lớp đóng gói phần tử trong luồng hội thoại kết hợp bình luận và nhật ký
class _FeedItem {
  final DateTime createdAt;
  final Comment? comment;
  final ActivityLog? activityLog;

  _FeedItem.comment(this.comment)
    : createdAt = comment!.createdAt,
      activityLog = null;

  _FeedItem.activityLog(this.activityLog)
    : createdAt = activityLog!.createdAt,
      comment = null;
}

// Thanh nhập bình luận ghim đáy (Sticky Bottom Comment Bar)
// Lắng nghe viewInsets độc lập để không rebuild toàn bộ CardDetailScreen

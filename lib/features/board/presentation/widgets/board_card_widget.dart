import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/avatar_utils.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/account_image_provider.dart';
import '../../domain/entities/board.dart';

// Thẻ hiển thị thông tin bảng Kanban trên Dashboard
class BoardCardWidget extends StatelessWidget {
  final Board board;
  final VoidCallback onTap;
  final VoidCallback? onToggleStar;
  final VoidCallback? onLongPress;

  const BoardCardWidget({
    super.key,
    required this.board,
    required this.onTap,
    this.onToggleStar,
    this.onLongPress,
  });

  Color _parseHex(String hex) {
    try {
      return Color(int.parse(hex.replaceFirst('#', '0xFF')));
    } catch (_) {
      return const Color(0xFF1460EF);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accentColor = _parseHex(board.backgroundColor);
    final progressPercent = (board.progress * 100).round();

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: accentColor.withValues(alpha: 0.35),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: accentColor.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Hàng trên: thanh màu dọc, tiêu đề, phân loại và nút ghim sao
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 5,
                      height: 40,
                      decoration: BoxDecoration(
                        color: accentColor,
                        borderRadius: BorderRadius.circular(2.5),
                        boxShadow: [
                          BoxShadow(
                            color: accentColor.withValues(alpha: 0.6),
                            blurRadius: 8,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            board.title,
                            style: AppTypography.h3.copyWith(fontSize: 15),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 5),
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: accentColor.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  _getCategoryName(board.category)
                                      .toUpperCase(),
                                  style: TextStyle(
                                    color: accentColor,
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  board.taskCountsKnown
                                      ? '• ${board.totalTasks} việc'
                                      : 'Chưa đồng bộ số việc',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.bodySmall.copyWith(
                                    fontSize: 11,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!board.isArchived)
                          GestureDetector(
                            onTap: onToggleStar,
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Icon(
                                board.isStarred
                                    ? Icons.star_rounded
                                    : Icons.star_outline_rounded,
                                size: 18,
                                color: board.isStarred
                                    ? const Color(0xFFFBBF24)
                                    : Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                              ),
                            ),
                          ),
                        const SizedBox(width: 2),
                        Icon(
                          board.isArchived
                              ? Icons.unarchive_outlined
                              : Icons.arrow_outward_rounded,
                          size: 16,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ],
                ),

                const SizedBox(height: 14),

                // Thanh tiến độ hoàn thành
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Tiến độ',
                      style: AppTypography.bodySmall.copyWith(
                        fontSize: 11,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      board.taskCountsKnown
                          ? '${board.doneTasks}/${board.totalTasks} xong ($progressPercent%)'
                          : '—',
                      style: AppTypography.bodySmall.copyWith(
                        fontSize: 11,
                        color: Theme.of(context).colorScheme.onSurface,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: board.totalTasks == 0 ? 0.0 : board.progress,
                    minHeight: 5,
                    backgroundColor: Theme.of(context).scaffoldBackgroundColor,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      progressPercent == 100
                          ? AppTheme.successOf(context)
                          : Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),

                const SizedBox(height: 12),
                Divider(
                  color: Theme.of(context).colorScheme.outlineVariant
                      .withValues(alpha: 0.6),
                  height: 1,
                  thickness: 1,
                ),
                const SizedBox(height: 10),

                // Số lượng và ảnh đại diện thành viên.
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.people_outline_rounded,
                          size: 14,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          board.membersCount == 0
                              ? 'Chưa đồng bộ thành viên'
                              : '${board.membersCount} thành viên',
                          style: AppTypography.bodySmall.copyWith(
                            fontSize: 11,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    _buildMemberAvatars(context),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMemberAvatars(BuildContext context) {
    const avatarSize = 22.0;
    final colors = [
      const Color(0xFF6366F1),
      const Color(0xFFEC4899),
      const Color(0xFF10B981),
    ];

    return SizedBox(
      height: avatarSize,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 2,
        children: board.memberPreviews.indexed.map((entry) {
          final (index, member) = entry;
          final avatar = member.avatarUrl?.trim();
          final hasAvatar = avatar != null && avatar.isNotEmpty;
          final fallbackColor = colors[index % colors.length];
          final initials = Center(
            child: Text(
              extractInitials(member.name),
              style: const TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
          );
          return Container(
            width: avatarSize,
            height: avatarSize,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: hasAvatar
                  ? Theme.of(context).colorScheme.surfaceContainerHighest
                  : fallbackColor,
              border: Border.all(
                color: Theme.of(context).colorScheme.surface,
                width: 1,
              ),
            ),
            child: !hasAvatar
                ? initials
                : ClipOval(
                    child: Image(
                      image: ResizeImage(
                        AccountImageProvider.of(context, avatar),
                        width:
                            (avatarSize *
                                    MediaQuery.devicePixelRatioOf(context))
                                .ceil(),
                      ),
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                      errorBuilder: (_, _, _) => ColoredBox(
                        color: fallbackColor,
                        child: initials,
                      ),
                    ),
                  ),
          );
        }).toList(),
      ),
    );
  }

  String _getCategoryName(String category) {
    switch (category.toLowerCase()) {
      case 'active':
        return 'Hoạt động';
      case 'personal':
        return 'Cá nhân';
      case 'shared':
        return 'Chia sẻ';
      default:
        return category;
    }
  }
}

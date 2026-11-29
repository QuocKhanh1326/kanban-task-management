import '../../../../core/utils/avatar_utils.dart';
import '../../../../core/widgets/account_image_provider.dart';
import '../../domain/entities/card_assignee.dart';

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';

import '../../../attachment/presentation/attachment_media_cache.dart';
import '../../domain/entities/kanban_card.dart';
import 'card_cover_banner_widget.dart';

// Widget hiển thị Thẻ công việc (CardItemWidget) chuẩn thiết kế giao diện
class CardItemWidget extends StatelessWidget {
  final KanbanCard card;
  final VoidCallback? onTap;
  final String? priority;
  final List<String>? labels;
  final String? assigneeAvatarUrl;

  const CardItemWidget({
    super.key,
    required this.card,
    this.onTap,
    this.priority,
    this.labels,
    this.assigneeAvatarUrl,
  });

  @override
  Widget build(BuildContext context) {
    final localCoverFile = AttachmentMediaCache.maybeOf(context)
        ?.localFile(card.coverUrl);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Theme.of(context).colorScheme.outlineVariant,
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(12),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Hiển thị ảnh bìa thẻ nếu có (tự động làm mới khi hết hạn)
              if (card.coverUrl != null && card.coverUrl!.isNotEmpty)
                LayoutBuilder(
                  builder: (context, constraints) => CardCoverBannerWidget(
                    coverUrl: card.coverUrl!,
                    localCoverFile: localCoverFile,
                    height: 150,
                    cacheWidth:
                        constraints.hasBoundedWidth && constraints.maxWidth > 0
                        ? (constraints.maxWidth *
                                  MediaQuery.devicePixelRatioOf(context))
                              .ceil()
                        : null,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(11),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Danh sách nhãn phân loại (hiển thị từ card.labels hoặc fallback)
                    if (card.labels.isNotEmpty ||
                        (labels != null && labels!.isNotEmpty)) ...[
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children:
                            (card.labels.isNotEmpty
                                    ? card.labels.map(
                                        (l) => {
                                          'name': l.name,
                                          'color': l.colorHex,
                                        },
                                      )
                                    : labels!.map(
                                        (l) => {'name': l, 'color': '#6366F1'},
                                      ))
                                .map((labelData) {
                                  final hex = labelData['color']!;
                                  Color color;
                                  try {
                                    final buffer = StringBuffer();
                                    if (hex.length == 6 || hex.length == 7) {
                                      buffer.write('ff');
                                    }
                                    buffer.write(hex.replaceFirst('#', ''));
                                    color = Color(
                                      int.parse(buffer.toString(), radix: 16),
                                    );
                                  } catch (_) {
                                    color = const Color(0xFF6366F1);
                                  }

                                  final labelName = labelData['name'] ?? '';
                                  return Container(
                                    padding: labelName.isNotEmpty
                                        ? const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 2.5,
                                          )
                                        : EdgeInsets.zero,
                                    decoration: BoxDecoration(
                                      color: color,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: labelName.isNotEmpty
                                        ? Text(
                                            labelName,
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w600,
                                              color: AppTheme.onColor(color),
                                            ),
                                          )
                                        : const SizedBox(width: 22, height: 14),
                                  );
                                })
                                .toList(),
                      ),
                      const SizedBox(height: 8),
                    ],

                    // Tiêu đề thẻ kèm vòng tròn trạng thái hoàn thành bên trái
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          margin: const EdgeInsets.only(top: 2, right: 8),
                          width: 16,
                          height: 16,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: card.isCompleted
                                ? AppTheme.successOf(context)
                                : Colors.transparent,
                            border: Border.all(
                              color: card.isCompleted
                                  ? AppTheme.successOf(context)
                                  : Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                              width: 1.5,
                            ),
                          ),
                          child: card.isCompleted
                              ? Icon(
                                  Icons.check,
                                  size: 11,
                                  color: AppTheme.onColor(
                                    AppTheme.successOf(context),
                                  ),
                                )
                              : null,
                        ),
                        Expanded(
                          child: Text(
                            card.title,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: card.isCompleted
                                  ? Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant
                                  : Theme.of(context).colorScheme.onSurface,
                              decoration: card.isCompleted
                                  ? TextDecoration.lineThrough
                                  : null,
                              decorationColor: card.isCompleted
                                  ? Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant
                                  : null,
                              decorationThickness: 1.4,
                              height: 1.35,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    // Thanh tiến độ % công việc phụ (Subtasks Progress Bar) ngoài thẻ Kanban
                    if (card.subtasksCount > 0) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(2),
                              child: LinearProgressIndicator(
                                value:
                                    card.completedSubtasksCount /
                                    card.subtasksCount,
                                backgroundColor: Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerHigh,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  card.completedSubtasksCount ==
                                          card.subtasksCount
                                      ? AppTheme.successOf(context)
                                      : Theme.of(context).colorScheme.primary,
                                ),
                                minHeight: 4,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${((card.completedSubtasksCount / card.subtasksCount) * 100).round()}%',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color:
                                  card.completedSubtasksCount ==
                                      card.subtasksCount
                                  ? AppTheme.successOf(context)
                                  : Theme.of(context).colorScheme.primary,
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 10),

                    // Hàng Footer thẻ (kẻ viền trên nhẹ nhàng)
                    Container(
                      padding: const EdgeInsets.only(top: 8),
                      decoration: BoxDecoration(
                        border: Border(
                          top: BorderSide(
                            color: Theme.of(context).colorScheme.outlineVariant,
                            width: 1,
                          ),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          // Các thông số chi tiết: Checklist, Tệp đính kèm, Bình luận, Hạn chót
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (card.subtasksCount > 0) ...[
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.check_box_outlined,
                                      size: 13,
                                      color:
                                          card.completedSubtasksCount ==
                                              card.subtasksCount
                                          ? AppTheme.successOf(context)
                                          : Theme.of(context)
                                                .colorScheme
                                                .primary,
                                    ),
                                    const SizedBox(width: 3),
                                    Text(
                                      '${card.completedSubtasksCount}/${card.subtasksCount}',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color:
                                            card.completedSubtasksCount ==
                                                card.subtasksCount
                                            ? AppTheme.successOf(context)
                                            : Theme.of(context)
                                                  .colorScheme
                                                  .onSurfaceVariant,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(width: 8),
                              ],
                              if (card.attachmentsCount > 0) ...[
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.attach_file,
                                      size: 13,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                                    ),
                                    const SizedBox(width: 2),
                                    Text(
                                      '${card.attachmentsCount}',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(width: 8),
                              ],
                              if (card.commentsCount > 0) ...[
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.chat_bubble_outline,
                                      size: 13,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                                    ),
                                    const SizedBox(width: 3),
                                    Text(
                                      '${card.commentsCount}',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(width: 8),
                              ],
                              if (card.dueDate != null) ...[
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.calendar_today_outlined,
                                      size: 12,
                                      color: AppTheme.warningOf(context),
                                    ),
                                    const SizedBox(width: 3),
                                    Text(
                                      '${card.dueDate!.day}/${card.dueDate!.month}',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: AppTheme.warningOf(context),
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),

                          // Danh sách avatar người phụ trách ở góc phải
                          _buildAssignees(context),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAssignees(BuildContext context) {
    final effectiveAssignees = <CardAssignee>[];
    if (card.assignees.isNotEmpty) {
      effectiveAssignees.addAll(card.assignees);
    } else if (assigneeAvatarUrl != null && assigneeAvatarUrl!.isNotEmpty) {
      effectiveAssignees.add(CardAssignee(id: '', avatar: assigneeAvatarUrl!));
    }

    if (effectiveAssignees.isEmpty) {
      return const SizedBox.shrink();
    }

    final displayAssignees = effectiveAssignees.take(3).toList();
    final remaining = effectiveAssignees.length - displayAssignees.length;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (int i = 0; i < displayAssignees.length; i++) ...[
          if (i > 0) const SizedBox(width: 2),
          _buildAvatarCircle(context, displayAssignees[i]),
        ],
        if (remaining > 0) ...[
          const SizedBox(width: 2),
          Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Theme.of(context).colorScheme.surfaceContainerHigh,
              border: Border.all(
                color: Theme.of(context)
                    .colorScheme
                    .outlineVariant
                    .withValues(alpha: 0.5),
                width: 1,
              ),
            ),
            child: Center(
              child: Text(
                '+$remaining',
                style: TextStyle(
                  fontSize: 8,
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildAvatarCircle(BuildContext context, CardAssignee member) {
    final avatar = member.avatar;
    final initial = extractInitials(member.name, fallback: '?');

    return Container(
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: Theme.of(context)
              .colorScheme
              .outlineVariant
              .withValues(alpha: 0.5),
          width: 1,
        ),
        color: Theme.of(context).colorScheme.surfaceContainerHigh,
      ),
      child: avatar.isNotEmpty
          ? ClipOval(
              child: Image(
                image: AccountImageProvider.of(context, avatar),
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => Center(
                  child: Text(
                    initial.isNotEmpty ? initial : '?',
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
              ),
            )
          : Center(
              child: Text(
                initial.isNotEmpty ? initial : '?',
                style: TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ),
    );
  }
}

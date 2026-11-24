import 'package:flutter/material.dart';

import '../../../../core/utils/avatar_utils.dart';
import '../../../../core/widgets/account_image_provider.dart';
import '../../domain/entities/app_notification.dart';

// Widget thẻ thông báo thiết kế theo mẫu phẳng tinh gọn, chữ màu đen rõ ràng
class NotificationCardItem extends StatelessWidget {
  final AppNotification notification;
  final VoidCallback onTap;
  final VoidCallback? onReply;
  final VoidCallback onLongPress;

  const NotificationCardItem({
    super.key,
    required this.notification,
    required this.onTap,
    this.onReply,
    required this.onLongPress,
  });

  // Phân tách nội dung thông báo: đưa câu dẫn lên tiêu đề và giữ câu nhắc trong khung xám
  _ParsedNotificationContent _parseNotification(AppNotification item) {
    final msg = item.message.trim();
    final rawTitle = item.title.trim();

    // Dạng 1: Trigger chuẩn từ Supabase: {Dẫn nhập}: "{Nội dung nhắc}"
    final colonQuote = msg.indexOf(': "');
    if (colonQuote != -1) {
      final prefix = msg.substring(0, colonQuote).trim();
      var quote = msg.substring(colonQuote + 3).trim();
      if (quote.endsWith('"')) {
        quote = quote.substring(0, quote.length - 1).trim();
      }
      return _ParsedNotificationContent(
        title: prefix.isNotEmpty ? prefix : rawTitle,
        quote: quote.isNotEmpty ? quote : null,
      );
    }

    // Dạng 2: Trigger phân công hoặc thông báo chung từ Supabase
    if (rawTitle == 'Bạn được nhắc tên trong bình luận' ||
        rawTitle == 'Bình luận mới trong thẻ' ||
        rawTitle == 'Bạn được phân công vào thẻ mới') {
      final colonIndex = msg.indexOf(': ');
      if (colonIndex != -1) {
        final prefix = msg.substring(0, colonIndex).trim();
        final quote = msg.substring(colonIndex + 2).trim();
        return _ParsedNotificationContent(
          title: prefix.isNotEmpty ? prefix : rawTitle,
          quote: quote.isNotEmpty ? quote : null,
        );
      }
      return _ParsedNotificationContent(
        title: msg.isNotEmpty ? msg : rawTitle,
        quote: null,
      );
    }

    // Mặc định: giữ nguyên tiêu đề và nội dung mô tả
    return _ParsedNotificationContent(
      title: rawTitle.isNotEmpty ? rawTitle : msg,
      quote: msg.isNotEmpty && msg != rawTitle ? msg : null,
    );
  }

  // Hiển thị nội dung trong khung xám với cụm @name được tô màu xanh thương hiệu
  Widget _buildQuoteContent(BuildContext context, String quote) {
    final mentionRegex = RegExp(
      r'(@[A-ZÀ-Ỹ][\p{L}0-9_]*(?:\s+[A-ZÀ-Ỹ][\p{L}0-9_]*)*|@[a-zA-Z0-9_\.]+)',
      unicode: true,
    );

    final matches = mentionRegex.allMatches(quote);
    if (matches.isEmpty) {
      return Text(
        quote,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.normal,
          color: Theme.of(context).colorScheme.onSurface,
          height: 1.35,
        ),
      );
    }

    final List<InlineSpan> spans = [];
    int lastIndex = 0;

    for (final match in matches) {
      if (match.start > lastIndex) {
        spans.add(
          TextSpan(
            text: quote.substring(lastIndex, match.start),
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.normal,
              color: Theme.of(context).colorScheme.onSurface,
              height: 1.35,
            ),
          ),
        );
      }

      spans.add(
        TextSpan(
          text: match.group(0),
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: Theme.of(context).colorScheme.primary,
            height: 1.35,
          ),
        ),
      );

      lastIndex = match.end;
    }

    if (lastIndex < quote.length) {
      spans.add(
        TextSpan(
          text: quote.substring(lastIndex),
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.normal,
            color: Theme.of(context).colorScheme.onSurface,
            height: 1.35,
          ),
        ),
      );
    }

    return Text.rich(TextSpan(children: spans));
  }

  // Trích xuất 2 chữ cái viết tắt từ họ tên người dùng hoặc tiêu đề
  String _getInitials(String? name, String fallbackTitle) {
    if (name != null && name.trim().isNotEmpty) {
      return extractInitials(name, fallback: 'KB');
    }
    return extractInitials(fallbackTitle, fallback: 'KB');
  }

  // Khởi tạo avatar tròn nền xám Slate hiện đại với chữ viết tắt màu đen
  Widget _buildAvatar(BuildContext context, AppNotification notification) {
    final initials = _getInitials(notification.actorName, notification.title);

    if (notification.actorAvatarUrl != null &&
        notification.actorAvatarUrl!.isNotEmpty) {
      return CircleAvatar(
        radius: 20,
        backgroundColor: Theme.of(context).colorScheme.outlineVariant,
        foregroundImage: AccountImageProvider.of(
          context,
          notification.actorAvatarUrl!,
        ),
        onForegroundImageError: (_, _) {},
        child: Text(
          initials,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
      );
    }

    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.outlineVariant,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Text(
        initials,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: Theme.of(context).colorScheme.onSurface,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isUnread = !notification.isRead;
    final parsed = _parseNotification(notification);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        onLongPress: onLongPress,
        child: Container(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isUnread
                  ? Theme.of(context).colorScheme.outline
                  : Theme.of(context).colorScheme.outlineVariant,
              width: 1,
            ),
            boxShadow: isUnread
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Avatar tròn nền xám Slate với chữ tắt màu đen
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    _buildAvatar(context, notification),
                    if (isUnread)
                      Positioned(
                        top: -2,
                        right: -2,
                        child: Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.primary,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Theme.of(context).colorScheme.surface,
                              width: 2,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: 12),
                // Cột nội dung thông báo, thời gian và khung trích dẫn
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Tiêu đề nội dung thông báo: đưa câu dẫn lên đây, chữ màu đen, không in đậm
                      Text(
                        parsed.title,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.normal,
                          color: Theme.of(context).colorScheme.onSurface,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 4),
                      // Dòng thời gian
                      Text(
                        notification.formattedRelativeTime,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.normal,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      // Khung trích dẫn nội dung bình luận khi có nội dung
                      if (parsed.quote != null && parsed.quote!.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: Theme.of(context)
                                .colorScheme
                                .surfaceContainerHigh,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: Theme.of(context)
                                  .colorScheme
                                  .outlineVariant,
                              width: 0.8,
                            ),
                          ),
                          child: _buildQuoteContent(context, parsed.quote!),
                        ),
                      ],
                      // Nút Trả lời nhanh hiển thị khi thông báo gắn liền với Thẻ công việc
                      if (onReply != null &&
                          notification.cardId != null &&
                          notification.cardId!.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        InkWell(
                          borderRadius: BorderRadius.circular(6),
                          onTap: onReply,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 2,
                              vertical: 4,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.reply_rounded,
                                  size: 15,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                                SizedBox(width: 4),
                                Text(
                                  'Trả lời',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .primary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// Cấu trúc dữ liệu trung gian lưu trữ tiêu đề và nội dung trích dẫn đã phân tách
class _ParsedNotificationContent {
  final String title;
  final String? quote;

  const _ParsedNotificationContent({required this.title, this.quote});
}

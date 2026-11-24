import '../../../../core/utils/avatar_utils.dart';
import '../../../../core/widgets/account_image_provider.dart';

import 'package:flutter/material.dart';

class CardFeedAvatar extends StatelessWidget {
  final String? avatarUrl, userName;
  final double size;
  final bool showBorder;
  const CardFeedAvatar({
    super.key,
    this.avatarUrl,
    this.userName,
    this.size = 32,
    this.showBorder = true,
  });
  @override
  Widget build(BuildContext context) {
    final avatarUrl = this.avatarUrl;
    final initials = extractInitials(userName);

    final fallback = Center(
      child: Text(
        initials,
        style: TextStyle(
          color: Theme.of(context).colorScheme.onSurface,
          fontSize: size * 11 / 32,
          fontWeight: FontWeight.bold,
        ),
      ),
    );

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Theme.of(context).colorScheme.surfaceContainerHigh,
        border: showBorder
            ? Border.all(color: Theme.of(context).colorScheme.outlineVariant)
            : null,
      ),
      clipBehavior: Clip.antiAlias,
      child: (avatarUrl != null && avatarUrl.isNotEmpty)
          ? Image(
              image: AccountImageProvider.of(context, avatarUrl),
              fit: BoxFit.cover,
              width: size,
              height: size,
              errorBuilder: (_, _, _) => fallback,
            )
          : fallback,
    );
  }
}

String formatFeedTimestamp(DateTime time) {
  final now = DateTime.now();
  final diff = now.difference(time);
  if (diff.inSeconds < 60) return 'Vừa xong';
  if (diff.inMinutes < 60) return '${diff.inMinutes} phút trước';
  if (diff.inHours < 24) return '${diff.inHours} giờ trước';
  if (diff.inDays < 7) return '${diff.inDays} ngày trước';
  return '${time.day}/${time.month}/${time.year}';
}

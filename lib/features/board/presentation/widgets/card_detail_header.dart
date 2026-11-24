import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';

class CardDetailHeader extends StatelessWidget implements PreferredSizeWidget {
  final String boardTitle, columnTitle;
  final bool editingDescription;
  final bool showDelete;
  final VoidCallback? onDelete;
  final VoidCallback onBack,
      onCancelDescription,
      onConfirmDescription,
      onBeginConfirmation;
  const CardDetailHeader({
    super.key,
    required this.boardTitle,
    required this.columnTitle,
    required this.editingDescription,
    required this.onBack,
    required this.onDelete,
    required this.onCancelDescription,
    required this.onConfirmDescription,
    required this.onBeginConfirmation,
    this.showDelete = true,
  });
  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight + 1);
  @override
  Widget build(BuildContext context) => AppBar(
    backgroundColor: Theme.of(context).colorScheme.surface,
    elevation: 0,
    scrolledUnderElevation: 0,
    centerTitle: false,
    leading: editingDescription
        ? IconButton(
            icon: Icon(
              Icons.close_rounded,
              size: 22,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            tooltip: 'Hủy chỉnh sửa mô tả',
            onPressed: onCancelDescription,
          )
        : IconButton(
            icon: Icon(
              Icons.arrow_back_ios_new,
              size: 18,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            tooltip: 'Quay lại',
            onPressed: onBack,
          ),
    titleSpacing: 0,
    title: Row(
      children: [
        Flexible(
          child: Text(
            boardTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 6),
          child: Text(
            '>',
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Flexible(
          child: Text(
            columnTitle.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
        ),
      ],
    ),
    actions: [
      if (editingDescription)
        Listener(
          onPointerDown: (_) {
            onBeginConfirmation();
          },
          child: IconButton(
            icon: const Icon(Icons.check_rounded, size: 22),
            color: AppTheme.successOf(context),
            splashRadius: 20,
            tooltip: 'Lưu mô tả',
            onPressed: onConfirmDescription,
          ),
        )
      else if (showDelete)
        IconButton(
          icon: const Icon(Icons.delete_outline, size: 20),
          color: Theme.of(context).colorScheme.error,
          splashRadius: 20,
          tooltip: 'Xóa thẻ',
          onPressed: onDelete,
        ),
      const SizedBox(width: 8),
    ],
    bottom: PreferredSize(
      preferredSize: Size.fromHeight(1),
      child: Divider(
        color: Theme.of(context).colorScheme.outlineVariant,
        height: 1,
        thickness: 1,
      ),
    ),
  );
}

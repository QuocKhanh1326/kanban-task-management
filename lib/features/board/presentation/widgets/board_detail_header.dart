import '../../../../core/utils/avatar_utils.dart';
import '../../../../core/widgets/account_image_provider.dart';

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';

import 'package:flutter/services.dart';

import '../../domain/entities/board_member.dart';

class BoardDetailHeader extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final Color headerColor;
  final List<BoardMember> members;
  final int activeFilterCount;
  final bool showInvite;
  final VoidCallback? onMembers, onLabels, onFilter;
  final VoidCallback? onArchivedColumns;
  final VoidCallback? onBack;
  const BoardDetailHeader({
    super.key,
    required this.title,
    required this.headerColor,
    required this.members,
    required this.activeFilterCount,
    required this.onMembers,
    required this.onLabels,
    required this.onFilter,
    this.onArchivedColumns,
    this.onBack,
    this.showInvite = true,
  });
  @override
  Size get preferredSize => const Size.fromHeight(62);
  @override
  Widget build(BuildContext context) => PreferredSize(
    preferredSize: const Size.fromHeight(62),
    child: AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppTheme.overlayOf(context).copyWith(
        statusBarIconBrightness: AppTheme.onColor(headerColor) == Colors.white
            ? Brightness.light
            : Brightness.dark,
        statusBarBrightness: AppTheme.onColor(headerColor) == Colors.white
            ? Brightness.dark
            : Brightness.light,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: headerColor,
          border: Border(
            bottom: BorderSide(
              color: AppTheme.onColor(headerColor).withValues(alpha: 0.12),
              width: 1,
            ),
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                // Nút quay lại (Back)
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: onBack ?? () => Navigator.of(context).pop(),
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    child: Icon(
                      Icons.arrow_back_ios_new,
                      size: 18,
                      color: AppTheme.onColor(headerColor),
                    ),
                  ),
                ),
                const SizedBox(width: 4),

                // Tiêu đề bảng & Hàng thành viên / Nút mời
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.onColor(headerColor),
                          letterSpacing: -0.2,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          // Danh sách Avatar thành viên với khoảng cách rõ ràng
                          if (members.isNotEmpty)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                for (
                                  int mIdx = 0;
                                  mIdx < members.take(3).length;
                                  mIdx++
                                ) ...[
                                  if (mIdx > 0) const SizedBox(width: 2),
                                  Container(
                                    width: 18,
                                    height: 18,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: AppTheme.onColor(headerColor)
                                            .withValues(alpha: .35),
                                        width: 1.0,
                                      ),
                                      color: AppTheme.onColor(headerColor)
                                          .withValues(alpha: .24),
                                    ),
                                    child: Builder(
                                      builder: (context) {
                                        final member = members[mIdx];
                                        final initial = extractInitials(
                                          member.name,
                                          fallback: 'K',
                                        );
                                        final fallback = Center(
                                          child: Text(
                                            initial,
                                            style: TextStyle(
                                              fontSize: 9,
                                              fontWeight: FontWeight.bold,
                                              color: AppTheme.onColor(
                                                headerColor,
                                              ),
                                            ),
                                          ),
                                        );
                                        final avatar = member.avatarUrl;
                                        if (avatar == null || avatar.isEmpty) {
                                          return fallback;
                                        }
                                        return ClipOval(
                                          child: Image(
                                            image: AccountImageProvider.of(
                                              context,
                                              avatar,
                                            ),
                                            fit: BoxFit.cover,
                                            gaplessPlayback: true,
                                            errorBuilder: (_, _, _) => fallback,
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          if (members.isNotEmpty) const SizedBox(width: 6),
                          if (onMembers != null)
                            InkWell(
                              onTap: onMembers,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    showInvite
                                        ? Icons.person_add_outlined
                                        : Icons.people_outline,
                                    size: 12,
                                    color: AppTheme.onColor(headerColor)
                                        .withValues(alpha: 0.85),
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    showInvite ? 'Mời' : 'Thành viên',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: AppTheme.onColor(headerColor)
                                          .withValues(alpha: 0.85),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Nút icon góc phải: Quản lý nhãn của bảng
                if (onLabels != null)
                  InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: onLabels,
                    child: Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: AppTheme.onColor(headerColor)
                            .withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: AppTheme.onColor(headerColor)
                              .withValues(alpha: 0.20),
                          width: 1,
                        ),
                      ),
                      child: Tooltip(
                        message: 'Quản lý nhãn',
                        child: Icon(
                          Icons.label_outline,
                          size: 18,
                          color: AppTheme.onColor(headerColor),
                        ),
                      ),
                    ),
                  ),
                if (onLabels != null) const SizedBox(width: 8),

                if (onArchivedColumns != null)
                  IconButton(
                    tooltip: 'Cột đã lưu trữ',
                    onPressed: onArchivedColumns,
                    icon: Icon(
                      Icons.archive_outlined,
                      size: 18,
                      color: AppTheme.onColor(headerColor),
                    ),
                  ),

                // Nút icon góc phải: Bộ lọc (Filter)
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: onFilter,
                  child: Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: activeFilterCount > 0
                          ? AppTheme.onColor(headerColor)
                                .withValues(alpha: 0.28)
                          : AppTheme.onColor(headerColor)
                                .withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: activeFilterCount > 0
                            ? AppTheme.onColor(headerColor)
                            : AppTheme.onColor(headerColor)
                                  .withValues(alpha: 0.20),
                        width: 1,
                      ),
                    ),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Icon(
                          Icons.filter_list,
                          size: 18,
                          color: AppTheme.onColor(headerColor),
                        ),
                        if (activeFilterCount > 0)
                          Positioned(
                            top: -5,
                            right: -5,
                            child: Container(
                              padding: const EdgeInsets.all(2),
                              decoration: BoxDecoration(
                                color: Theme.of(context).colorScheme.error,
                                shape: BoxShape.circle,
                              ),
                              constraints: const BoxConstraints(
                                minWidth: 15,
                                minHeight: 15,
                              ),
                              child: Center(
                                child: Text(
                                  '$activeFilterCount',
                                  style: TextStyle(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onError,
                                    fontSize: 9,
                                    fontWeight: FontWeight.bold,
                                    height: 1.0,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

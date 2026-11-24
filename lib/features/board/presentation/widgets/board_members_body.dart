import '../../../../core/widgets/account_image_provider.dart';

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';

import '../../../../core/theme/app_typography.dart';
import '../../domain/entities/board_member.dart';
import '../../domain/entities/board_invitation.dart';

class BoardMembersBody extends StatelessWidget {
  final List<BoardMember> members;
  final List<BoardInvitation> pendingInvitations;
  final bool isOwner, loading, submitting;
  final String ownerId, selectedRole;
  final String? errorMessage;
  final String? inviteError, removeError;
  final ValueChanged<String>? onEmailChanged;
  final TextEditingController emailController;
  final VoidCallback onInvite;
  final ValueChanged<String> onRoleChanged;
  final void Function(BoardMember member, String newRole)? onChangeMemberRole;
  final String? updatingMemberId;
  final ValueChanged<BoardMember> onRemove;
  final Widget? inviteLinkAction;
  final Widget? publicLinkAction;
  const BoardMembersBody({
    super.key,
    required this.members,
    this.pendingInvitations = const [],
    required this.isOwner,
    required this.loading,
    required this.submitting,
    required this.ownerId,
    required this.selectedRole,
    this.errorMessage,
    this.inviteError,
    this.removeError,
    this.onEmailChanged,
    required this.emailController,
    required this.onInvite,
    required this.onRoleChanged,
    this.onChangeMemberRole,
    this.updatingMemberId,
    required this.onRemove,
    this.inviteLinkAction,
    this.publicLinkAction,
  });
  String _formatRole(String role) {
    switch (role.toUpperCase()) {
      case 'OWNER':
        return 'Chủ bảng';
      case 'MEMBER':
        return 'Thành viên';
      case 'OBSERVER':
        return 'Quan sát';
      default:
        return 'Thành viên';
    }
  }

  Color _roleColor(BuildContext context, String role) {
    switch (role.toUpperCase()) {
      case 'OWNER':
        return AppTheme.warningOf(context);
      case 'MEMBER':
        return Theme.of(context).colorScheme.primary;
      case 'OBSERVER':
        return Theme.of(context).colorScheme.onSurfaceVariant;
      default:
        return Theme.of(context).colorScheme.primary;
    }
  }

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final bottomInset = mediaQuery.viewInsets.bottom;
    final systemBottomPadding = mediaQuery.padding.bottom;

    return Container(
      padding: EdgeInsets.only(
        bottom: bottomInset > 0
            ? (bottomInset + 16)
            : (systemBottomPadding + 20),
        top: 20,
        left: 20,
        right: 20,
      ),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.85,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Drag handle
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Thành viên của bảng', style: AppTypography.h3),
              IconButton(
                icon: Icon(
                  Icons.close,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Form mời thành viên mới (nếu là chủ bảng)
          if (isOwner) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context).scaffoldBackgroundColor,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Mời thành viên mới',
                    style: AppTypography.bodySmall.copyWith(
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 10),
                  // Dòng 1: Ô nhập địa chỉ email toàn chiều rộng
                  TextField(
                    controller: emailController,
                    onChanged: onEmailChanged,
                    enabled: !submitting,
                    keyboardType: TextInputType.emailAddress,
                    style: AppTypography.bodyMedium,
                    decoration: InputDecoration(
                      errorText: inviteError,
                      errorMaxLines: 3,
                      prefixIcon: Icon(
                        Icons.email_outlined,
                        size: 20,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      filled: true,
                      fillColor: Theme.of(context).colorScheme.surface,
                      hintText: 'Nhập địa chỉ email...',
                      hintStyle: AppTypography.bodyMedium.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(
                          color: Theme.of(context).colorScheme.outlineVariant,
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(
                          color: Theme.of(context).colorScheme.outlineVariant,
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(
                          color: Theme.of(context).colorScheme.primary,
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  // Dòng 2: Bộ chọn vai trò và Nút Mời thành viên
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          height: 44,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.surface,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: Theme.of(context)
                                  .colorScheme
                                  .outlineVariant,
                            ),
                          ),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              value: selectedRole,
                              isExpanded: true,
                              icon: Icon(
                                Icons.keyboard_arrow_down_rounded,
                                size: 20,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                              dropdownColor: Theme.of(context)
                                  .colorScheme
                                  .surfaceContainerHigh,
                              borderRadius: BorderRadius.circular(10),
                              style: AppTypography.bodyMedium.copyWith(
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                              items: const [
                                DropdownMenuItem(
                                  value: 'MEMBER',
                                  child: Text('Thành viên'),
                                ),
                                DropdownMenuItem(
                                  value: 'OBSERVER',
                                  child: Text('Quan sát'),
                                ),
                              ],
                              onChanged: (val) {
                                if (val != null) {
                                  onRoleChanged(val);
                                }
                              },
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      ElevatedButton.icon(
                        onPressed: submitting ? null : onInvite,
                        icon: submitting
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.person_add_rounded, size: 18),
                        label: const Text('Mời'),
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                          minimumSize: const Size(96, 44),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],

          if (isOwner && inviteLinkAction != null) inviteLinkAction!,
          if (isOwner && publicLinkAction != null) publicLinkAction!,
          if (removeError case final message?)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  message,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ),
          // Danh sách thành viên
          Expanded(
            child: loading
                ? Center(
                    child: CircularProgressIndicator(
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  )
                : errorMessage != null
                ? Center(
                    child: Text(
                      errorMessage!,
                      style: AppTypography.bodySmall.copyWith(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  )
                : members.isEmpty && pendingInvitations.isEmpty
                ? Center(
                    child: Text(
                      'Chưa có thành viên nào khác.',
                      style: AppTypography.bodySmall.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  )
                : ListView.separated(
                    shrinkWrap: true,
                    itemCount: members.length + pendingInvitations.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      if (index >= members.length) {
                        final invitation =
                            pendingInvitations[index - members.length];
                        return ListTile(
                          leading: const Icon(Icons.schedule_rounded),
                          title: Text(invitation.inviteeEmail),
                          subtitle: Text(
                            'Đang chờ xác nhận · ${_formatRole(invitation.role)}',
                          ),
                        );
                      }
                      final member = members[index];
                      final isCurrentMemberOwner =
                          member.role.toUpperCase() == 'OWNER';
                      final initial = (member.fullName ?? member.email ?? 'U')
                          .substring(0, 1)
                          .toUpperCase();

                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 4,
                          horizontal: 8,
                        ),
                        leading: CircleAvatar(
                          backgroundColor: Theme.of(context).colorScheme.primary
                              .withAlpha(50),
                          foregroundImage:
                              member.avatarUrl != null &&
                                  member.avatarUrl!.isNotEmpty
                              ? AccountImageProvider.of(
                                  context,
                                  member.avatarUrl!,
                                )
                              : null,
                          onForegroundImageError:
                              member.avatarUrl != null &&
                                  member.avatarUrl!.isNotEmpty
                              ? (_, _) {}
                              : null,
                          child: Text(
                            initial,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.secondary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        title: Text(
                          member.fullName ?? member.email ?? 'Người dùng',
                          style: AppTypography.bodyMedium.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          member.email ?? '',
                          style: AppTypography.bodySmall.copyWith(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (isOwner &&
                                !isCurrentMemberOwner &&
                                onChangeMemberRole != null)
                              PopupMenuButton<String>(
                                tooltip: 'Đổi vai trò thành viên',
                                enabled: updatingMemberId == null,
                                initialValue: member.role.toUpperCase(),
                                onSelected: (value) {
                                  if (value != member.role.toUpperCase()) {
                                    onChangeMemberRole!(member, value);
                                  }
                                },
                                itemBuilder: (menuContext) => [
                                  PopupMenuItem(
                                    value: 'MEMBER',
                                    child: Row(
                                      children: [
                                        Expanded(child: Text('Thành viên')),
                                        if (member.role.toUpperCase() ==
                                            'MEMBER')
                                          Icon(
                                            Icons.check_rounded,
                                            size: 16,
                                            color: Theme.of(
                                              menuContext,
                                            ).colorScheme.primary,
                                          ),
                                      ],
                                    ),
                                  ),
                                  PopupMenuItem(
                                    value: 'OBSERVER',
                                    child: Row(
                                      children: [
                                        Expanded(child: Text('Quan sát')),
                                        if (member.role.toUpperCase() ==
                                            'OBSERVER')
                                          Icon(
                                            Icons.check_rounded,
                                            size: 16,
                                            color: Theme.of(
                                              menuContext,
                                            ).colorScheme.primary,
                                          ),
                                      ],
                                    ),
                                  ),
                                ],
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    minHeight: 48,
                                  ),
                                  child: Center(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: _roleColor(
                                          context,
                                          member.role,
                                        ).withAlpha(30),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: _roleColor(
                                            context,
                                            member.role,
                                          ).withAlpha(100),
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          if (updatingMemberId == member.id)
                                            SizedBox(
                                              width: 12,
                                              height: 12,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 1.5,
                                                color: _roleColor(
                                                  context,
                                                  member.role,
                                                ),
                                              ),
                                            )
                                          else ...[
                                            Text(
                                              _formatRole(member.role),
                                              style: AppTypography.label
                                                  .copyWith(
                                                    color: _roleColor(
                                                      context,
                                                      member.role,
                                                    ),
                                                    fontSize: 11,
                                                  ),
                                            ),
                                            const SizedBox(width: 2),
                                            Icon(
                                              Icons.keyboard_arrow_down_rounded,
                                              size: 14,
                                              color: _roleColor(
                                                context,
                                                member.role,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              )
                            else
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: _roleColor(
                                    context,
                                    member.role,
                                  ).withAlpha(30),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: _roleColor(
                                      context,
                                      member.role,
                                    ).withAlpha(100),
                                  ),
                                ),
                                child: Text(
                                  _formatRole(member.role),
                                  style: AppTypography.label.copyWith(
                                    color: _roleColor(context, member.role),
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            if (isOwner && !isCurrentMemberOwner) ...[
                              const SizedBox(width: 4),
                              IconButton(
                                icon: Icon(
                                  Icons.person_remove_outlined,
                                  color: Theme.of(context).colorScheme.error,
                                  size: 18,
                                ),
                                onPressed: updatingMemberId == null
                                    ? () => onRemove(member)
                                    : null,
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

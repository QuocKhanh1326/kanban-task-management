import '../../../../core/widgets/account_image_provider.dart';

import 'package:flutter/material.dart';

import '../../domain/entities/board_member.dart';

class CardAssigneePicker extends StatelessWidget {
  const CardAssigneePicker({
    super.key,
    required this.members,
    required this.assignedIds,
    required this.onToggle,
  });
  final List<BoardMember> members;
  final List<String> assignedIds;
  final void Function(BoardMember member, bool isAssigned) onToggle;

  @override
  Widget build(BuildContext context) {
    final bottomPadding = MediaQuery.of(context).padding.bottom;
    final assigned = assignedIds.toSet();
    return CustomScrollView(
      primary: false,
      shrinkWrap: true,
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            bottomPadding > 0 ? bottomPadding + 16 : 20,
          ),
          sliver: SliverMainAxisGroup(
            slivers: [
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'GIAO VIỆC CHO THÀNH VIÊN',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.5,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (members.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          'Bảng hiện chưa có thành viên nào khác.',
                          style: TextStyle(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                            fontSize: 12,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              SliverFixedExtentList.builder(
                itemExtent: 64,
                itemCount: members.length,
                itemBuilder: (context, index) {
                  final m = members[index];
                  final isAssigned = assigned.contains(m.userId);
                  final avatarName = m.fullName ?? m.email ?? 'U';
                  return Padding(
                    key: ValueKey(m.userId),
                    padding: const EdgeInsets.only(bottom: 8),
                    child: InkWell(
                      onTap: () => onToggle(m, isAssigned),
                      borderRadius: BorderRadius.circular(12),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        height: 56,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: isAssigned
                              ? Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerHigh
                              : Theme.of(context).colorScheme.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isAssigned
                                ? Theme.of(context).colorScheme.primary
                                : Theme.of(context).colorScheme.outlineVariant,
                            width: 1.5,
                          ),
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 18,
                              backgroundColor: Theme.of(context)
                                  .colorScheme
                                  .outlineVariant,
                              foregroundImage:
                                  (m.avatarUrl != null &&
                                      m.avatarUrl!.isNotEmpty)
                                  ? AccountImageProvider.of(
                                      context,
                                      m.avatarUrl!,
                                    )
                                  : null,
                              onForegroundImageError:
                                  (m.avatarUrl != null &&
                                      m.avatarUrl!.isNotEmpty)
                                  ? (_, _) {}
                                  : null,
                              child: Text(
                                avatarName.isEmpty
                                    ? 'U'
                                    : avatarName.substring(0, 1).toUpperCase(),
                                style: TextStyle(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface,
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    m.fullName ?? m.email ?? 'Thành viên',
                                    style: TextStyle(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface,
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    m.role,
                                    style: TextStyle(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            SizedBox(
                              width: 24,
                              height: 24,
                              child: isAssigned
                                  ? const Icon(
                                      Icons.check_circle_rounded,
                                      color: Color(0xFF6366F1),
                                      size: 22,
                                    )
                                  : null,
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}

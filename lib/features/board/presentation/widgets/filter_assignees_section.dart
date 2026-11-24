import '../../../../core/widgets/account_image_provider.dart';

import 'package:flutter/material.dart';

import '../../domain/entities/board_member.dart';

class FilterAssigneesSection extends StatelessWidget {
  const FilterAssigneesSection({
    super.key,
    required this.members,
    required this.selectedIds,
    required this.onOpen,
    required this.onRemove,
  });
  final List<BoardMember> members;
  final Set<String> selectedIds;
  final VoidCallback onOpen;
  final ValueChanged<String> onRemove;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        'THEO NGƯỜI PHỤ TRÁCH',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          letterSpacing: 0.8,
        ),
      ),
      const SizedBox(height: 10),
      InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onOpen,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selectedIds.isNotEmpty
                  ? Theme.of(context).colorScheme.primary
                  : Theme.of(context).colorScheme.outlineVariant,
              width: 1.2,
            ),
          ),
          child: Row(
            children: [
              Icon(
                Icons.people_alt_rounded,
                size: 18,
                color: selectedIds.isNotEmpty
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  selectedIds.isEmpty
                      ? 'Chọn người phụ trách...'
                      : 'Đã chọn ${selectedIds.length} thành viên phụ trách',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: selectedIds.isNotEmpty
                        ? FontWeight.w600
                        : FontWeight.normal,
                    color: selectedIds.isNotEmpty
                        ? Theme.of(context).colorScheme.onSurface
                        : Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 20,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),

      // Hiển thị danh sách chip thành viên đã chọn để người dùng dễ theo dõi và xóa nhanh
      if (selectedIds.isNotEmpty) ...[
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: selectedIds.map((id) {
            final member = members.firstWhere(
              (m) => (m.userId.isNotEmpty ? m.userId : m.id) == id,
              orElse: () => BoardMember(
                id: id,
                boardId: '',
                userId: id,
                fullName: 'Thành viên',
                email: '',
              ),
            );
            final displayName = member.name.split(' ').first;

            return Container(
              padding: const EdgeInsets.fromLTRB(8, 4, 6, 4),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: Theme.of(context).colorScheme.outlineVariant,
                  width: 1,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Theme.of(context).colorScheme.secondary,
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: member.avatar.isNotEmpty
                        ? Image(
                            image: AccountImageProvider.of(
                              context,
                              member.avatar,
                            ),
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) =>
                                Center(
                                  child: Text(
                                    displayName.isNotEmpty
                                        ? displayName[0].toUpperCase()
                                        : '?',
                                    style: TextStyle(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSecondary,
                                      fontSize: 9,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                          )
                        : Center(
                            child: Text(
                              displayName.isNotEmpty
                                  ? displayName[0].toUpperCase()
                                  : '?',
                              style: TextStyle(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSecondary,
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    displayName,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(width: 4),
                  InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => onRemove(id),
                    child: Icon(
                      Icons.close,
                      size: 14,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
        ),
      ],
    ],
  );
}

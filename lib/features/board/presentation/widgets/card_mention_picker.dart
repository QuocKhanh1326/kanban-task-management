import '../../../../core/widgets/account_image_provider.dart';

import 'package:flutter/material.dart';

import '../../domain/entities/board_member.dart';

class CardMentionPicker extends StatelessWidget {
  final List<BoardMember> members;
  final String query;
  final ValueChanged<BoardMember> onSelect;
  final VoidCallback onClose;
  const CardMentionPicker({
    super.key,
    required this.members,
    required this.query,
    required this.onSelect,
    required this.onClose,
  });
  @override
  Widget build(BuildContext context) {
    final matchingMembers = members.where((m) {
      if (query.isEmpty) return true;
      final q = query.toLowerCase();
      final name = m.name.toLowerCase();
      final email = (m.email ?? '').toLowerCase();
      return name.contains(q) || email.contains(q);
    }).toList();

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      constraints: const BoxConstraints(maxHeight: 180),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: Theme.of(context).colorScheme.outlineVariant,
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 10,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Nhắc tên thành viên',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: onClose,
                  child: Padding(
                    padding: EdgeInsets.all(2),
                    child: Icon(
                      Icons.close,
                      size: 14,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Divider(
            height: 1,
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
          if (matchingMembers.isEmpty)
            Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'Không tìm thấy thành viên phù hợp',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 11,
                ),
              ),
            )
          else
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(vertical: 4),
                itemCount: matchingMembers.length,
                separatorBuilder: (_, _) => Divider(
                  height: 1,
                  color: Theme.of(context).colorScheme.outlineVariant,
                  indent: 48,
                ),
                itemBuilder: (context, index) {
                  final member = matchingMembers[index];
                  return InkWell(
                    onTap: () => onSelect(member),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 14,
                            backgroundColor: Theme.of(context)
                                .colorScheme
                                .outlineVariant,
                            foregroundImage: member.avatar.isNotEmpty
                                ? AccountImageProvider.of(
                                    context,
                                    member.avatar,
                                  )
                                : null,
                            onForegroundImageError: member.avatar.isNotEmpty
                                ? (_, _) {}
                                : null,
                            child: Icon(
                              Icons.person,
                              size: 14,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  member.name,
                                  style: TextStyle(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurface,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (member.email != null &&
                                    member.email!.isNotEmpty)
                                  Text(
                                    member.email!,
                                    style: TextStyle(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                                      fontSize: 10,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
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

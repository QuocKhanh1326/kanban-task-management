import '../../../../core/widgets/account_image_provider.dart';

import 'package:flutter/material.dart';

import '../../domain/entities/card_assignee.dart';

class CardAssigneesSection extends StatelessWidget {
  const CardAssigneesSection({
    super.key,
    required this.assignees,
    required this.onManage,
  });
  final List<CardAssignee> assignees;
  final VoidCallback? onManage;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        'NGƯỜI PHỤ TRÁCH',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          letterSpacing: 0.5,
        ),
      ),
      const SizedBox(height: 8),
      SizedBox(
        height: 36,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              ...assignees.map((a) {
                final avatarUrl = a.avatar;
                return InkWell(
                  onTap: onManage,
                  borderRadius: BorderRadius.circular(18),
                  child: Tooltip(
                    message: a.name,
                    child: Container(
                      width: 36,
                      height: 36,
                      margin: const EdgeInsets.only(right: 8),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Theme.of(context).colorScheme.outlineVariant,
                          width: 1.5,
                        ),
                      ),
                      child: CircleAvatar(
                        radius: 16,
                        backgroundColor: Theme.of(context)
                            .colorScheme
                            .outlineVariant,
                        foregroundImage: (avatarUrl.isNotEmpty)
                            ? AccountImageProvider.of(context, avatarUrl)
                            : null,
                        onForegroundImageError: avatarUrl.isNotEmpty
                            ? (_, _) {}
                            : null,
                        child: Text(
                          (a.name.isEmpty ? 'U' : a.name)
                              .substring(0, 1)
                              .toUpperCase(),
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.onSurface,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }),
              if (onManage != null)
                InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: onManage,
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Theme.of(context).colorScheme.surfaceContainerHigh,
                      border: Border.all(
                        color: Theme.of(context).colorScheme.outlineVariant,
                        width: 1,
                      ),
                    ),
                    child: Icon(
                      Icons.person_add_alt_1_outlined,
                      size: 16,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ],
  );
}

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';

class CardDatesSection extends StatelessWidget {
  const CardDatesSection({
    super.key,
    required this.startDate,
    required this.dueDate,
    required this.isCompleted,
    required this.onPickStartDate,
    required this.onClearStartDate,
    required this.onPickDueDate,
    required this.onClearDueDate,
  });

  final DateTime? startDate;
  final DateTime? dueDate;
  final bool isCompleted;
  final VoidCallback? onPickStartDate;
  final VoidCallback? onClearStartDate;
  final VoidCallback? onPickDueDate;
  final VoidCallback? onClearDueDate;

  ({Color color, Color bgColor, Color borderColor}) _resolveDueDateVisuals(
    BuildContext context,
  ) {
    Color dueColor = Theme.of(context).colorScheme.onSurfaceVariant;
    Color dueBgColor = Theme.of(context).colorScheme.surfaceContainerHigh;
    Color dueBorderColor = Theme.of(context).colorScheme.outlineVariant;

    if (dueDate != null && !isCompleted) {
      final now = DateTime.now();
      final todayStart = DateTime(now.year, now.month, now.day);
      final dueDayStart = DateTime(dueDate!.year, dueDate!.month, dueDate!.day);
      final diffDays = dueDayStart.difference(todayStart).inDays;

      if (dueDayStart.isBefore(todayStart)) {
        dueColor = Theme.of(context).colorScheme.error;
        dueBgColor = Color.alphaBlend(
          Theme.of(context).colorScheme.error.withValues(alpha: .10),
          Theme.of(context).colorScheme.surface,
        );
        dueBorderColor = Theme.of(context).colorScheme.error
            .withValues(alpha: .3);
      } else if (diffDays <= 1) {
        dueColor = AppTheme.warningOf(context);
        dueBgColor = Color.alphaBlend(
          AppTheme.warningOf(context).withValues(alpha: .10),
          Theme.of(context).colorScheme.surface,
        );
        dueBorderColor = AppTheme.warningOf(context).withValues(alpha: .3);
      }
    }

    return (color: dueColor, bgColor: dueBgColor, borderColor: dueBorderColor);
  }

  @override
  Widget build(BuildContext context) {
    final dueVisuals = _resolveDueDateVisuals(context);
    return Wrap(
      spacing: 10,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        // Ngày bắt đầu.
        Container(
          height: 32,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: Theme.of(context).colorScheme.outlineVariant,
              width: 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              InkWell(
                borderRadius: BorderRadius.horizontal(
                  left: const Radius.circular(8),
                  right: startDate != null
                      ? Radius.zero
                      : const Radius.circular(8),
                ),
                onTap: onPickStartDate,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.event_outlined,
                        size: 14,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        startDate != null
                            ? '${startDate!.day.toString().padLeft(2, '0')}/${startDate!.month.toString().padLeft(2, '0')}/${startDate!.year}'
                            : 'Ngày bắt đầu',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (startDate != null && onClearStartDate != null) ...[
                Container(
                  width: 1,
                  height: 16,
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
                InkWell(
                  borderRadius: const BorderRadius.horizontal(
                    right: Radius.circular(8),
                  ),
                  onTap: onClearStartDate,
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    child: Icon(
                      Icons.close,
                      size: 14,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),

        // Hạn chót.
        Container(
          height: 32,
          decoration: BoxDecoration(
            color: dueVisuals.bgColor,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: dueVisuals.borderColor, width: 1),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              InkWell(
                borderRadius: BorderRadius.horizontal(
                  left: const Radius.circular(8),
                  right: dueDate != null
                      ? Radius.zero
                      : const Radius.circular(8),
                ),
                onTap: onPickDueDate,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.calendar_today_outlined,
                        size: 14,
                        color: dueVisuals.color,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        dueDate != null
                            ? '${dueDate!.day.toString().padLeft(2, '0')}/${dueDate!.month.toString().padLeft(2, '0')}/${dueDate!.year}'
                            : 'Ngày hết hạn',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: dueVisuals.color,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (dueDate != null && onClearDueDate != null) ...[
                Container(width: 1, height: 16, color: dueVisuals.borderColor),
                InkWell(
                  borderRadius: const BorderRadius.horizontal(
                    right: Radius.circular(8),
                  ),
                  onTap: onClearDueDate,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    child: Icon(Icons.close, size: 14, color: dueVisuals.color),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

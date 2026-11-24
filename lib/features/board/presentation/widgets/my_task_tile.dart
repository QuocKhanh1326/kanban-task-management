import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';

import 'package:intl/intl.dart';

import '../../domain/entities/assigned_task.dart';

class MyTaskTile extends StatelessWidget {
  const MyTaskTile({
    super.key,
    required this.assigned,
    required this.now,
    required this.onToggle,
    required this.onOpen,
    this.saving = false,
  });
  final AssignedTask assigned;
  final DateTime now;
  final VoidCallback? onToggle;
  final VoidCallback onOpen;
  final bool saving;
  @override
  Widget build(BuildContext context) {
    final task = _TaskDisplay(assigned, now);
    return InkWell(
      onTap: onOpen,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.02),
              blurRadius: 4,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (onToggle != null) ...[
              GestureDetector(
                key: ValueKey('complete:${assigned.card.id}'),
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  if (!saving) onToggle?.call();
                },
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: Center(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: task.isCompleted
                            ? Theme.of(context).colorScheme.primary
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(
                          color: task.isCompleted
                              ? Theme.of(context).colorScheme.primary
                              : Theme.of(context).colorScheme.outline,
                          width: 2,
                        ),
                      ),
                      child: task.isCompleted
                          ? Icon(
                              Icons.check_rounded,
                              size: 15,
                              color: Theme.of(context).colorScheme.onPrimary,
                            )
                          : null,
                    ),
                  ),
                ),
              ),

              const SizedBox(width: 8),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: task.boardColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          task.boardTitle,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 4),
                  Text(
                    task.title,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: task.isCompleted
                          ? Theme.of(context).colorScheme.onSurfaceVariant
                          : Theme.of(context).colorScheme.onSurface,
                      decoration: task.isCompleted
                          ? TextDecoration.lineThrough
                          : null,
                      decorationColor: Theme.of(context)
                          .colorScheme
                          .onSurfaceVariant,
                      height: 1.3,
                    ),
                  ),

                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Row(
                          children: [
                            Icon(
                              Icons.calendar_today_rounded,
                              size: 13,
                              color: task.isOverdue && !task.isCompleted
                                  ? Theme.of(context).colorScheme.error
                                  : task.isToday && !task.isCompleted
                                  ? Theme.of(context).colorScheme.primary
                                  : Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              task.dueDateText,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: task.isOverdue && !task.isCompleted
                                    ? Theme.of(context).colorScheme.error
                                    : task.isToday && !task.isCompleted
                                    ? Theme.of(context).colorScheme.primary
                                    : Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        Icons.north_east_rounded,
                        size: 15,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ],
                  ),

                  const SizedBox(height: 10),
                  Divider(
                    color: Theme.of(context).colorScheme.surfaceContainerHigh,
                    thickness: 1,
                    height: 1,
                  ),

                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Row(
                          children: [
                            Container(
                              width: 5,
                              height: 5,
                              decoration: BoxDecoration(
                                color: task.columnColor(context),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                task.columnTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (task.subtasksTotal > 0)
                        Row(
                          children: [
                            Icon(
                              Icons.check_rounded,
                              size: 13,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              '${task.subtasksDone}/${task.subtasksTotal}',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TaskDisplay {
  const _TaskDisplay(this.task, this.now);
  final AssignedTask task;
  final DateTime now;
  String get boardTitle => task.board.title;
  Color get boardColor => Color(
    int.tryParse(
          task.board.backgroundColor.replaceFirst('#', 'FF'),
          radix: 16,
        ) ??
        0xFF1460EF,
  );
  String get title => task.card.title;
  bool get isCompleted => task.card.isCompleted;
  bool get isOverdue => task.dateGroup(now) == TaskDateGroup.overdue;
  bool get isToday => task.dateGroup(now) == TaskDateGroup.today;
  String get dueDateText => task.card.dueDate == null
      ? 'Chưa có hạn'
      : DateFormat('dd/MM/yyyy').format(task.card.dueDate!.toLocal());
  String get columnTitle => task.column.title;
  Color columnColor(BuildContext context) => isCompleted
      ? AppTheme.successOf(context)
      : Theme.of(context).colorScheme.primary;
  int get subtasksTotal => task.card.subtasksCount;
  int get subtasksDone => task.card.completedSubtasksCount;
}

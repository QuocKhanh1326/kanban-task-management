import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../domain/entities/board_column.dart';
import '../../domain/entities/kanban_card.dart';
import '../../domain/timeline/timeline_layout_calculator.dart';

class TimelineToolbar extends StatelessWidget {
  final TimelineScale scale;
  final int unscheduledCount;
  final ValueChanged<TimelineScale> onScaleChanged;
  final VoidCallback onToday;
  final VoidCallback onUnscheduledTap;

  const TimelineToolbar({
    super.key,
    required this.scale,
    required this.unscheduledCount,
    required this.onScaleChanged,
    required this.onToday,
    required this.onUnscheduledTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _ScaleButton(
                  label: 'Ngày',
                  selected: scale == TimelineScale.day,
                  onTap: () => onScaleChanged(TimelineScale.day),
                ),
                _ScaleButton(
                  label: 'Tuần',
                  selected: scale == TimelineScale.week,
                  onTap: () => onScaleChanged(TimelineScale.week),
                ),
                _ScaleButton(
                  label: 'Tháng',
                  selected: scale == TimelineScale.month,
                  onTap: () => onScaleChanged(TimelineScale.month),
                ),
              ],
            ),
          ),
          const Spacer(),
          OutlinedButton(
            onPressed: onToday,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(48, 34),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              side: BorderSide(color: scheme.error.withValues(alpha: 0.6)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Text(
              'Hôm nay',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: scheme.error,
              ),
            ),
          ),
          const SizedBox(width: 6),
          OutlinedButton(
            onPressed: onUnscheduledTap,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(48, 34),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              side: BorderSide(color: scheme.outlineVariant),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Text(
              'Chưa lịch ($unscheduledCount)',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: scheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScaleButton extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ScaleButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 30),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? scheme.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: selected ? scheme.onPrimary : scheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class TimelineDateHeader extends StatelessWidget {
  final double headerHeight;
  final double leftColumnWidth;
  final bool leftCollapsed;
  final VoidCallback onToggleLeftColumn;
  final ScrollController headerHController;
  final DateTime rangeStart;
  final int totalDays;
  final int todayIndex;
  final double dayWidth;
  final TimelineScale scale;

  const TimelineDateHeader({
    super.key,
    required this.headerHeight,
    required this.leftColumnWidth,
    required this.leftCollapsed,
    required this.onToggleLeftColumn,
    required this.headerHController,
    required this.rangeStart,
    required this.totalDays,
    required this.todayIndex,
    required this.dayWidth,
    required this.scale,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      height: headerHeight,
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Row(
        children: [
          Container(
            width: leftColumnWidth,
            height: headerHeight,
            padding: EdgeInsets.symmetric(horizontal: leftCollapsed ? 0 : 8),
            decoration: BoxDecoration(
              border: Border(right: BorderSide(color: scheme.outlineVariant)),
            ),
            child: leftCollapsed
                ? InkWell(
                    onTap: onToggleLeftColumn,
                    child: Tooltip(
                      message: 'Mở rộng cột công việc',
                      child: Center(
                        child: Icon(
                          Icons.chevron_right,
                          size: 18,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  )
                : Row(
                    children: [
                      Expanded(
                        child: Text(
                          'CÔNG VIỆC',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      InkWell(
                        borderRadius: BorderRadius.circular(6),
                        onTap: onToggleLeftColumn,
                        child: Tooltip(
                          message: 'Thu gọn cột công việc',
                          child: SizedBox(
                            width: 32,
                            height: 32,
                            child: Icon(
                              Icons.chevron_left,
                              size: 18,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
          Expanded(
            child: SingleChildScrollView(
              controller: headerHController,
              scrollDirection: Axis.horizontal,
              physics: const NeverScrollableScrollPhysics(),
              child: Row(
                children: List.generate(totalDays, (idx) {
                  final day = rangeStart.add(Duration(days: idx));
                  final isToday = idx == todayIndex;
                  final showText = switch (scale) {
                    TimelineScale.day => true,
                    TimelineScale.week => idx.isEven || isToday,
                    TimelineScale.month => idx % 3 == 0 || isToday,
                  };
                  final label =
                      '${day.day.toString().padLeft(2, '0')}/${day.month.toString().padLeft(2, '0')}';
                  return Container(
                    width: dayWidth,
                    height: headerHeight,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      border: Border(
                        right: BorderSide(
                          color: scheme.outlineVariant.withValues(alpha: 0.45),
                        ),
                      ),
                    ),
                    child: showText
                        ? Text(
                            label,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: isToday
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              color: isToday
                                  ? scheme.error
                                  : scheme.onSurfaceVariant,
                            ),
                          )
                        : null,
                  );
                }),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class TimelineLegendBar extends StatelessWidget {
  const TimelineLegendBar({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Wrap(
              spacing: 10,
              runSpacing: 4,
              children: [
                _LegendDot(color: AppTheme.successOf(context), label: 'Xong'),
                _LegendDot(color: scheme.primary, label: 'Đang làm'),
                _LegendDot(
                  color: AppTheme.warningOf(context),
                  label: 'Quá hạn',
                ),
                _LegendDot(color: scheme.error, label: 'Xung đột'),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            'Chạm để mở thẻ',
            style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

void showUnscheduledCardsSheet({
  required BuildContext context,
  required List<KanbanCard> unscheduled,
  required List<BoardColumn> allColumns,
  required ValueChanged<KanbanCard> onSelectCard,
}) {
  final colName = {for (final c in allColumns) c.id: c.title};
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (sheetCtx) {
      final maxHeight = MediaQuery.of(sheetCtx).size.height * 0.65;
      return SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Thẻ chưa đặt ngày (${unscheduled.length})',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(sheetCtx).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              if (unscheduled.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('Tất cả công việc đều đã có mốc thời gian.'),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: unscheduled.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final card = unscheduled[index];
                      return ListTile(
                        minTileHeight: 52,
                        title: Text(
                          card.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          'Cột: ${colName[card.columnId] ?? 'Không rõ'}',
                          style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(
                              context,
                            ).colorScheme.onSurfaceVariant,
                          ),
                        ),
                        trailing: const Icon(Icons.calendar_today, size: 18),
                        onTap: () {
                          Navigator.of(sheetCtx).pop();
                          onSelectCard(card);
                        },
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

String formatTimelineItemDateRange(TimelineItem item) {
  String fmt(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
  final start = fmt(item.startDate);
  final end = fmt(item.endDate);
  return start == end ? start : '$start–$end';
}

class EmptyTimelineBody extends StatelessWidget {
  final bool hasUnscheduled;
  final int unscheduledCount;
  final VoidCallback onShowUnscheduled;

  const EmptyTimelineBody({
    super.key,
    required this.hasUnscheduled,
    required this.unscheduledCount,
    required this.onShowUnscheduled,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.timeline_outlined,
              size: 40,
              color: scheme.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text(
              hasUnscheduled
                  ? 'Chưa có công việc nào được đặt ngày bắt đầu hoặc hạn chót.'
                  : 'Chưa có công việc nào để hiển thị tiến độ.',
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
            if (hasUnscheduled) ...[
              const SizedBox(height: 12),
              FilledButton(
                onPressed: onShowUnscheduled,
                child: Text('Xem $unscheduledCount thẻ chưa đặt ngày'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class TimelineLeftColumn extends StatelessWidget {
  final List<TimelineItem> items;
  final double width;
  final double rowHeight;
  final double minHeight;
  final bool collapsed;
  final ValueChanged<KanbanCard> onSelectCard;

  const TimelineLeftColumn({
    super.key,
    required this.items,
    required this.width,
    required this.rowHeight,
    required this.minHeight,
    required this.collapsed,
    required this.onSelectCard,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: width,
      constraints: BoxConstraints(minHeight: minHeight),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(right: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < items.length; i++)
            InkWell(
              onTap: () => onSelectCard(items[i].card),
              child: Container(
                height: rowHeight,
                padding: EdgeInsets.symmetric(horizontal: collapsed ? 4 : 10),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: scheme.outlineVariant.withValues(alpha: 0.5),
                    ),
                  ),
                ),
                alignment: collapsed ? Alignment.center : Alignment.centerLeft,
                child: collapsed
                    ? Text(
                        '${i + 1}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: scheme.onSurfaceVariant,
                        ),
                      )
                    : Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${items[i].columnTitle} • ${formatTimelineItemDateRange(items[i])}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          Text(
                            items[i].card.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: scheme.onSurface,
                            ),
                          ),
                        ],
                      ),
              ),
            ),
        ],
      ),
    );
  }
}

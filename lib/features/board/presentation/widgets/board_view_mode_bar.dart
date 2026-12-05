import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';

enum BoardViewMode { kanban, timeline }

class BoardViewModeBar extends StatelessWidget {
  final BoardViewMode mode;
  final ValueChanged<BoardViewMode> onModeChanged;
  final VoidCallback? onExportPdf;
  final bool exportingPdf;
  final Color? headerColor;

  const BoardViewModeBar({
    super.key,
    required this.mode,
    required this.onModeChanged,
    this.onExportPdf,
    this.exportingPdf = false,
    this.headerColor,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isTimeline = mode == BoardViewMode.timeline;
    final themeHeader = headerColor;
    final onHeader = themeHeader == null ? null : AppTheme.onColor(themeHeader);
    final barBg = themeHeader ?? scheme.surface.withValues(alpha: 0.92);
    final barBorder = onHeader != null
        ? onHeader.withValues(alpha: 0.14)
        : scheme.outlineVariant;
    final pillBg = onHeader != null
        ? onHeader.withValues(alpha: 0.12)
        : scheme.surfaceContainerHigh;
    final pillBorder = onHeader != null
        ? onHeader.withValues(alpha: 0.18)
        : scheme.outlineVariant;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: barBg,
        border: Border(bottom: BorderSide(color: barBorder, width: 1)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: pillBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: pillBorder),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _ModeChip(
                  label: 'Bảng Kanban',
                  selected: !isTimeline,
                  selectedBg: onHeader?.withValues(alpha: 0.26),
                  selectedFg: onHeader,
                  unselectedFg: onHeader?.withValues(alpha: 0.72),
                  onTap: () => onModeChanged(BoardViewMode.kanban),
                ),
                _ModeChip(
                  label: 'Tiến độ',
                  selected: isTimeline,
                  selectedBg: onHeader?.withValues(alpha: 0.26),
                  selectedFg: onHeader,
                  unselectedFg: onHeader?.withValues(alpha: 0.72),
                  onTap: () => onModeChanged(BoardViewMode.timeline),
                ),
              ],
            ),
          ),
          const Spacer(),
          if (isTimeline && onExportPdf != null)
            OutlinedButton.icon(
              onPressed: exportingPdf ? null : onExportPdf,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(48, 36),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                foregroundColor: onHeader,
                backgroundColor: onHeader?.withValues(alpha: 0.12),
                side: BorderSide(
                  color: onHeader != null
                      ? onHeader.withValues(alpha: 0.28)
                      : scheme.outlineVariant,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              icon: exportingPdf
                  ? SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: onHeader ?? scheme.primary,
                      ),
                    )
                  : const Icon(Icons.picture_as_pdf_outlined, size: 16),
              label: Text(
                exportingPdf ? 'Đang xuất...' : 'Xuất PDF',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ModeChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color? selectedBg;
  final Color? selectedFg;
  final Color? unselectedFg;

  const _ModeChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.selectedBg,
    this.selectedFg,
    this.unselectedFg,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bg = selected
        ? (selectedBg ?? scheme.primary)
        : Colors.transparent;
    final fg = selected
        ? (selectedFg ?? scheme.onPrimary)
        : (unselectedFg ?? scheme.onSurfaceVariant);
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 34),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(8),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: fg,
          ),
        ),
      ),
    );
  }
}

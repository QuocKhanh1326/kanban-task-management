import 'package:flutter/material.dart';

enum BoardViewMode { kanban, timeline }

class BoardViewModeBar extends StatelessWidget {
  final BoardViewMode mode;
  final ValueChanged<BoardViewMode> onModeChanged;
  final VoidCallback? onExportPdf;
  final bool exportingPdf;

  const BoardViewModeBar({
    super.key,
    required this.mode,
    required this.onModeChanged,
    this.onExportPdf,
    this.exportingPdf = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isTimeline = mode == BoardViewMode.timeline;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: 0.92),
        border: Border(
          bottom: BorderSide(color: scheme.outlineVariant, width: 1),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _ModeChip(
                  label: 'Bảng Kanban',
                  selected: !isTimeline,
                  onTap: () => onModeChanged(BoardViewMode.kanban),
                ),
                _ModeChip(
                  label: 'Tiến độ',
                  selected: isTimeline,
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
                side: BorderSide(color: scheme.outlineVariant),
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
                        color: scheme.primary,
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

  const _ModeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 34),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? scheme.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: selected ? scheme.onPrimary : scheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

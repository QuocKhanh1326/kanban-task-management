import 'package:flutter/material.dart';

class FilterDueDateSection extends StatelessWidget {
  const FilterDueDateSection({
    super.key,
    required this.selectedDueDate,
    required this.onSelect,
  });
  final String selectedDueDate;
  final ValueChanged<String> onSelect;
  static const _rows = [
    [('all', 'Tất cả'), ('overdue', 'Quá hạn')],
    [('today', 'Hôm nay'), ('week', 'Tuần này')],
    [('none', 'Chưa có hạn'), ('next_24h', 'Đến hạn trong 24 giờ')],
  ];

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        'THEO HẠN CHÓT',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          letterSpacing: 0.8,
        ),
      ),
      const SizedBox(height: 10),
      for (final (rowIndex, row) in _rows.indexed) ...[
        if (rowIndex > 0) const SizedBox(height: 8),
        Row(
          children: [
            for (final (index, (code, label)) in row.indexed) ...[
              if (index > 0) const SizedBox(width: 8),
              Expanded(
                child: _DueDateChoice(
                  code: code,
                  label: label,
                  selected: selectedDueDate == code,
                  onSelect: onSelect,
                ),
              ),
            ],
          ],
        ),
      ],
    ],
  );
}

class _DueDateChoice extends StatelessWidget {
  const _DueDateChoice({
    required this.code,
    required this.label,
    required this.selected,
    required this.onSelect,
  });
  final String code;
  final String label;
  final bool selected;
  final ValueChanged<String> onSelect;
  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(12),
    onTap: () => onSelect(code),
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: selected
            ? Theme.of(context).colorScheme.primary
            : Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: selected
              ? Theme.of(context).colorScheme.primary
              : Theme.of(context).colorScheme.outlineVariant,
          width: 1.2,
        ),
        boxShadow: selected
            ? const [
                BoxShadow(
                  color: Color(0x331460EF),
                  blurRadius: 6,
                  offset: Offset(0, 2),
                ),
              ]
            : null,
      ),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 12,
          fontWeight: selected ? FontWeight.bold : FontWeight.w600,
          color: selected
              ? Theme.of(context).colorScheme.onPrimary
              : Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    ),
  );
}

import 'package:flutter/material.dart';

class FilterCompletionSection extends StatelessWidget {
  const FilterCompletionSection({
    super.key,
    required this.selectedStatuses,
    required this.onToggle,
  });
  final Set<String> selectedStatuses;
  final ValueChanged<String> onToggle;
  static const Map<String, String> _completionMap = {
    'uncompleted': 'Chưa hoàn tất',
    'completed': 'Hoàn tất',
  };

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        'THEO TRẠNG THÁI HOÀN THÀNH',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          letterSpacing: 0.8,
        ),
      ),
      const SizedBox(height: 10),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: _completionMap.entries.map((entry) {
          final code = entry.key;
          final label = entry.value;
          final isSelected = selectedStatuses.contains(code);

          return InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => onToggle(code),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: BoxDecoration(
                color: isSelected
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isSelected
                      ? Theme.of(context).colorScheme.primary
                      : Theme.of(context).colorScheme.outlineVariant,
                  width: 1.2,
                ),
                boxShadow: isSelected
                    ? const [
                        BoxShadow(
                          color: Color(0x331460EF),
                          blurRadius: 6,
                          offset: Offset(0, 2),
                        ),
                      ]
                    : null,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    code == 'completed'
                        ? (isSelected
                              ? Icons.check_circle_rounded
                              : Icons.check_circle_outline_rounded)
                        : Icons.radio_button_unchecked_rounded,
                    size: 16,
                    color: isSelected
                        ? Theme.of(context).colorScheme.onPrimary
                        : Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: isSelected
                          ? FontWeight.bold
                          : FontWeight.w600,
                      color: isSelected
                          ? Theme.of(context).colorScheme.onPrimary
                          : Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    ],
  );
}

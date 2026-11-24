import 'package:flutter/material.dart';

import '../../domain/entities/board_column.dart';

class KanbanAddColumnTarget extends StatelessWidget {
  final DragTargetMove<BoardColumn> onMove;
  final DragTargetAcceptWithDetails<BoardColumn> onAcceptWithDetails;
  final VoidCallback onPressed;
  const KanbanAddColumnTarget({
    super.key,
    required this.onMove,
    required this.onAcceptWithDetails,
    required this.onPressed,
  });
  @override
  Widget build(BuildContext context) => DragTarget<BoardColumn>(
    onWillAcceptWithDetails: (details) => true,
    onMove: onMove,
    onAcceptWithDetails: onAcceptWithDetails,
    builder: (context, candidateCols, _) {
      return Align(
        alignment: Alignment.topLeft,
        child: Container(
          width: 220,
          margin: const EdgeInsets.only(right: 16),
          child: OutlinedButton.icon(
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Thêm cột mới'),
            style: OutlinedButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.onSurface,
              backgroundColor: Theme.of(context).colorScheme.surface,
              side: BorderSide(
                color: candidateCols.isNotEmpty
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).colorScheme.outlineVariant,
                width: candidateCols.isNotEmpty ? 2 : 1,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            ),
            onPressed: onPressed,
          ),
        ),
      );
    },
  );
}

import 'package:flutter/material.dart';

import '../../domain/entities/kanban_card.dart';
import '../../domain/entities/board_column.dart';

import 'kanban_column_feedback.dart';

class KanbanColumnDragSlot extends StatelessWidget {
  final BoardColumn column;
  final double columnWidth;
  final List<KanbanCard> cards;
  final Offset slideOffset;
  final bool dragging;
  final bool readOnly;
  final Widget child;
  final DragTargetMove<BoardColumn> onMove;
  final DragTargetAcceptWithDetails<BoardColumn> onAcceptWithDetails;
  final VoidCallback onDragStarted;
  final DragUpdateCallback onDragUpdate;
  final DragEndCallback onDragEnd;
  final DraggableCanceledCallback onDraggableCanceled;
  const KanbanColumnDragSlot({
    super.key,
    required this.column,
    required this.columnWidth,
    required this.cards,
    required this.slideOffset,
    required this.dragging,
    required this.child,
    required this.onMove,
    required this.onAcceptWithDetails,
    required this.onDragStarted,
    required this.onDragUpdate,
    required this.onDragEnd,
    required this.onDraggableCanceled,
    this.readOnly = false,
  });
  @override
  Widget build(BuildContext context) => readOnly
      ? child
      : DragTarget<BoardColumn>(
          onWillAcceptWithDetails: (details) => true,
          onMove: onMove,
          onAcceptWithDetails: onAcceptWithDetails,
          builder: (context, candidateCols, _) {
            return AnimatedSlide(
              offset: slideOffset,
              duration: dragging
                  ? const Duration(milliseconds: 120)
                  : Duration.zero,
              curve: Curves.easeOutCubic,
              child: LongPressDraggable<BoardColumn>(
                data: column,
                delay: const Duration(milliseconds: 300),
                onDragStarted: onDragStarted,
                onDragUpdate: onDragUpdate,
                onDragEnd: onDragEnd,
                onDraggableCanceled: onDraggableCanceled,
                feedback: Material(
                  color: Colors.transparent,
                  child: SizedBox(
                    width: columnWidth,
                    child: Transform.rotate(
                      angle: 0.03,
                      child: Opacity(
                        opacity: 0.65,
                        child: KanbanColumnFeedback(
                          column: column,
                          cards: cards,
                        ),
                      ),
                    ),
                  ),
                ),
                childWhenDragging: SizedBox(width: columnWidth + 14),
                child: child,
              ),
            );
          },
        );
}

import 'package:flutter/material.dart';

import '../../domain/entities/kanban_card.dart';
import 'card_item_widget.dart';

/// Giữ cây ô thẻ ổn định trong suốt phiên kéo và co giãn khoảng đón.
class KanbanCardSlot extends StatefulWidget {
  final KanbanCard card;
  final GlobalKey measurementKey;
  final bool gapOpen;
  final bool cardExpanded;
  final bool animate;
  final bool readOnly;
  final KanbanCard? draggingCard;
  final VoidCallback onOpen;
  final VoidCallback onDragStarted;
  final ValueChanged<Offset> onDragUpdate;
  final VoidCallback onDragEnded;
  const KanbanCardSlot({
    super.key,
    required this.card,
    required this.measurementKey,
    required this.gapOpen,
    required this.cardExpanded,
    required this.animate,
    required this.draggingCard,
    required this.onOpen,
    required this.onDragStarted,
    required this.onDragUpdate,
    required this.onDragEnded,
    this.readOnly = false,
  });

  @override
  State<KanbanCardSlot> createState() => _KanbanCardSlotState();

  Widget _buildContent(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      KanbanCardCollapse(
        expanded: gapOpen,
        animate: animate,
        child: KanbanCardGap(card: draggingCard),
      ),
      KanbanCardCollapse(
        expanded: cardExpanded,
        animate: animate,
        child: KeyedSubtree(
          key: measurementKey,
          child: readOnly
              ? CardItemWidget(card: card, onTap: onOpen)
              : LongPressDraggable<KanbanCard>(
                  key: ValueKey('draggable_${card.id}'),
                  data: card,
                  delay: const Duration(milliseconds: 150),
                  onDragStarted: onDragStarted,
                  onDragUpdate: (details) =>
                      onDragUpdate(details.globalPosition),
                  onDragEnd: (_) => onDragEnded(),
                  onDraggableCanceled: (_, _) => onDragEnded(),
                  feedback: Material(
                    color: Colors.transparent,
                    child: SizedBox(
                      width: 260,
                      child: Transform.rotate(
                        angle: 0.04,
                        child: Opacity(
                          opacity: 0.85,
                          child: CardItemWidget(card: card),
                        ),
                      ),
                    ),
                  ),
                  childWhenDragging: Opacity(
                    opacity: 0.0,
                    child: CardItemWidget(card: card),
                  ),
                  child: CardItemWidget(card: card, onTap: onOpen),
                ),
        ),
      ),
    ],
  );
}

// Giữ thẻ nguồn sống khi danh sách cuộn nó ra ngoài vùng dựng.
class _KanbanCardSlotState extends State<KanbanCardSlot>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => widget.draggingCard?.id == widget.card.id;

  @override
  void didUpdateWidget(covariant KanbanCardSlot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.draggingCard?.id != widget.draggingCard?.id) {
      updateKeepAlive();
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget._buildContent(context);
  }
}

/// Đo khoảng đón bằng chính nội dung thẻ, không nhận tương tác.
class KanbanCardGap extends StatelessWidget {
  final KanbanCard? card;
  const KanbanCardGap({super.key, this.card});
  @override
  Widget build(BuildContext context) => card == null
      ? const SizedBox.shrink()
      : IgnorePointer(
          child: Opacity(opacity: 0, child: CardItemWidget(card: card!)),
        );
}

class KanbanCardCollapse extends StatefulWidget {
  final bool expanded;
  final bool animate;
  final Widget child;

  const KanbanCardCollapse({
    super.key,
    required this.expanded,
    required this.animate,
    required this.child,
  });

  @override
  State<KanbanCardCollapse> createState() => _KanbanCardCollapseState();
}

class _KanbanCardCollapseState extends State<KanbanCardCollapse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 95),
    value: widget.expanded ? 1.0 : 0.0,
  );

  @override
  void didUpdateWidget(covariant KanbanCardCollapse oldWidget) {
    super.didUpdateWidget(oldWidget);
    final target = widget.expanded ? 1.0 : 0.0;
    if (!widget.animate) {
      _controller.value = target;
    } else if (oldWidget.expanded != widget.expanded) {
      _controller.animateTo(target, curve: Curves.easeOutCubic);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizeTransition(
      sizeFactor: _controller,
      alignment: Alignment.topCenter,
      child: widget.child,
    );
  }
}

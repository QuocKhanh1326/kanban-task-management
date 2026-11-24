import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../domain/entities/kanban_card.dart';
import 'kanban_card_slot.dart';

class CardDragInfo {
  final KanbanCard? draggingCard;
  final String? hoveredColumnId;
  final int? hoveredCardIndex;

  const CardDragInfo({
    this.draggingCard,
    this.hoveredColumnId,
    this.hoveredCardIndex,
  });
}

/// Sở hữu vùng đón thẻ, đo vị trí và cuộn dọc của một cột.
class KanbanCardColumn extends StatefulWidget {
  final String columnId;
  final double columnWidth;
  final List<KanbanCard> cards;
  final ValueListenable<CardDragInfo> cardDragNotifier;
  final Widget header;
  final bool readOnly;
  final Widget footer;
  final ValueChanged<KanbanCard> onOpenCard;
  final ValueChanged<Offset>? onHorizontalDragUpdate;
  final ValueChanged<KanbanCard> onCardDragStarted;
  final void Function(String columnId, int index) onCardDragHover;
  final ValueChanged<String> onCardDragLeave;
  final VoidCallback onCardDragEnded;
  final void Function(KanbanCard card, String columnId, int index)
  onCardDropped;

  const KanbanCardColumn({
    super.key,
    required this.columnId,
    required this.columnWidth,
    required this.cards,
    required this.cardDragNotifier,
    required this.header,
    required this.footer,
    required this.onOpenCard,
    this.onHorizontalDragUpdate,
    required this.onCardDragStarted,
    required this.onCardDragHover,
    required this.onCardDragLeave,
    required this.onCardDragEnded,
    required this.onCardDropped,
    this.readOnly = false,
  });

  @override
  State<KanbanCardColumn> createState() => _KanbanCardColumnState();
}

class _KanbanCardColumnState extends State<KanbanCardColumn> {
  final _cardScrollController = ScrollController();
  final _cardListKey = GlobalKey();
  final Map<String, GlobalKey> _cardKeys = {};
  late final ValueNotifier<CardDragInfo> _columnDrag;
  Timer? _verticalScrollTimer;
  double _verticalScrollStep = 0;
  // Nửa chiều cao thẻ nổi dùng chung khi thẻ đi qua các cột.
  static double _draggingCardHalfHeight = 34;

  @override
  void initState() {
    super.initState();
    _columnDrag = ValueNotifier(widget.cardDragNotifier.value);
    widget.cardDragNotifier.addListener(_updateColumnDrag);
  }

  @override
  void didUpdateWidget(covariant KanbanCardColumn oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cardDragNotifier != widget.cardDragNotifier) {
      oldWidget.cardDragNotifier.removeListener(_updateColumnDrag);
      widget.cardDragNotifier.addListener(_updateColumnDrag);
    }
    if (oldWidget.cardDragNotifier != widget.cardDragNotifier ||
        oldWidget.columnId != widget.columnId) {
      _columnDrag.value = widget.cardDragNotifier.value;
    }
  }

  (KanbanCard?, bool, int?) _dragInColumn(CardDragInfo info) {
    final card = info.draggingCard;
    final isHovered = card != null && info.hoveredColumnId == widget.columnId;
    final isSource = card?.columnId == widget.columnId;
    return (
      isSource || isHovered ? card : null,
      isHovered,
      isHovered ? info.hoveredCardIndex : null,
    );
  }

  void _updateColumnDrag() {
    final next = widget.cardDragNotifier.value;
    final current = _columnDrag.value;
    if (_dragInColumn(next) != _dragInColumn(current) ||
        (next.draggingCard == null && current.draggingCard != null)) {
      _columnDrag.value = next;
    }
  }

  void _handleDragStarted(KanbanCard card) {
    final box =
        _cardKeys[card.id]?.currentContext?.findRenderObject() as RenderBox?;
    if (box != null && box.hasSize) {
      _draggingCardHalfHeight = box.size.height / 2;
    }
    widget.onCardDragStarted(card);
  }

  void _handleDragEnded() {
    _stopVerticalScroll();
    widget.onCardDragEnded();
  }

  @override
  void dispose() {
    widget.cardDragNotifier.removeListener(_updateColumnDrag);
    _columnDrag.dispose();
    _stopVerticalScroll();
    _cardScrollController.dispose();
    super.dispose();
  }

  void _handleCardDragUpdate(Offset globalPos) {
    widget.onHorizontalDragUpdate?.call(globalPos);
    _updateVerticalScroll(globalPos);
  }

  void _updateVerticalScroll(Offset globalPos) {
    final renderBox =
        _cardListKey.currentContext?.findRenderObject() as RenderBox?;
    if (renderBox == null || !renderBox.hasSize) return;

    final localPos = renderBox.globalToLocal(globalPos);
    final height = renderBox.size.height;
    const edgeMargin = 60.0;
    const maxStep = 10.0;

    if (localPos.dx < -40 || localPos.dx > renderBox.size.width + 40) {
      _stopVerticalScroll();
      return;
    }

    if (localPos.dy >= -20 && localPos.dy < edgeMargin) {
      final factor = ((edgeMargin - localPos.dy) / edgeMargin).clamp(0.2, 1.0);
      final step = (factor * maxStep).clamp(2.0, maxStep);
      _startVerticalScroll(-step);
    } else if (localPos.dy <= height + 40 &&
        localPos.dy > height - edgeMargin) {
      final factor = ((localPos.dy - (height - edgeMargin)) / edgeMargin).clamp(
        0.2,
        1.0,
      );
      final step = (factor * maxStep).clamp(2.0, maxStep);
      _startVerticalScroll(step);
    } else {
      _stopVerticalScroll();
    }
  }

  void _startVerticalScroll(double step) {
    _verticalScrollStep = step;
    if (_verticalScrollTimer == null || !_verticalScrollTimer!.isActive) {
      _verticalScrollTimer = Timer.periodic(const Duration(milliseconds: 16), (
        _,
      ) {
        if (!_cardScrollController.hasClients) return;
        final newOffset = (_cardScrollController.offset + _verticalScrollStep)
            .clamp(0.0, _cardScrollController.position.maxScrollExtent);
        _cardScrollController.jumpTo(newOffset);
      });
    }
  }

  void _stopVerticalScroll() {
    _verticalScrollTimer?.cancel();
    _verticalScrollTimer = null;
  }

  int _calculateHoverIndex(
    Offset feedbackTopLeft,
    List<KanbanCard> others,
    int? currentHoverIndex,
  ) {
    final centerY = feedbackTopLeft.dy + _draggingCardHalfHeight;
    const double hysteresis = 14.0;

    int? afterLastMeasured;
    for (var i = 0; i < others.length; i++) {
      final box =
          _cardKeys[others[i].id]?.currentContext?.findRenderObject()
              as RenderBox?;
      if (box == null || !box.hasSize || !box.attached) continue;
      var midY = box.localToGlobal(Offset(0, box.size.height / 2)).dy;

      // Nếu đang mở khoảng trống trước thẻ i, thẻ i bị dịch xuống: cần đệm hysteresis để tránh nhảy chập chờn
      if (currentHoverIndex == i) {
        midY += hysteresis;
      } else if (currentHoverIndex == i + 1) {
        midY -= hysteresis;
      }

      if (centerY < midY) return i;
      afterLastMeasured = i + 1;
    }
    return afterLastMeasured ?? others.length;
  }

  @override
  Widget build(BuildContext context) {
    final columnCards = widget.cards;
    final slotIndices = {
      for (var i = 0; i < columnCards.length; i++)
        'slot_${columnCards[i].id}': i,
      'tail_${widget.columnId}': columnCards.length,
    };
    return ValueListenableBuilder<CardDragInfo>(
      valueListenable: _columnDrag,
      builder: (context, dragInfo, _) {
        final draggingCard = widget.readOnly ? null : dragInfo.draggingCard;
        final isDragging = draggingCard != null;
        final isSourceColumn =
            isDragging && draggingCard.columnId == widget.columnId;
        final isHovered =
            dragInfo.hoveredColumnId == widget.columnId && isDragging;

        // Danh sách thẻ không gồm thẻ đang kéo: chỉ số thả (hoveredCardIndex) luôn tính trên danh sách này
        final others = isSourceColumn
            ? columnCards.where((c) => c.id != draggingCard.id).toList()
            : columnCards;

        // Vị trí ban đầu của thẻ đang kéo trong cột nguồn
        final initialSourceIndex = isSourceColumn
            ? columnCards.indexWhere((c) => c.id == draggingCard.id)
            : -1;

        // Vị trí khoảng trống đón thẻ (null khi con trỏ không nằm trên cột này)
        final int? gapIndex = isHovered
            ? (dragInfo.hoveredCardIndex ??
                      (isSourceColumn ? initialSourceIndex : others.length))
                  .clamp(0, others.length)
            : null;

        // Thả về đúng chỗ cũ: giữ nguyên khoảng trống của chính thẻ đang kéo thay vì mở khoảng mới
        final bool holeOpen =
            isSourceColumn &&
            initialSourceIndex >= 0 &&
            gapIndex == initialSourceIndex;

        return Align(
          alignment: Alignment.topLeft,
          child: DragTarget<KanbanCard>(
            onWillAcceptWithDetails: (details) => !widget.readOnly,
            onMove: (details) {
              _updateVerticalScroll(details.offset);

              // DragTarget đã kiểm tra con trỏ; không loại cột theo góc ảnh kéo.
              final activeOthers = details.data.columnId == widget.columnId
                  ? columnCards.where((c) => c.id != details.data.id).toList()
                  : columnCards;
              widget.onCardDragHover(
                widget.columnId,
                _calculateHoverIndex(details.offset, activeOthers, gapIndex),
              );
            },
            onLeave: (_) {
              _stopVerticalScroll();
              widget.onCardDragLeave(widget.columnId);
            },
            onAcceptWithDetails: (details) {
              _stopVerticalScroll();
              // Chỉ chấp nhận thả thẻ khi cột đang thực sự mở ra đón thẻ
              if (!isHovered) return;

              final activeOthers = columnCards
                  .where((c) => c.id != details.data.id)
                  .toList();
              final hoverMax = activeOthers.length;
              final targetIndex = (dragInfo.hoveredCardIndex ?? hoverMax).clamp(
                0,
                hoverMax,
              );
              widget.onCardDropped(details.data, widget.columnId, targetIndex);
            },
            builder: (context, candidateData, rejectedData) {
              return Container(
                width: widget.columnWidth,
                margin: const EdgeInsets.only(right: 14),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: Theme.of(context).colorScheme.outlineVariant,
                    width: 1,
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Tiêu đề cột Kanban
                    widget.header,
                    Padding(
                      key: _cardListKey,
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Danh sách thẻ trong cột kèm cơ chế Kéo - Thả (Drag & Drop) & Tự động Cuộn (Auto-Scroll).
                          // Không chèn/xóa phần tử khi kéo: mỗi thẻ có khoảng trống phía trên co giãn được,
                          // thẻ đang kéo tự thu gọn, nhờ đó một khoảng thu lại đồng thời với một khoảng mở ra.
                          ConstrainedBox(
                            constraints: BoxConstraints(
                              maxHeight:
                                  MediaQuery.of(context).size.height * 0.55,
                            ),
                            child: ListView.builder(
                              controller: _cardScrollController,
                              shrinkWrap: true,
                              padding: EdgeInsets.zero,
                              clipBehavior: Clip.hardEdge,
                              itemCount: columnCards.length + 1,
                              findChildIndexCallback: (key) =>
                                  key is ValueKey<String>
                                  ? slotIndices[key.value]
                                  : null,
                              itemBuilder: (context, index) {
                                if (index == columnCards.length) {
                                  return KanbanCardCollapse(
                                    key: ValueKey('tail_${widget.columnId}'),
                                    expanded:
                                        gapIndex == others.length && !holeOpen,
                                    animate: isDragging,
                                    child: KanbanCardGap(card: draggingCard),
                                  );
                                }
                                final card = columnCards[index];
                                final visibleIndex =
                                    isSourceColumn && index > initialSourceIndex
                                    ? index - 1
                                    : index;
                                return KanbanCardSlot(
                                  readOnly: widget.readOnly,
                                  key: ValueKey('slot_${card.id}'),
                                  card: card,
                                  measurementKey: _cardKeys.putIfAbsent(
                                    card.id,
                                    () => GlobalKey(),
                                  ),
                                  onOpen: () => widget.onOpenCard(card),
                                  onDragStarted: () => _handleDragStarted(card),
                                  onDragUpdate: _handleCardDragUpdate,
                                  onDragEnded: _handleDragEnded,
                                  gapOpen:
                                      gapIndex != null &&
                                      !holeOpen &&
                                      card.id != draggingCard?.id &&
                                      visibleIndex == gapIndex,
                                  cardExpanded:
                                      card.id != draggingCard?.id || holeOpen,
                                  animate: isDragging,
                                  draggingCard: draggingCard,
                                );
                              },
                            ),
                          ),
                          const SizedBox(height: 6),

                          // Nút thêm thẻ viền nét đứt ở cuối cột
                          widget.footer,
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }
}

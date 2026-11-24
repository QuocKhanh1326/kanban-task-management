import 'kanban_add_column_target.dart';
import 'kanban_column_drag_slot.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_snack_bar.dart';
import '../bloc/card_bloc.dart';
import '../bloc/card_event.dart';
import '../bloc/card_state.dart';
import '../bloc/column_bloc.dart';
import '../bloc/column_event.dart';
import '../bloc/column_state.dart';
import '../../domain/entities/board_member.dart';
import '../../domain/entities/board.dart';
import '../../domain/entities/card_filter_criteria.dart';
import '../../domain/entities/kanban_card.dart';
import '../../domain/entities/board_column.dart';
import 'kanban_column_view.dart';
import 'kanban_card_column.dart';

import 'kanban_pagination_dots.dart';

class KanbanBoardCanvas extends StatefulWidget {
  final Board board;
  final List<BoardMember> members;
  final CardFilterCriteria filterCriteria;
  final VoidCallback onCreateColumn;
  final ValueChanged<BoardColumn> onDeleteColumn;
  final ValueChanged<BoardColumn>? onArchiveColumn;
  final bool readOnly;
  const KanbanBoardCanvas({
    super.key,
    required this.board,
    required this.members,
    required this.filterCriteria,
    required this.onCreateColumn,
    required this.onDeleteColumn,
    this.onArchiveColumn,
    this.readOnly = false,
  });
  @override
  State<KanbanBoardCanvas> createState() => _KanbanBoardCanvasState();
}

class _KanbanBoardCanvasState extends State<KanbanBoardCanvas> {
  late final ScrollController _boardScrollController;
  Timer? _boardScrollTimer;
  double _boardScrollStep = 0.0;
  Offset? _lastDragGlobalPos;
  String? _draggingColumnId;
  int? _dragSourceColumnIndex;
  int? _dragHoverColumnIndex;
  bool _hasShownBoard = false;

  Offset _getColumnSlideOffset(int index) {
    if (_draggingColumnId == null ||
        _dragSourceColumnIndex == null ||
        _dragHoverColumnIndex == null) {
      return Offset.zero;
    }
    final from = _dragSourceColumnIndex!;
    final to = _dragHoverColumnIndex!;
    if (from == to || index == from) return Offset.zero;

    // Khi kéo sang phải: các cột ở giữa (from, to] trượt sang trái nhường chỗ
    if (from < to) {
      if (index > from && index <= to) {
        return const Offset(-1.0, 0.0);
      }
    }
    // Khi kéo sang trái: các cột ở giữa [to, from) trượt sang phải nhường chỗ
    else if (from > to) {
      if (index >= to && index < from) {
        return const Offset(1.0, 0.0);
      }
    }
    return Offset.zero;
  }

  // Quản lý phiên kéo thả thẻ trên toàn bảng bằng ValueNotifier để tối ưu FPS khi di chuyển chuột nhanh
  final ValueNotifier<CardDragInfo> _cardDragNotifier = ValueNotifier(
    const CardDragInfo(),
  );

  void _handleCardDragStarted(KanbanCard card, String columnId) {
    context.read<CardBloc>().add(const CardDragStateChanged(true));
    final cardState = context.read<CardBloc>().state;
    int initialIndex = 0;
    if (cardState is CardLoaded) {
      final colCards =
          cardState.cards
              .where((c) => c.columnId == columnId && _matchesFilter(c))
              .toList()
            ..sort((a, b) => a.position.compareTo(b.position));
      final found = colCards.indexWhere((c) => c.id == card.id);
      if (found != -1) initialIndex = found;
    }
    _cardDragNotifier.value = CardDragInfo(
      draggingCard: card,
      hoveredColumnId: columnId,
      hoveredCardIndex: initialIndex,
    );
  }

  void _handleCardDragHover(String columnId, int hoverIndex) {
    final current = _cardDragNotifier.value;
    if (current.hoveredColumnId != columnId ||
        current.hoveredCardIndex != hoverIndex) {
      _cardDragNotifier.value = CardDragInfo(
        draggingCard: current.draggingCard,
        hoveredColumnId: columnId,
        hoveredCardIndex: hoverIndex,
      );
    }
  }

  void _handleCardDragLeave(String columnId) {
    final current = _cardDragNotifier.value;
    if (current.hoveredColumnId == columnId) {
      _cardDragNotifier.value = CardDragInfo(
        draggingCard: current.draggingCard,
        hoveredColumnId: null,
        hoveredCardIndex: null,
      );
    }
  }

  void _handleCardDragEnded() {
    _stopBoardScroll();
    context.read<CardBloc>().add(const CardDragStateChanged(false));
    if (_cardDragNotifier.value.draggingCard != null) {
      _cardDragNotifier.value = const CardDragInfo();
    }
  }

  void _handleCardDropped(
    KanbanCard card,
    String targetColumnId,
    int targetIndex,
  ) {
    _stopBoardScroll();
    context.read<CardBloc>().add(const CardDragStateChanged(false));
    final cardState = context.read<CardBloc>().state;
    if (cardState is! CardLoaded) return;

    context.read<CardBloc>().add(
      CardMoved(
        cardId: card.id,
        targetColumnId: targetColumnId,
        targetIndex: widget.filterCriteria.resolveDropIndex(
          cardState.cards,
          movedCardId: card.id,
          targetColumnId: targetColumnId,
          visibleIndex: targetIndex,
        ),
        boardId: widget.board.id,
      ),
    );

    _cardDragNotifier.value = const CardDragInfo();
  }

  bool _matchesFilter(KanbanCard card) => widget.filterCriteria.matches(card);
  @override
  void initState() {
    super.initState();
    _boardScrollController = ScrollController();
  }

  void _scrollToColumn(int index) {
    if (!_boardScrollController.hasClients) return;
    final colWidth =
        (MediaQuery.of(context).size.width * 0.85).clamp(280.0, 340.0) + 14.0;
    _boardScrollController.animateTo(
      index * colWidth,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    _cardDragNotifier.dispose();
    _stopBoardScroll();
    _boardScrollController.dispose();
    super.dispose();
  }

  void _handleBoardHorizontalDrag(Offset globalPos) {
    if (!mounted) return;
    _lastDragGlobalPos = globalPos;
    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;
    const edgeMargin = 70.0;
    const maxStep = 16.0;

    // Nếu con trỏ ở vùng đáy màn hình (dưới 65% chiều cao) hoặc quá cao (< 80px): Ngưng cuộn tự động
    if (globalPos.dy < 80.0 || globalPos.dy > screenHeight * 0.65) {
      _stopBoardScroll();
      return;
    }

    if (globalPos.dx < edgeMargin) {
      // Chỉ cuộn sang trái nếu bảng chưa ở vị trí đầu tiên
      if (_boardScrollController.hasClients &&
          _boardScrollController.offset <= 0) {
        _stopBoardScroll();
        return;
      }
      final factor = ((edgeMargin - globalPos.dx) / edgeMargin).clamp(0.2, 1.5);
      final step = (factor * maxStep).clamp(3.0, maxStep * 1.5);
      _startBoardScroll(-step);
    } else if (globalPos.dx > screenWidth - edgeMargin) {
      final factor = ((globalPos.dx - (screenWidth - edgeMargin)) / edgeMargin)
          .clamp(0.2, 1.5);
      final step = (factor * maxStep).clamp(3.0, maxStep * 1.5);
      _startBoardScroll(step);
    } else {
      _stopBoardScroll();
    }
  }

  void _startBoardScroll(double step) {
    _boardScrollStep = step;
    if (_boardScrollTimer == null || !_boardScrollTimer!.isActive) {
      _boardScrollTimer = Timer.periodic(const Duration(milliseconds: 16), (_) {
        if (!_boardScrollController.hasClients) return;
        final newOffset = (_boardScrollController.offset + _boardScrollStep)
            .clamp(0.0, _boardScrollController.position.maxScrollExtent);
        _boardScrollController.jumpTo(newOffset);

        // Tự động cập nhật cột đang đón thẻ khi bảng trượt ngang
        if (_cardDragNotifier.value.draggingCard != null &&
            _lastDragGlobalPos != null) {
          _updateHoveredColumnOnScroll(_lastDragGlobalPos!);
        }
      });
    }
  }

  void _updateHoveredColumnOnScroll(Offset globalPos) {
    final columnState = context.read<ColumnBloc>().state;
    if (columnState is! ColumnLoaded || columnState.activeColumns.isEmpty) {
      return;
    }

    final screenHeight = MediaQuery.of(context).size.height;
    // Nếu con trỏ ở vùng đáy màn hình: Hủy trạng thái đón thẻ ngay lập tức
    if (globalPos.dy < 80.0 || globalPos.dy > screenHeight * 0.65) {
      final current = _cardDragNotifier.value;
      if (current.hoveredColumnId != null) {
        _cardDragNotifier.value = CardDragInfo(
          draggingCard: current.draggingCard,
          hoveredColumnId: null,
          hoveredCardIndex: null,
        );
      }
      return;
    }

    final columns = columnState.activeColumns;
    final screenWidth = MediaQuery.of(context).size.width;
    final colWidth = (screenWidth * 0.85).clamp(280.0, 340.0);
    const colMargin = 14.0;
    const listPaddingLeft = 16.0;
    final colSlotWidth = colWidth + colMargin;

    final contentX =
        _boardScrollController.offset + globalPos.dx - listPaddingLeft;
    final colIndex = (contentX / colSlotWidth).floor();

    if (colIndex >= 0 && colIndex < columns.length) {
      final col = columns[colIndex];
      final current = _cardDragNotifier.value;
      if (current.hoveredColumnId != col.id) {
        final cardState = context.read<CardBloc>().state;
        int hoverIdx = 0;
        if (cardState is CardLoaded) {
          final colCards = cardState.cards
              .where((c) => c.columnId == col.id && _matchesFilter(c))
              .toList();
          hoverIdx = colCards.length;
        }
        _cardDragNotifier.value = CardDragInfo(
          draggingCard: current.draggingCard,
          hoveredColumnId: col.id,
          hoveredCardIndex: hoverIdx,
        );
      }
    }
  }

  void _stopBoardScroll() {
    _boardScrollTimer?.cancel();
    _boardScrollTimer = null;
    _lastDragGlobalPos = null;
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: BlocConsumer<ColumnBloc, ColumnState>(
      listener: (context, state) {
        if (state is ColumnFailureState &&
            !state.accessDenied &&
            _hasShownBoard) {
          showAppSnackBar(context, state.message);
        }
      },
      builder: (context, state) {
        if (state is ColumnFailureState && !_hasShownBoard) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(state.message, textAlign: TextAlign.center),
            ),
          );
        }
        final (waitingForCards, cardLoadError) = context
            .select<CardBloc, (bool, String?)>((bloc) {
              if (_hasShownBoard) return (false, null);
              return switch (bloc.state) {
                CardInitial() || CardLoading() => (true, null),
                CardFailureState(:final message) => (false, message),
                _ => (false, null),
              };
            });
        if (state is ColumnInitial ||
            state is ColumnLoading ||
            (state is ColumnLoaded && waitingForCards)) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(
                  width: 32,
                  height: 32,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Đang tải bảng công việc...',
                  style: AppTypography.bodySmall.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          );
        }

        if (state is ColumnLoaded) {
          if (cardLoadError != null) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(cardLoadError, textAlign: TextAlign.center),
              ),
            );
          }
          _hasShownBoard = true;
          final columns = state.activeColumns;
          if (widget.readOnly && columns.isEmpty) {
            return const Center(child: Text('Bảng chưa có cột.'));
          }
          final colWidth = (MediaQuery.of(context).size.width * 0.85).clamp(
            280.0,
            340.0,
          );

          return Column(
            children: [
              // Horizontal Column Carousel View
              Expanded(
                child: ListView.builder(
                  controller: _boardScrollController,
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  addAutomaticKeepAlives: true,
                  scrollCacheExtent: ScrollCacheExtent.pixels(colWidth * 2),
                  itemCount: columns.length + (widget.readOnly ? 0 : 1),
                  itemBuilder: (context, index) {
                    // Cột cuối cùng là nút thêm cột mới
                    if (index == columns.length) {
                      return KanbanAddColumnTarget(
                        onMove: (details) {
                          if (_dragHoverColumnIndex != columns.length - 1) {
                            setState(() {
                              _dragHoverColumnIndex = columns.length - 1;
                            });
                          }
                        },
                        onAcceptWithDetails: (details) {
                          final draggedCol = details.data;
                          if (columns.isNotEmpty &&
                              draggedCol.id == columns.last.id) {
                            setState(() {
                              _draggingColumnId = null;
                              _dragSourceColumnIndex = null;
                              _dragHoverColumnIndex = null;
                            });
                            return;
                          }
                          context.read<ColumnBloc>().add(
                            ColumnMoved(
                              columnId: draggedCol.id,
                              targetIndex: columns.length,
                              boardId: widget.board.id,
                            ),
                          );
                          setState(() {
                            _draggingColumnId = null;
                            _dragSourceColumnIndex = null;
                            _dragHoverColumnIndex = null;
                          });
                        },
                        onPressed: () => widget.onCreateColumn(),
                      );
                    }

                    final column = columns[index];
                    final cardState = context.read<CardBloc>().state;
                    final columnCards = cardState is CardLoaded
                        ? (cardState.cards
                              .where((c) => c.columnId == column.id)
                              .toList()
                            ..sort((a, b) => a.position.compareTo(b.position)))
                        : <KanbanCard>[];

                    return KanbanColumnDragSlot(
                      readOnly: widget.readOnly,
                      column: column,
                      columnWidth: colWidth,
                      cards: columnCards.where(_matchesFilter).toList(),
                      slideOffset: _getColumnSlideOffset(index),
                      dragging: _draggingColumnId != null,
                      onMove: (details) {
                        if (_dragHoverColumnIndex != index) {
                          setState(() {
                            _dragHoverColumnIndex = index;
                          });
                        }
                      },
                      onAcceptWithDetails: (details) {
                        final draggedCol = details.data;
                        final targetIndex = _dragHoverColumnIndex ?? index;

                        // Tránh cập nhật vị trí vô ích khi thả vào đúng vị trí ban đầu
                        if (draggedCol.id == column.id ||
                            targetIndex == _dragSourceColumnIndex) {
                          setState(() {
                            _draggingColumnId = null;
                            _dragSourceColumnIndex = null;
                            _dragHoverColumnIndex = null;
                          });
                          return;
                        }

                        context.read<ColumnBloc>().add(
                          ColumnMoved(
                            columnId: draggedCol.id,
                            targetIndex: targetIndex,
                            boardId: widget.board.id,
                          ),
                        );
                        setState(() {
                          _draggingColumnId = null;
                          _dragSourceColumnIndex = null;
                          _dragHoverColumnIndex = null;
                        });
                      },
                      onDragStarted: () {
                        setState(() {
                          _draggingColumnId = column.id;
                          _dragSourceColumnIndex = index;
                          _dragHoverColumnIndex = index;
                        });
                      },
                      onDragUpdate: (details) =>
                          _handleBoardHorizontalDrag(details.globalPosition),
                      onDragEnd: (_) {
                        _stopBoardScroll();
                        setState(() {
                          _draggingColumnId = null;
                          _dragSourceColumnIndex = null;
                          _dragHoverColumnIndex = null;
                        });
                      },
                      onDraggableCanceled: (_, _) {
                        _stopBoardScroll();
                        setState(() {
                          _draggingColumnId = null;
                          _dragSourceColumnIndex = null;
                          _dragHoverColumnIndex = null;
                        });
                      },
                      child: RepaintBoundary(
                        child: KanbanColumnView(
                          key: ValueKey(column.id),
                          column: column,
                          boardId: widget.board.id,
                          boardTitle: widget.board.title,
                          allColumns: columns,
                          members: widget.members,
                          readOnly: widget.readOnly,
                          columnWidth: colWidth,
                          cardFilter: _matchesFilter,
                          cardDragNotifier: _cardDragNotifier,
                          onCardDragStarted: (card) =>
                              _handleCardDragStarted(card, column.id),
                          onCardDragHover: (columnId, hoverIndex) =>
                              _handleCardDragHover(columnId, hoverIndex),
                          onCardDragLeave: (columnId) =>
                              _handleCardDragLeave(columnId),
                          onCardDragEnded: _handleCardDragEnded,
                          onCardDropped: _handleCardDropped,
                          onDelete: () => widget.onDeleteColumn(column),
                          onArchive: widget.onArchiveColumn == null
                              ? null
                              : () => widget.onArchiveColumn!(column),
                          onHorizontalDragUpdate: _handleBoardHorizontalDrag,
                        ),
                      ),
                    );
                  },
                ),
              ),

              // Chỉ báo vị trí cột dạng chấm, tách widget riêng để chỉ vẽ lại khi cuộn
              if (columns.isNotEmpty)
                KanbanPaginationDots(
                  scrollController: _boardScrollController,
                  columnCount: columns.length,
                  onTap: _scrollToColumn,
                ),
            ],
          );
        }

        return const SizedBox.shrink();
      },
    ),
  );
}

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/avatar_utils.dart';
import '../../domain/entities/board.dart';
import '../../domain/entities/board_column.dart';
import '../../domain/entities/board_member.dart';
import '../../domain/entities/card_dependency.dart';
import '../../domain/entities/card_filter_criteria.dart';
import '../../domain/entities/kanban_card.dart';
import '../../domain/repositories/card_dependency_repository.dart';
import '../../domain/timeline/timeline_layout_calculator.dart';
import '../bloc/card_bloc.dart';
import '../bloc/card_event.dart';
import '../bloc/card_state.dart';
import '../bloc/column_bloc.dart';
import '../bloc/column_state.dart';
import '../bloc/label_bloc.dart';
import '../card_detail_builder.dart';
import 'timeline_chrome_widgets.dart';
import 'timeline_dependency_painter.dart';

class KanbanTimelineCanvas extends StatefulWidget {
  final Board board;
  final List<BoardMember> members;
  final CardFilterCriteria filterCriteria;
  final bool readOnly;
  final CardDependencyRepository? dependencyRepository;
  final ValueChanged<List<CardDependency>>? onDependenciesLoaded;

  const KanbanTimelineCanvas({
    super.key,
    required this.board,
    required this.members,
    required this.filterCriteria,
    required this.readOnly,
    this.dependencyRepository,
    this.onDependenciesLoaded,
  });

  @override
  State<KanbanTimelineCanvas> createState() => _KanbanTimelineCanvasState();
}

class _KanbanTimelineCanvasState extends State<KanbanTimelineCanvas> {
  static const double _rowHeight = 48.0;
  static const double _headerHeight = 38.0;

  late final ScrollController _headerHController;
  late final ScrollController _bodyHController;

  TimelineScale _scale = TimelineScale.day;
  bool _leftCollapsed = false;
  List<CardDependency> _dependencies = const [];
  bool _didInitialScroll = false;

  double get _dayWidth => switch (_scale) {
    TimelineScale.day => 44.0,
    TimelineScale.week => 28.0,
    TimelineScale.month => 18.0,
  };

  double get _leftColumnWidth => _leftCollapsed ? 48.0 : 136.0;

  @override
  void initState() {
    super.initState();
    _headerHController = ScrollController();
    _bodyHController = ScrollController()
      ..addListener(() {
        if (_headerHController.hasClients &&
            _headerHController.offset != _bodyHController.offset) {
          _headerHController.jumpTo(_bodyHController.offset);
        }
      });
    final cached = widget.dependencyRepository?.getCachedDependencies(
      widget.board.id,
    );
    if (cached != null) {
      _dependencies = cached;
      widget.onDependenciesLoaded?.call(cached);
    }
    unawaited(_loadDependencies());
  }

  @override
  void dispose() {
    _headerHController.dispose();
    _bodyHController.dispose();
    super.dispose();
  }

  Future<void> _loadDependencies() async {
    final repo = widget.dependencyRepository;
    if (repo == null) return;
    try {
      final local = await repo.getLocalDependencies(widget.board.id);
      if (mounted) {
        setState(() => _dependencies = local);
        widget.onDependenciesLoaded?.call(local);
      }
      final synced = await repo.fetchDependencies(widget.board.id);
      if (mounted) {
        setState(() => _dependencies = synced);
        widget.onDependenciesLoaded?.call(synced);
      }
    } catch (_) {}
  }

  void _animateToDayIndex(int dayIndex, {double viewportOffset = 0.35}) {
    if (!_bodyHController.hasClients) return;
    final viewport = _bodyHController.position.viewportDimension;
    final target = (dayIndex * _dayWidth - viewport * viewportOffset).clamp(
      0.0,
      _bodyHController.position.maxScrollExtent,
    );
    _bodyHController.animateTo(
      target,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOut,
    );
  }

  void _scrollToInitialPosition(TimelineLayoutResult layout) {
    if (layout.items.isEmpty) return;
    final now = DateTime.now();
    final todayDay = DateTime(now.year, now.month, now.day);
    final winStart = todayDay.subtract(const Duration(days: 3));
    final winEnd = todayDay.add(const Duration(days: 7));
    final nearToday = layout.items.any(
      (i) => !i.endDate.isBefore(winStart) && !i.startDate.isAfter(winEnd),
    );
    if (nearToday) {
      _animateToDayIndex(todayDay.difference(layout.rangeStart).inDays);
      return;
    }
    var earliest = layout.items.first.startDate;
    for (final item in layout.items) {
      if (item.startDate.isBefore(earliest)) earliest = item.startDate;
    }
    _animateToDayIndex(
      earliest.difference(layout.rangeStart).inDays,
      viewportOffset: 0.12,
    );
  }

  Future<void> _openCardDetail(
    KanbanCard card,
    List<BoardColumn> allColumns,
  ) async {
    final labelBloc = context.read<LabelBloc>();
    final cardBloc = context.read<CardBloc>();
    var editBase = card;

    void saveEdits(KanbanCard updated) {
      if (!mounted || widget.readOnly) return;
      final state = cardBloc.state;
      if (state is CardLoaded) {
        for (final latest in state.cards) {
          if (latest.id == updated.id) {
            editBase = latest;
            break;
          }
        }
      }
      cardBloc.add(
        CardUpdated(card: updated, boardId: widget.board.id, base: editBase),
      );
      editBase = updated;
    }

    final updatedCard = await Navigator.push<KanbanCard>(
      context,
      MaterialPageRoute(
        builder: (_) => MultiBlocProvider(
          providers: [
            BlocProvider.value(value: labelBloc),
            BlocProvider.value(value: cardBloc),
          ],
          child: context.read<CardDetailBuilder>()(
            card: card,
            boardTitle: widget.board.title,
            columns: allColumns,
            members: widget.members,
            onUpdateCard: saveEdits,
            onDeleteCard: () {
              if (!mounted || widget.readOnly) return;
              cardBloc.add(
                CardDeleted(cardId: card.id, boardId: widget.board.id),
              );
            },
          ),
        ),
      ),
    );
    if (!mounted) return;
    if (updatedCard != null && updatedCard != editBase) {
      saveEdits(updatedCard);
    }
    cardBloc.add(CardsFetchRequested(widget.board.id, silent: true));
    unawaited(_loadDependencies());
  }

  Color _barColor(BuildContext context, TimelineBarStatus status) {
    final scheme = Theme.of(context).colorScheme;
    return switch (status) {
      TimelineBarStatus.completed => AppTheme.successOf(context),
      TimelineBarStatus.conflict => scheme.error,
      TimelineBarStatus.overdue => AppTheme.warningOf(context),
      TimelineBarStatus.inProgress => scheme.primary,
    };
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final columnState = context.watch<ColumnBloc>().state;
    final cardState = context.watch<CardBloc>().state;

    if (columnState is ColumnLoading || cardState is CardLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final columns = columnState is ColumnLoaded
        ? columnState.activeColumns
        : const <BoardColumn>[];
    final allColumns = columnState is ColumnLoaded
        ? columnState.columns
        : const <BoardColumn>[];
    final cards = cardState is CardLoaded
        ? cardState.cards.where(widget.filterCriteria.matches).toList()
        : const <KanbanCard>[];

    final layout = TimelineLayoutCalculator.build(
      columns: columns,
      cards: cards,
      dependencies: _dependencies,
    );

    if (!_didInitialScroll && layout.items.isNotEmpty) {
      _didInitialScroll = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scrollToInitialPosition(layout);
      });
    }

    final totalWidth = layout.totalDays * _dayWidth;
    final now = DateTime.now();
    final todayDay = DateTime(now.year, now.month, now.day);
    final todayIdx = todayDay.difference(layout.rangeStart).inDays;

    return Container(
      color: scheme.surfaceContainerLowest,
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            TimelineToolbar(
              scale: _scale,
              unscheduledCount: layout.unscheduledCards.length,
              onScaleChanged: (next) {
                setState(() => _scale = next);
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) _scrollToInitialPosition(layout);
                });
              },
              onToday: () => _animateToDayIndex(todayIdx),
              onUnscheduledTap: () => showUnscheduledCardsSheet(
                context: context,
                unscheduled: layout.unscheduledCards,
                allColumns: allColumns,
                onSelectCard: (card) => _openCardDetail(card, allColumns),
              ),
            ),
            if (layout.items.isEmpty)
              Expanded(
                child: EmptyTimelineBody(
                  hasUnscheduled: layout.unscheduledCards.isNotEmpty,
                  unscheduledCount: layout.unscheduledCards.length,
                  onShowUnscheduled: () => showUnscheduledCardsSheet(
                    context: context,
                    unscheduled: layout.unscheduledCards,
                    allColumns: allColumns,
                    onSelectCard: (card) => _openCardDetail(card, allColumns),
                  ),
                ),
              )
            else ...[
              TimelineDateHeader(
                headerHeight: _headerHeight,
                leftColumnWidth: _leftColumnWidth,
                leftCollapsed: _leftCollapsed,
                onToggleLeftColumn: () =>
                    setState(() => _leftCollapsed = !_leftCollapsed),
                headerHController: _headerHController,
                rangeStart: layout.rangeStart,
                totalDays: layout.totalDays,
                todayIndex: todayIdx,
                dayWidth: _dayWidth,
                scale: _scale,
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final contentHeight = math.max(
                      layout.items.length * _rowHeight,
                      constraints.maxHeight,
                    );
                    return SingleChildScrollView(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          TimelineLeftColumn(
                            items: layout.items,
                            width: _leftColumnWidth,
                            rowHeight: _rowHeight,
                            minHeight: contentHeight,
                            collapsed: _leftCollapsed,
                            onSelectCard: (card) =>
                                _openCardDetail(card, allColumns),
                          ),
                          Expanded(
                            child: _buildGanttGrid(
                              context,
                              layout,
                              totalWidth,
                              todayIdx,
                              allColumns,
                              contentHeight,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
            const TimelineLegendBar(),
          ],
        ),
      ),
    );
  }

  Widget _buildGanttGrid(
    BuildContext context,
    TimelineLayoutResult layout,
    double totalWidth,
    int todayIdx,
    List<BoardColumn> allColumns,
    double contentHeight,
  ) {
    final scheme = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      controller: _bodyHController,
      scrollDirection: Axis.horizontal,
      child: SizedBox(
        width: totalWidth,
        height: contentHeight,
        child: Stack(
          children: [
            Row(
              children: List.generate(layout.totalDays, (_) {
                return Container(
                  width: _dayWidth,
                  height: double.infinity,
                  decoration: BoxDecoration(
                    border: Border(
                      right: BorderSide(
                        color: scheme.outlineVariant.withValues(alpha: 0.35),
                      ),
                    ),
                  ),
                );
              }),
            ),
            Column(
              children: List.generate(
                layout.items.length,
                (_) => Container(
                  height: _rowHeight,
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: scheme.outlineVariant.withValues(alpha: 0.45),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (todayIdx >= 0 && todayIdx < layout.totalDays)
              Positioned(
                left: todayIdx * _dayWidth + _dayWidth / 2,
                top: 0,
                bottom: 0,
                child: IgnorePointer(
                  child: Container(width: 1.8, color: scheme.error),
                ),
              ),
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: TimelineDependencyPainter(
                    items: layout.items,
                    dependencies: _dependencies,
                    conflictCardIds: layout.conflictCardIds,
                    rangeStart: layout.rangeStart,
                    dayWidth: _dayWidth,
                    rowHeight: _rowHeight,
                    normalColor: scheme.onSurfaceVariant,
                    conflictColor: scheme.error,
                  ),
                ),
              ),
            ),
            for (var i = 0; i < layout.items.length; i++)
              _buildGanttBar(
                context,
                layout.items[i],
                i,
                layout.rangeStart,
                totalWidth,
                allColumns,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildGanttBar(
    BuildContext context,
    TimelineItem item,
    int rowIndex,
    DateTime rangeStart,
    double totalWidth,
    List<BoardColumn> allColumns,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final startOffsetDays = item.startDate.difference(rangeStart).inDays;
    final left = startOffsetDays * _dayWidth + 3;
    final barWidth = (item.durationDays * _dayWidth - 6).clamp(
      28.0,
      double.infinity,
    );
    final fill = _barColor(context, item.status);
    final onFill = AppTheme.onColor(fill);
    final assignee = item.card.assignees.isNotEmpty
        ? item.card.assignees.first
        : null;
    final initials = assignee == null
        ? null
        : extractInitials(assignee.name, fallback: '?');
    final extraCount = item.card.assignees.length > 1
        ? item.card.assignees.length - 1
        : 0;
    final assigneeLabel = initials == null
        ? null
        : (extraCount > 0 ? '$initials+$extraCount' : initials);
    final compact = barWidth < 88;
    final labelMaxW = compact
        ? math.min(160.0, math.max(0.0, totalWidth - left - barWidth - 10))
        : 0.0;
    final pill = Material(
      color: fill,
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: () => _openCardDetail(item.card, allColumns),
        child: SizedBox(
          width: barWidth,
          height: 28,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              mainAxisAlignment: compact && assigneeLabel != null
                  ? MainAxisAlignment.center
                  : MainAxisAlignment.start,
              children: [
                if (assigneeLabel != null) ...[
                  Flexible(
                    flex: compact ? 1 : 0,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        assigneeLabel,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: onFill,
                        ),
                      ),
                    ),
                  ),
                  if (!compact)
                    Container(
                      width: 1,
                      height: 10,
                      margin: const EdgeInsets.symmetric(horizontal: 5),
                      color: onFill.withValues(alpha: 0.35),
                    ),
                ],
                if (!compact)
                  Expanded(
                    child: Text(
                      item.card.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: onFill,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    return Positioned(
      left: left,
      top: rowIndex * _rowHeight + 10,
      width: compact && labelMaxW >= 28 ? null : barWidth,
      height: 28,
      child: compact && labelMaxW >= 28
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                pill,
                const SizedBox(width: 6),
                InkWell(
                  borderRadius: BorderRadius.circular(4),
                  onTap: () => _openCardDetail(item.card, allColumns),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: labelMaxW),
                    child: Text(
                      item.card.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                ),
              ],
            )
          : pill,
    );
  }
}

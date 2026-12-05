import 'package:flutter/material.dart';

import '../../../../core/errors/failures.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_snack_bar.dart';
import '../../domain/entities/card_dependency.dart';
import '../../domain/entities/kanban_card.dart';
import '../../domain/repositories/card_dependency_repository.dart';
import '../../domain/timeline/dependency_cycle_detector.dart';

class CardDependenciesSection extends StatefulWidget {
  final String boardId;
  final KanbanCard card;
  final List<KanbanCard> boardCards;
  final bool canWrite;
  final CardDependencyRepository repository;

  const CardDependenciesSection({
    super.key,
    required this.boardId,
    required this.card,
    required this.boardCards,
    required this.canWrite,
    required this.repository,
  });

  @override
  State<CardDependenciesSection> createState() =>
      _CardDependenciesSectionState();
}

class _CardDependenciesSectionState extends State<CardDependenciesSection> {
  List<CardDependency> _dependencies = const [];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _dependencies =
        widget.repository.getCachedDependencies(widget.boardId) ?? const [];
    _loadDependencies();
  }

  Future<void> _loadDependencies() async {
    try {
      final local = await widget.repository.getLocalDependencies(
        widget.boardId,
      );
      if (mounted) {
        setState(() => _dependencies = local);
      }
      final synced = await widget.repository.fetchDependencies(widget.boardId);
      if (mounted) {
        setState(() => _dependencies = synced);
      }
    } catch (_) {}
  }

  Future<void> _addPredecessor(KanbanCard predecessor) async {
    if (_busy || !widget.canWrite) return;
    setState(() => _busy = true);
    try {
      await widget.repository.addDependency(
        boardId: widget.boardId,
        predecessorCardId: predecessor.id,
        successorCardId: widget.card.id,
      );
      final updated = await widget.repository.getLocalDependencies(
        widget.boardId,
      );
      if (mounted) {
        setState(() => _dependencies = updated);
      }
    } on Failure catch (error) {
      if (mounted) showAppSnackBar(context, error.message);
    } catch (_) {
      if (mounted) {
        showAppSnackBar(context, 'Không thể thêm phụ thuộc công việc.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _removeEdge(CardDependency edge) async {
    if (_busy || !widget.canWrite) return;
    setState(() => _busy = true);
    try {
      await widget.repository.removeDependency(
        boardId: widget.boardId,
        predecessorCardId: edge.predecessorCardId,
        successorCardId: edge.successorCardId,
      );
      final updated = await widget.repository.getLocalDependencies(
        widget.boardId,
      );
      if (mounted) {
        setState(() => _dependencies = updated);
      }
    } on Failure catch (error) {
      if (mounted) showAppSnackBar(context, error.message);
    } catch (_) {
      if (mounted) {
        showAppSnackBar(context, 'Không thể gỡ phụ thuộc công việc.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showPredecessorPicker() {
    final blockedIds = DependencyCycleDetector.blockedPredecessorIds(
      targetCardId: widget.card.id,
      existing: _dependencies,
    );
    final candidates =
        widget.boardCards
            .where((c) => c.id != widget.card.id)
            .toList()
          ..sort((a, b) => a.title.compareTo(b.title));

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        final maxHeight = MediaQuery.of(sheetCtx).size.height * 0.7;
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Chọn công việc cần hoàn thành trước',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(sheetCtx).pop(),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                if (candidates.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('Bảng hiện chưa có thẻ nào khác.'),
                  )
                else
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: candidates.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final item = candidates[index];
                        final blocked = blockedIds.contains(item.id);
                        return ListTile(
                          minTileHeight: 52,
                          enabled: !blocked,
                          leading: Icon(
                            blocked
                                ? Icons.block
                                : Icons.subdirectory_arrow_right,
                            size: 20,
                          ),
                          title: Text(
                            item.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            blocked
                                ? 'Không thể chọn vì đã phụ thuộc hoặc tạo vòng lặp'
                                : _formatDateRange(item),
                            style: TextStyle(
                              fontSize: 12,
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurfaceVariant,
                            ),
                          ),
                          onTap: blocked
                              ? null
                              : () {
                                  Navigator.of(sheetCtx).pop();
                                  _addPredecessor(item);
                                },
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  String _formatDateRange(KanbanCard card) {
    String fmt(DateTime d) =>
        '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
    if (card.startDate != null && card.dueDate != null) {
      return '${fmt(card.startDate!)} - ${fmt(card.dueDate!)}';
    }
    if (card.dueDate != null) return 'Hạn chót: ${fmt(card.dueDate!)}';
    if (card.startDate != null) return 'Bắt đầu: ${fmt(card.startDate!)}';
    return 'Chưa đặt ngày';
  }

  @override
  Widget build(BuildContext context) {
    final cardById = {for (final c in widget.boardCards) c.id: c};
    cardById[widget.card.id] = widget.card;

    final predecessors = _dependencies
        .where((dep) => dep.successorCardId == widget.card.id)
        .toList();
    final successors = _dependencies
        .where((dep) => dep.predecessorCardId == widget.card.id)
        .toList();
    final conflicts = DependencyCycleDetector.findScheduleConflicts(
      cards: cardById.values.toList(),
      dependencies: predecessors,
    );

    final scheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'PHỤ THUỘC CÔNG VIỆC',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: scheme.onSurfaceVariant,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              if (widget.canWrite)
                TextButton.icon(
                  onPressed: _busy ? null : _showPredecessorPicker,
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('Thêm'),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                ),
            ],
          ),
          if (conflicts.isNotEmpty) ...[
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: scheme.error),
              ),
              child: Text(
                'Cảnh báo xung đột lịch: "${conflicts.first.predecessor.title}" kết thúc sau ngày bắt đầu của thẻ này (${conflicts.first.overlapDays} ngày).',
                style: AppTypography.bodySmall.copyWith(color: scheme.error),
              ),
            ),
          ],
          const SizedBox(height: 8),
          _DependencyGroup(
            label: 'Chờ hoàn thành trước',
            emptyText: 'Không phụ thuộc công việc nào',
            edges: predecessors,
            resolveCard: (edge) => cardById[edge.predecessorCardId],
            canWrite: widget.canWrite && !_busy,
            onRemove: _removeEdge,
            dateFormatter: _formatDateRange,
          ),
          const SizedBox(height: 12),
          _DependencyGroup(
            label: 'Đang chặn công việc khác',
            emptyText: 'Không chặn công việc nào',
            edges: successors,
            resolveCard: (edge) => cardById[edge.successorCardId],
            canWrite: widget.canWrite && !_busy,
            onRemove: _removeEdge,
            dateFormatter: _formatDateRange,
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }
}

class _DependencyGroup extends StatelessWidget {
  final String label;
  final String emptyText;
  final List<CardDependency> edges;
  final KanbanCard? Function(CardDependency) resolveCard;
  final bool canWrite;
  final ValueChanged<CardDependency> onRemove;
  final String Function(KanbanCard) dateFormatter;

  const _DependencyGroup({
    required this.label,
    required this.emptyText,
    required this.edges,
    required this.resolveCard,
    required this.canWrite,
    required this.onRemove,
    required this.dateFormatter,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTypography.bodySmall.copyWith(
            fontWeight: FontWeight.w600,
            color: scheme.onSurface,
          ),
        ),
        const SizedBox(height: 6),
        if (edges.isEmpty)
          Text(
            emptyText,
            style: AppTypography.bodySmall.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          )
        else
          Column(
            children: [
              for (final edge in edges) ...[
                _DependencyRow(
                  card: resolveCard(edge),
                  dateText: resolveCard(edge) != null
                      ? dateFormatter(resolveCard(edge)!)
                      : '',
                  onRemove: canWrite ? () => onRemove(edge) : null,
                ),
                const SizedBox(height: 6),
              ],
            ],
          ),
      ],
    );
  }
}

class _DependencyRow extends StatelessWidget {
  final KanbanCard? card;
  final String dateText;
  final VoidCallback? onRemove;

  const _DependencyRow({
    required this.card,
    required this.dateText,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        children: [
          Icon(
            Icons.link_rounded,
            size: 18,
            color: scheme.primary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  card?.title ?? 'Công việc cùng bảng',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodySmall.copyWith(
                    color: scheme.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (dateText.isNotEmpty)
                  Text(
                    dateText,
                    style: TextStyle(
                      fontSize: 11,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          if (onRemove != null)
            IconButton(
              tooltip: 'Gỡ phụ thuộc',
              onPressed: onRemove,
              icon: const Icon(Icons.close, size: 18),
              constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
              padding: EdgeInsets.zero,
            ),
        ],
      ),
    );
  }
}

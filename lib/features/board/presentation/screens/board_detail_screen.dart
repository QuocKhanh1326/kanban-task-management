import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/widgets/app_snack_bar.dart';
import '../../../../core/widgets/delete_confirmation_dialog.dart';

import '../../../../core/theme/app_theme.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/theme/app_typography.dart';
import '../bloc/card_bloc.dart';
import '../bloc/card_state.dart';
import '../bloc/column_bloc.dart';
import '../bloc/column_event.dart';
import '../bloc/column_state.dart';
import '../bloc/label_bloc.dart';
import '../../domain/entities/board_member.dart';
import '../../domain/entities/board.dart';
import '../../domain/entities/card_dependency.dart';
import '../../domain/entities/card_filter_criteria.dart';
import '../../domain/entities/board_column.dart';
import '../../domain/entities/kanban_card.dart';
import '../../domain/repositories/board_member_repository.dart';
import '../../domain/repositories/card_dependency_repository.dart';
import '../services/timeline_pdf_exporter.dart';
import 'label_management_screen.dart';
import '../widgets/filter_search_modal.dart';
import '../widgets/board_detail_header.dart';
import '../widgets/board_view_mode_bar.dart';
import '../widgets/kanban_board_canvas.dart';
import '../widgets/kanban_timeline_canvas.dart';
import '../widgets/board_members_sheet.dart';

class BoardDetailScreen extends StatelessWidget {
  final Board board;
  final BoardMemberRepository memberRepository;
  final String? currentUserId;
  final bool publicView;
  final VoidCallback? onBack;
  const BoardDetailScreen({
    super.key,
    required this.board,
    required this.memberRepository,
    this.currentUserId,
    this.publicView = false,
    this.onBack,
  });
  @override
  Widget build(BuildContext context) => _BoardDetailView(
    board: board,
    memberRepository: memberRepository,
    currentUserId: currentUserId,
    publicView: publicView,
    onBack: onBack,
  );
}

class _BoardDetailView extends StatefulWidget {
  final Board board;
  final BoardMemberRepository memberRepository;
  final String? currentUserId;
  final bool publicView;
  final VoidCallback? onBack;

  const _BoardDetailView({
    required this.board,
    required this.memberRepository,
    this.currentUserId,
    this.publicView = false,
    this.onBack,
  });

  @override
  State<_BoardDetailView> createState() => _BoardDetailViewState();
}

class _BoardDetailViewState extends State<_BoardDetailView> {
  List<BoardMember> _members = [];
  CardFilterCriteria _filterCriteria = const CardFilterCriteria();
  BoardViewMode _viewMode = BoardViewMode.kanban;
  List<CardDependency> _timelineDependencies = const [];
  bool _exportingPdf = false;
  int get _activeFilterCount => _filterCriteria.activeFilterCount;
  bool get _canWrite {
    if (widget.publicView) return false;
    final user = widget.currentUserId;
    return user == null ||
        BoardMember.canWriteBoard(
          user,
          widget.board.id,
          _members,
          ownerId: widget.board.ownerId,
        );
  }

  @override
  void initState() {
    super.initState();
    _members = widget.memberRepository.getCachedMembers(widget.board.id) ?? [];
    _loadMembers();
  }

  void _loadMembers() async {
    try {
      if (_members.isEmpty) {
        final local = await widget.memberRepository.getLocalMembers(
          widget.board.id,
        );
        if (mounted && local.isNotEmpty) {
          setState(() {
            _members = local;
          });
        }
      }
      final list = await widget.memberRepository.fetchBoardMembers(
        widget.board.id,
      );
      if (mounted) {
        setState(() {
          _members = list;
        });
      }
    } catch (_) {}
  }

  Future<void> _showAddColumnDialog(BuildContext context) async {
    await showDialog(
      context: context,
      builder: (_) => _AddColumnDialog(
        onSubmitted: (title) {
          if (!_canWrite) return;
          final state = context.read<ColumnBloc>().state;
          if (state is ColumnFailureState && state.accessDenied) return;
          context.read<ColumnBloc>().add(
            ColumnCreateSubmitted(boardId: widget.board.id, title: title),
          );
        },
      ),
    );
  }

  void _showDeleteColumnConfirmDialog(
    BuildContext context,
    BoardColumn column,
  ) {
    showDialog(
      context: context,
      builder: (dialogContext) => DeleteConfirmationDialog(
        title: 'Xác nhận xóa cột',
        confirmLabel: 'Xóa cột',
        message: [
          const TextSpan(text: 'Bạn có chắc chắn muốn xóa cột '),
          deleteObjectName(dialogContext, column.title),
          const TextSpan(
            text: ' không? Xóa cột sẽ xóa vĩnh viễn toàn bộ thẻ trong cột.',
          ),
        ],
        onConfirm: () {
          if (!_canWrite) return;
          context.read<ColumnBloc>().add(
            ColumnDeleteSubmitted(
              columnId: column.id,
              boardId: widget.board.id,
            ),
          );
          Navigator.pop(dialogContext);
        },
      ),
    );
  }

  void _setColumnArchived(BoardColumn column, bool isArchived) {
    if (!_canWrite || !mounted) return;
    final bloc = context.read<ColumnBloc>();
    if (bloc.state is ColumnLoaded) {
      bloc.add(ColumnArchiveSubmitted(column.id, isArchived));
    }
  }

  Future<void> _showArchivedColumns(List<BoardColumn> columns) async {
    final selected = await showModalBottomSheet<BoardColumn>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Text('Cột đã lưu trữ', style: AppTypography.h3),
            ),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: columns.length,
                itemBuilder: (context, index) {
                  final column = columns[index];
                  return ListTile(
                    title: Text(column.title),
                    trailing: TextButton(
                      onPressed: () => Navigator.pop(sheetContext, column),
                      child: const Text('Mở lại cột'),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
    if (mounted && selected != null) {
      _setColumnArchived(selected, false);
    }
  }

  void _showMembersModal(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => BoardMembersSheet(
        currentUserId: widget.currentUserId,
        board: widget.board,
        memberRepository: widget.memberRepository,
      ),
    ).then((_) {
      _loadMembers();
    });
  }

  Future<void> _showFilterSheet(BuildContext context) async {
    final result = await FilterSearchModal.show(
      context: context,
      initialCriteria: _filterCriteria,
      members: _members,
    );
    if (result != null && mounted) {
      setState(() {
        _filterCriteria = result;
      });
    }
  }

  Color _parseHex(String hex) {
    try {
      return Color(int.parse(hex.replaceFirst('#', '0xFF')));
    } catch (_) {
      return Theme.of(context).colorScheme.primary;
    }
  }

  ({Color headerColor, Color bodyTopColor, Color bodyBottomColor})
  _computeBoardThemeColors(Color baseColor) {
    final hsl = HSLColor.fromColor(baseColor);

    final headerColor = hsl
        .withLightness((hsl.lightness * 0.54).clamp(0.20, 0.35))
        .withSaturation((hsl.saturation * 0.98).clamp(0.0, 1.0))
        .toColor();

    final bodyTopColor = hsl
        .withLightness((hsl.lightness * 0.85).clamp(0.38, 0.55))
        .withSaturation((hsl.saturation * 1.05).clamp(0.0, 1.0))
        .toColor();

    final bodyBottomColor = hsl
        .withLightness((hsl.lightness * 1.15).clamp(0.50, 0.72))
        .withHue((hsl.hue + 12) % 360)
        .withSaturation((hsl.saturation * 0.95).clamp(0.0, 1.0))
        .toColor();

    return (
      headerColor: headerColor,
      bodyTopColor: bodyTopColor,
      bodyBottomColor: bodyBottomColor,
    );
  }

  void _showLabels() {
    final labelBloc = context.read<LabelBloc>();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => BlocProvider.value(
          value: labelBloc,
          child: LabelManagementScreen(boardId: widget.board.id),
        ),
      ),
    );
  }

  Future<void> _handleExportTimelinePdf() async {
    if (_exportingPdf) return;
    final colState = context.read<ColumnBloc>().state;
    final cardState = context.read<CardBloc>().state;
    final columns = colState is ColumnLoaded
        ? colState.activeColumns
        : const <BoardColumn>[];
    final cards = cardState is CardLoaded
        ? cardState.cards.where(_filterCriteria.matches).toList()
        : const <KanbanCard>[];

    String? exportedBy;
    final currentUserId = widget.currentUserId;
    if (currentUserId != null) {
      for (final member in _members) {
        if (member.userId == currentUserId && member.name.trim().isNotEmpty) {
          exportedBy = member.name.trim();
          break;
        }
      }
    }

    setState(() => _exportingPdf = true);
    try {
      final result = await TimelinePdfExporter.exportAndSave(
        board: widget.board,
        columns: columns,
        cards: cards,
        dependencies: _timelineDependencies,
        members: _members,
        exportedBy: exportedBy,
      );
      if (result.savedUri != null && mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              duration: const Duration(seconds: 4),
              content: Text('Đã lưu báo cáo PDF: ${result.fileName}'),
              action: SnackBarAction(
                label: 'Chia sẻ',
                onPressed: () {
                  unawaited(
                    TimelinePdfExporter.shareBytes(
                      result.bytes,
                      result.fileName,
                    ),
                  );
                },
              ),
            ),
          );
      }
    } catch (_) {
      if (mounted) {
        showAppSnackBar(
          context,
          'Không thể xuất báo cáo tiến độ PDF. Vui lòng thử lại.',
        );
      }
    } finally {
      if (mounted) setState(() => _exportingPdf = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final boardThemeColor = _parseHex(widget.board.backgroundColor);
    final themeColors = _computeBoardThemeColors(boardThemeColor);

    return BlocBuilder<ColumnBloc, ColumnState>(
      builder: (context, state) {
        final unavailable = state is ColumnFailureState && state.accessDenied;
        final archived = state is ColumnLoaded && _canWrite
            ? state.archivedColumns.toList()
            : const <BoardColumn>[];
        return Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [themeColors.bodyTopColor, themeColors.bodyBottomColor],
            ),
          ),
          child: Scaffold(
            backgroundColor: Colors.transparent,
            appBar: BoardDetailHeader(
              onBack: widget.onBack,
              title: widget.board.title,
              headerColor: themeColors.headerColor,
              members: _members,
              activeFilterCount: _activeFilterCount,
              onMembers: unavailable ? null : () => _showMembersModal(context),
              onLabels: unavailable || !_canWrite ? null : _showLabels,
              showInvite: _canWrite,
              onFilter: unavailable ? null : () => _showFilterSheet(context),
              onArchivedColumns: archived.isEmpty
                  ? null
                  : () => _showArchivedColumns(archived),
            ),
            body: unavailable
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        state.message,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppTheme.onColor(
                            Color.lerp(
                              themeColors.bodyTopColor,
                              themeColors.bodyBottomColor,
                              .5,
                            )!,
                          ),
                        ),
                      ),
                    ),
                  )
                : Column(
                    children: [
                      BoardViewModeBar(
                        mode: _viewMode,
                        exportingPdf: _exportingPdf,
                        headerColor: themeColors.headerColor,
                        onModeChanged: (next) {
                          setState(() => _viewMode = next);
                        },
                        onExportPdf: _viewMode == BoardViewMode.timeline
                            ? _handleExportTimelinePdf
                            : null,
                      ),
                      Expanded(
                        child: _viewMode == BoardViewMode.kanban
                            ? KanbanBoardCanvas(
                                board: widget.board,
                                members: _members,
                                readOnly: !_canWrite,
                                filterCriteria: _filterCriteria,
                                onCreateColumn: () =>
                                    _showAddColumnDialog(context),
                                onDeleteColumn: (column) =>
                                    _showDeleteColumnConfirmDialog(
                                      context,
                                      column,
                                    ),
                                onArchiveColumn: (column) =>
                                    _setColumnArchived(column, true),
                              )
                            : KanbanTimelineCanvas(
                                board: widget.board,
                                members: _members,
                                filterCriteria: _filterCriteria,
                                readOnly: !_canWrite,
                                dependencyRepository: context
                                    .read<CardDependencyRepository?>(),
                                onDependenciesLoaded: (deps) {
                                  _timelineDependencies = deps;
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
}

class _AddColumnDialog extends StatefulWidget {
  final ValueChanged<String> onSubmitted;

  const _AddColumnDialog({required this.onSubmitted});

  @override
  State<_AddColumnDialog> createState() => _AddColumnDialogState();
}

class _AddColumnDialogState extends State<_AddColumnDialog> {
  late final TextEditingController _titleController;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController();
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text('Thêm cột mới', style: AppTypography.h3),
      content: TextField(
        controller: _titleController,
        autofocus: true,
        style: AppTypography.bodyMedium,
        decoration: InputDecoration(
          filled: true,
          fillColor: Theme.of(context).colorScheme.surfaceContainerHigh,
          hintText: 'Ví dụ: Cần làm / Đang duyệt',
          hintStyle: AppTypography.bodyMedium.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 12,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(
              color: Theme.of(context).colorScheme.primary,
              width: 1.5,
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(
            'Hủy',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        ElevatedButton(
          onPressed: () {
            final title = _titleController.text.trim();
            if (title.isNotEmpty) {
              widget.onSubmitted(title);
              Navigator.pop(context);
            }
          },
          child: const Text('Thêm cột'),
        ),
      ],
    );
  }
}

import '../widgets/label_form_dialog.dart';
import '../widgets/label_list_content.dart';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/widgets/app_snack_bar.dart';

import '../bloc/label_bloc.dart';
import '../bloc/label_event.dart';
import '../bloc/label_state.dart';
import '../../domain/entities/kanban_card.dart';
import '../../domain/entities/board_label.dart';

// Màn hình quản lý và gán nhãn phân loại toàn màn hình
class LabelManagementScreen extends StatefulWidget {
  final String boardId;
  final KanbanCard? card;
  final ValueChanged<List<BoardLabel>>? onCardLabelsChanged;

  const LabelManagementScreen({
    super.key,
    required this.boardId,
    this.card,
    this.onCardLabelsChanged,
  });

  @override
  State<LabelManagementScreen> createState() => _LabelManagementScreenState();
}

class _LabelManagementScreenState extends State<LabelManagementScreen> {
  final TextEditingController _searchController = TextEditingController();
  late LabelBloc _labelBloc;
  late List<BoardLabel> _assignedLabels;

  @override
  void initState() {
    super.initState();
    _labelBloc = context.read<LabelBloc>();
    _assignedLabels = List.from(widget.card?.labels ?? const <BoardLabel>[]);
    // Tải danh sách nhãn cấp bảng (luôn tự động kiểm tra và khởi tạo 6 màu mặc định)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _labelBloc.add(LabelsRequested(boardId: widget.boardId));
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool _isLabelAssigned(String labelId) {
    return _assignedLabels.any((l) => l.id == labelId);
  }

  void _toggleLabelAssignment(BoardLabel label) {
    if (widget.card == null) return;

    final isAssigned = _isLabelAssigned(label.id);
    final cardId = widget.card!.id;

    setState(() {
      if (isAssigned) {
        _assignedLabels.removeWhere((l) => l.id == label.id);
      } else {
        _assignedLabels.add(label);
      }
    });

    // Cập nhật tức thì sang Chi tiết Thẻ
    widget.onCardLabelsChanged?.call(List.from(_assignedLabels));

    // Đồng bộ lên Supabase ngầm qua LabelBloc
    if (isAssigned) {
      _labelBloc.add(LabelRemoveSubmitted(cardId: cardId, labelId: label.id));
    } else {
      _labelBloc.add(
        LabelAssignSubmitted(cardId: cardId, labelId: label.id, label: label),
      );
    }
  }

  void _showLabelFormDialog({BoardLabel? labelToEdit}) {
    final state = _labelBloc.state;
    final labels = state is LabelLoaded
        ? state.labels
        : state is LabelFailureState
        ? state.previousLabels
        : <BoardLabel>[];
    showDialog(
      context: context,
      builder: (_) => LabelFormDialog(
        labels: labels,
        initialName: _searchController.text.trim(),
        labelToEdit: labelToEdit,
        onSave: (name, colorHex) {
          if (labelToEdit == null) {
            _labelBloc.add(
              LabelCreateSubmitted(
                boardId: widget.boardId,
                name: name,
                colorHex: colorHex,
              ),
            );
            return;
          }
          _labelBloc.add(
            LabelUpdateSubmitted(
              boardId: widget.boardId,
              labelId: labelToEdit.id,
              name: name,
              colorHex: colorHex,
            ),
          );
          setState(() {
            final index = _assignedLabels.indexWhere(
              (label) => label.id == labelToEdit.id,
            );
            if (index != -1) {
              _assignedLabels[index] = labelToEdit.copyWith(
                name: name,
                colorHex: colorHex,
              );
            }
          });
          widget.onCardLabelsChanged?.call(List.from(_assignedLabels));
        },
        onDelete: labelToEdit == null
            ? null
            : () {
                _labelBloc.add(
                  LabelDeleteSubmitted(
                    boardId: widget.boardId,
                    labelId: labelToEdit.id,
                  ),
                );
                setState(() {
                  _assignedLabels.removeWhere(
                    (label) => label.id == labelToEdit.id,
                  );
                });
                widget.onCardLabelsChanged?.call(List.from(_assignedLabels));
              },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final query = _searchController.text.trim().toLowerCase();
    final isDesktop = MediaQuery.of(context).size.width > 600;

    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, result) {
        widget.onCardLabelsChanged?.call(List.from(_assignedLabels));
      },
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
          backgroundColor: Theme.of(context).colorScheme.surface,
          elevation: 0,
          scrolledUnderElevation: 0,
          centerTitle: false,
          leading: IconButton(
            icon: Icon(
              Icons.arrow_back_ios_new,
              size: 18,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            tooltip: 'Quay lại',
            onPressed: () => Navigator.of(context).pop(_assignedLabels),
          ),
          title: Text(
            widget.card != null
                ? 'Nhãn phân loại thẻ'
                : 'Quản lý nhãn của bảng',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          actions: [
            // Icon + ở góc phải Header mở popup tạo nhãn như code cũ
            IconButton(
              icon: Icon(
                Icons.add,
                size: 22,
                color: Theme.of(context).colorScheme.onSurface,
              ),
              tooltip: 'Tạo nhãn mới',
              splashRadius: 20,
              onPressed: () => _showLabelFormDialog(),
            ),
            const SizedBox(width: 8),
          ],
          bottom: PreferredSize(
            preferredSize: Size.fromHeight(1),
            child: Divider(
              color: Theme.of(context).colorScheme.outlineVariant,
              height: 1,
              thickness: 1,
            ),
          ),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: isDesktop ? 680 : double.infinity,
              ),
              child: BlocConsumer<LabelBloc, LabelState>(
                listener: (context, state) {
                  if (state is LabelFailureState &&
                      state.previousLabels.isNotEmpty) {
                    showAppSnackBar(context, state.message);
                  }
                },
                builder: (context, state) => LabelListContent(
                  state: state,
                  query: query,
                  isCard: widget.card != null,
                  assignedIds: _assignedLabels
                      .map((label) => label.id)
                      .toList(),
                  searchController: _searchController,
                  onSearchChanged: (_) => setState(() {}),
                  onToggle: _toggleLabelAssignment,
                  onEdit: (label) => _showLabelFormDialog(labelToEdit: label),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

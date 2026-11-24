import 'filter_due_date_section.dart';
import 'filter_assignees_section.dart';
import 'filter_completion_section.dart';
import 'filter_keyword_section.dart';
import 'filter_modal_frame.dart';
import 'filter_assignee_picker.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../bloc/label_bloc.dart';
import '../bloc/label_state.dart';
import '../../domain/entities/board_label.dart';
import '../../domain/entities/board_member.dart';
import '../../domain/entities/card_filter_criteria.dart';

// Modal lọc và tìm kiếm thẻ công việc trên bảng Kanban giao diện Light Mode
class FilterSearchModal extends StatefulWidget {
  final CardFilterCriteria initialCriteria;
  final List<BoardMember> members;
  final LabelBloc? labelBloc;
  final void Function(CardFilterCriteria criteria)? onApply;

  const FilterSearchModal({
    super.key,
    required this.initialCriteria,
    required this.members,
    this.labelBloc,
    this.onApply,
  });

  // Phương thức tiện ích hiển thị modal từ dưới lên
  static Future<CardFilterCriteria?> show({
    required BuildContext context,
    required CardFilterCriteria initialCriteria,
    required List<BoardMember> members,
    void Function(CardFilterCriteria criteria)? onApply,
  }) {
    final labelBloc = context.read<LabelBloc?>();
    return showModalBottomSheet<CardFilterCriteria>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => FilterSearchModal(
        initialCriteria: initialCriteria,
        members: members,
        labelBloc: labelBloc,
        onApply: onApply,
      ),
    );
  }

  @override
  State<FilterSearchModal> createState() => _FilterSearchModalState();
}

class _FilterSearchModalState extends State<FilterSearchModal> {
  late final TextEditingController _searchController;
  Timer? _debounceTimer;

  late String _searchQuery;
  late Set<String> _selectedCompletionStatuses;
  late Set<String> _selectedAssignees;
  late Set<String> _selectedLabels;
  late String _selectedDueDate;

  @override
  void initState() {
    super.initState();
    _searchQuery = widget.initialCriteria.searchQuery;
    _searchController = TextEditingController(text: _searchQuery);
    _selectedCompletionStatuses = Set<String>.from(
      widget.initialCriteria.completionStatuses,
    );
    _selectedAssignees = Set<String>.from(widget.initialCriteria.assigneeIds);
    _selectedLabels = Set<String>.from(widget.initialCriteria.labelIds);
    _selectedDueDate = widget.initialCriteria.dueDate.toLowerCase();
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  // Xử lý debounce 300ms khi gõ từ khóa tìm kiếm
  void _onSearchChanged(String value) {
    setState(() {});
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 300), () {
      if (mounted) {
        setState(() {
          _searchQuery = value;
        });
      }
    });
  }

  // Xóa trắng nội dung ô tìm kiếm
  void _clearSearch() {
    _debounceTimer?.cancel();
    _searchController.clear();
    setState(() {
      _searchQuery = '';
    });
  }

  // Bật tắt chọn trạng thái hoàn thành công việc
  void _toggleCompletionStatus(String code) {
    setState(() {
      if (_selectedCompletionStatuses.contains(code)) {
        _selectedCompletionStatuses.remove(code);
      } else {
        _selectedCompletionStatuses.add(code);
      }
    });
  }

  // Bật tắt chọn người phụ trách trực tiếp
  void _toggleAssignee(String userId) {
    setState(() {
      if (_selectedAssignees.contains(userId)) {
        _selectedAssignees.remove(userId);
      } else {
        _selectedAssignees.add(userId);
      }
    });
  }

  // Chọn hạn chót công việc
  void _selectDueDate(String due) {
    setState(() {
      _selectedDueDate = due;
    });
  }

  // Đặt lại toàn bộ bộ lọc về trạng thái mặc định
  void _handleReset() {
    _debounceTimer?.cancel();
    _searchController.clear();
    setState(() {
      _searchQuery = '';
      _selectedCompletionStatuses.clear();
      _selectedAssignees.clear();
      _selectedLabels.clear();
      _selectedDueDate = 'all';
    });
  }

  // Áp dụng bộ lọc và đóng modal
  void _handleApply() {
    final finalQuery = _searchController.text.trim();
    final criteria = CardFilterCriteria(
      searchQuery: finalQuery,
      completionStatuses: Set<String>.from(_selectedCompletionStatuses),
      assigneeIds: Set<String>.from(_selectedAssignees),
      labelIds: Set<String>.from(_selectedLabels),
      dueDate: _selectedDueDate,
    );

    if (widget.onApply != null) {
      widget.onApply!(criteria);
    }
    Navigator.of(context).pop(criteria);
  }

  // Tính số lượng tiêu chí đang hoạt động
  int get _activeFilterCount {
    int count = 0;
    if (_searchController.text.trim().isNotEmpty) count++;
    count += _selectedCompletionStatuses.length;
    count += _selectedAssignees.length;
    count += _selectedLabels.length;
    if (_selectedDueDate != 'all') count++;
    return count;
  }

  // Mở Bottom Sheet danh sách chọn nhiều người phụ trách
  void _openAssigneePicker() {
    showModalBottomSheet<Set<String>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => FilterAssigneePicker(
        allMembers: widget.members,
        initialSelectedIds: _selectedAssignees,
      ),
    ).then((result) {
      if (result != null && mounted) {
        setState(() {
          _selectedAssignees = result;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) => FilterModalFrame(
    activeFilterCount: _activeFilterCount,
    onClose: () => Navigator.of(context).pop(),
    onReset: _handleReset,
    onApply: _handleApply,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilterKeywordSection(
          controller: _searchController,
          onChanged: _onSearchChanged,
          onClear: _clearSearch,
        ),
        const SizedBox(height: 20),
        FilterCompletionSection(
          selectedStatuses: _selectedCompletionStatuses,
          onToggle: _toggleCompletionStatus,
        ),
        const SizedBox(height: 20),
        FilterAssigneesSection(
          members: widget.members,
          selectedIds: _selectedAssignees,
          onOpen: _openAssigneePicker,
          onRemove: _toggleAssignee,
        ),
        if (widget.labelBloc case final bloc?) ...[
          const SizedBox(height: 20),
          BlocBuilder<LabelBloc, LabelState>(
            bloc: bloc,
            builder: (context, state) => _LabelFilterSection(
              state: state,
              selectedIds: _selectedLabels,
              onSelected: (id, selected) => setState(() {
                if (selected) {
                  _selectedLabels.add(id);
                } else {
                  _selectedLabels.remove(id);
                }
              }),
            ),
          ),
        ],
        const SizedBox(height: 20),
        FilterDueDateSection(
          selectedDueDate: _selectedDueDate,
          onSelect: _selectDueDate,
        ),
      ],
    ),
  );
}

class _LabelFilterSection extends StatelessWidget {
  const _LabelFilterSection({
    required this.state,
    required this.selectedIds,
    required this.onSelected,
  });

  final LabelState state;
  final Set<String> selectedIds;
  final void Function(String id, bool selected) onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final labels = switch (state) {
      LabelLoaded(:final labels) => labels,
      LabelFailureState(:final previousLabels) => previousLabels,
      _ => const <BoardLabel>[],
    };
    final missing = selectedIds.difference({
      for (final label in labels) label.id,
    });
    final options = [
      ...labels,
      for (final id in missing)
        BoardLabel(
          id: id,
          boardId: '',
          name: 'Nhãn không có trong danh sách',
          colorHex: '',
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'THEO NHÃN PHÂN LOẠI',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: colors.onSurfaceVariant,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 8),
        if (options.isEmpty)
          Text(switch (state) {
            LabelLoaded() => 'Bảng chưa có nhãn.',
            LabelFailureState() => 'Chưa tải được nhãn.',
            _ => 'Đang tải nhãn…',
          }, style: TextStyle(color: colors.onSurfaceVariant))
        else
          SizedBox(
            height: 52,
            child: ListView.separated(
              primary: false,
              scrollDirection: Axis.horizontal,
              itemCount: options.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final label = options[index];
                final rgb = int.tryParse(
                  label.colorHex.replaceFirst('#', ''),
                  radix: 16,
                );
                return FilterChip(
                  key: ValueKey(label.id),
                  avatar: CircleAvatar(
                    backgroundColor: rgb == null
                        ? colors.outline
                        : Color(0xFF000000 | rgb),
                    radius: 6,
                  ),
                  label: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 180),
                    child: Text(
                      label.name.trim().isEmpty ? 'Nhãn không tên' : label.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  selected: selectedIds.contains(label.id),
                  onSelected: (selected) => onSelected(label.id, selected),
                );
              },
            ),
          ),
      ],
    );
  }
}

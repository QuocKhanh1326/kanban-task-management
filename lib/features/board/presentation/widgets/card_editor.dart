import 'card_assignee_picker.dart';
import 'card_labels_section.dart';
import 'card_assignees_section.dart';
import 'card_title_section.dart';
import 'card_description_section.dart';
import 'card_checklists_section.dart';
import '../../domain/entities/card_assignee.dart';
import 'card_dates_section.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/services/uuid_service.dart';
import '../../../../core/widgets/app_snack_bar.dart';
import '../../../../core/widgets/short_slide_route.dart';
import '../../../../core/widgets/delete_confirmation_dialog.dart';
import '../bloc/label_bloc.dart';
import '../../domain/entities/board_member.dart';
import '../../domain/entities/kanban_card.dart';
import '../../domain/entities/board_label.dart';
import '../../domain/entities/card_subtask.dart';
import '../screens/label_management_screen.dart';

class CardEditor extends StatefulWidget {
  final KanbanCard card;
  final List<BoardMember> members;
  final bool enabled;
  final bool asSliver;
  final ValueChanged<KanbanCard> onChanged;
  final ValueChanged<bool> onDescriptionEditingChanged;
  final VoidCallback onActivityChanged;
  const CardEditor({
    super.key,
    required this.card,
    required this.members,
    required this.onChanged,
    required this.onDescriptionEditingChanged,
    required this.onActivityChanged,
    this.enabled = true,
    this.asSliver = false,
  });
  @override
  State<CardEditor> createState() => CardEditorState();
}

class CardEditorState extends State<CardEditor> {
  late KanbanCard _currentCard;
  late TextEditingController _titleController, _descriptionController;
  late FocusNode _titleFocusNode, _descriptionFocusNode;
  late List<CardSubtask> _subtasks;
  late List<CardAssignee> _assignees;
  bool _isEditingDescription = false, _isConfirmingDescription = false;
  void saveTitle() => _saveTitleIfChanged();
  void confirmDescription() => _confirmDescriptionEdit();
  void cancelDescription() => _cancelDescriptionEdit();
  void beginDescriptionConfirmation() {
    _isConfirmingDescription = true;
  }

  @override
  void initState() {
    super.initState();
    _currentCard = widget.card;
    _titleController = TextEditingController(text: widget.card.title);
    _descriptionController = TextEditingController(
      text: widget.card.description ?? '',
    );
    _subtasks = List.from(widget.card.subtasks);
    _assignees = List.from(widget.card.assignees);
    _titleFocusNode = FocusNode()..addListener(_handleTitleFocusChange);
    _descriptionFocusNode = FocusNode()
      ..addListener(_handleDescriptionFocusChange);
  }

  @override
  void didUpdateWidget(covariant CardEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    final titleDirty =
        widget.enabled && _titleController.text != oldWidget.card.title;
    final descriptionDirty =
        widget.enabled &&
        _descriptionController.text != (oldWidget.card.description ?? '');
    if (!titleDirty && _titleController.text != widget.card.title) {
      _titleController.text = widget.card.title;
    }
    final description = widget.card.description ?? '';
    if (!descriptionDirty && _descriptionController.text != description) {
      _descriptionController.text = description;
    }
    _currentCard = widget.card;
    _subtasks = List.from(widget.card.subtasks);
    _assignees = List.from(widget.card.assignees);
  }

  @override
  void dispose() {
    _titleFocusNode.removeListener(_handleTitleFocusChange);
    _descriptionFocusNode.removeListener(_handleDescriptionFocusChange);
    _titleFocusNode.dispose();
    _descriptionFocusNode.dispose();
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  void _notifyCardChanged(KanbanCard card) {
    if (mounted && widget.enabled) widget.onChanged(card);
  }

  void _applyCard(KanbanCard card) {
    setState(() {
      _currentCard = card;
    });
    _notifyCardChanged(card);
  }

  void _scheduleActivityLogSync() => widget.onActivityChanged();
  void _handleTitleFocusChange() {
    if (!_titleFocusNode.hasFocus) {
      _saveTitleIfChanged();
    }
  }

  void _handleDescriptionFocusChange() {
    if (_descriptionFocusNode.hasFocus) {
      if (!_isEditingDescription && mounted) {
        setState(() {
          _isEditingDescription = true;
          widget.onDescriptionEditingChanged(true);
        });
      }
    } else {
      if (_isConfirmingDescription) {
        _isConfirmingDescription = false;
        _saveDescriptionIfChanged();
      } else {
        _descriptionController.text = _currentCard.description ?? '';
      }
      if (_isEditingDescription && mounted) {
        setState(() {
          _isEditingDescription = false;
          widget.onDescriptionEditingChanged(false);
        });
      }
    }
  }

  void _confirmDescriptionEdit() {
    _isConfirmingDescription = false;
    _saveDescriptionIfChanged();
    _descriptionFocusNode.unfocus();
    if (_isEditingDescription && mounted) {
      setState(() {
        _isEditingDescription = false;
        widget.onDescriptionEditingChanged(false);
      });
    }
  }

  void _startDescriptionEdit() {
    if (!widget.enabled || _isEditingDescription) return;
    setState(() => _isEditingDescription = true);
    widget.onDescriptionEditingChanged(true);
    _descriptionFocusNode.requestFocus();
  }

  void _cancelDescriptionEdit() {
    _isConfirmingDescription = false;
    _descriptionController.text = _currentCard.description ?? '';
    _descriptionFocusNode.unfocus();
    if (_isEditingDescription && mounted) {
      setState(() {
        _isEditingDescription = false;
        widget.onDescriptionEditingChanged(false);
      });
    }
  }

  void _saveTitleIfChanged() {
    if (!widget.enabled) return;
    final newTitle = _titleController.text.trim();
    if (newTitle.isNotEmpty && newTitle != _currentCard.title) {
      final updated = _currentCard.copyWith(title: newTitle);
      _applyCard(updated);
      _scheduleActivityLogSync();
    } else if (newTitle.isEmpty) {
      _titleController.text = _currentCard.title;
    }
  }

  void _saveDescriptionIfChanged() {
    if (!widget.enabled) return;
    final newDesc = _descriptionController.text.trim();
    final currentDesc = _currentCard.description ?? '';
    if (newDesc != currentDesc) {
      final updated = _currentCard.copyWith(
        description: newDesc.isEmpty ? null : newDesc,
        clearDescription: newDesc.isEmpty,
      );
      _applyCard(updated);
      _scheduleActivityLogSync();
    }
  }

  void _toggleCompletion() {
    final newCompleted = !_currentCard.isCompleted;
    final updated = _currentCard.copyWith(isCompleted: newCompleted);
    _applyCard(updated);

    _scheduleActivityLogSync();
  }

  DateTime _dateDay(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  Future<void> _pickStartDate() async {
    final now = DateTime.now();
    final initialDate = _currentCard.startDate ?? _currentCard.dueDate ?? now;
    final selectedDate = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 10),
    );
    if (selectedDate == null) return;
    if (_currentCard.dueDate != null &&
        _dateDay(selectedDate).isAfter(_dateDay(_currentCard.dueDate!))) {
      if (mounted) {
        showAppSnackBar(context, 'Ngày bắt đầu không được sau hạn chót.');
      }
      return;
    }
    final updated = _currentCard.copyWith(startDate: selectedDate);
    _applyCard(updated);
    _scheduleActivityLogSync();
  }

  void _clearStartDate() {
    final updated = _currentCard.copyWith(clearStartDate: true);
    _applyCard(updated);
    _scheduleActivityLogSync();
  }

  Future<void> _pickDueDate() async {
    final now = DateTime.now();
    final initialDate = _currentCard.dueDate ?? _currentCard.startDate ?? now;
    final selectedDate = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 10),
    );
    if (selectedDate == null) return;
    if (_currentCard.startDate != null &&
        _dateDay(selectedDate).isBefore(_dateDay(_currentCard.startDate!))) {
      if (mounted) {
        showAppSnackBar(context, 'Hạn chót không được trước ngày bắt đầu.');
      }
      return;
    }
    final updated = _currentCard.copyWith(dueDate: selectedDate);
    _applyCard(updated);
    _scheduleActivityLogSync();
  }

  void _clearDueDate() {
    final updated = _currentCard.copyWith(clearDueDate: true);
    _applyCard(updated);
    _scheduleActivityLogSync();
  }

  void _syncCardSubtasksCount() {
    final completedCount = _subtasks.where((s) => s.isCompleted).length;
    final totalCount = _subtasks.length;
    final updated = _currentCard.copyWith(
      subtasks: List.from(_subtasks),
      subtasksCount: totalCount,
      completedSubtasksCount: completedCount,
    );
    _applyCard(updated);
  }

  Future<void> _addChecklist() async {
    String title = '';
    final form = GlobalKey<FormState>();
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Thêm danh sách công việc'),
        content: Form(
          key: form,
          child: TextFormField(
            initialValue: title,
            autofocus: true,
            maxLength: 80,
            decoration: const InputDecoration(labelText: 'Tên danh sách'),
            onChanged: (value) => title = value.trim(),
            validator: (_) =>
                title.isEmpty ? 'Vui lòng nhập tên danh sách.' : null,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState?.validate() == true) {
                Navigator.pop(context, title);
              }
            },
            child: const Text('Tạo danh sách'),
          ),
        ],
      ),
    );
    if (result == null || !mounted || !widget.enabled) return;
    final id = UuidService.generate();
    _applyCard(
      _currentCard.copyWith(
        checklists: [..._currentCard.checklists, (id: id, title: result)],
      ),
    );
  }

  void _renameChecklist(String? id, String name) {
    final title = name.trim();
    if (!widget.enabled || title.isEmpty || title.length > 80) return;
    if (id == null) {
      if (!_subtasks.any((task) => task.checklistId == null)) return;
      final newId = UuidService.generate();
      _subtasks = [
        for (final task in _subtasks)
          task.checklistId == null ? task.copyWith(checklistId: newId) : task,
      ];
      _applyCard(
        _currentCard.copyWith(
          checklists: [(id: newId, title: title), ..._currentCard.checklists],
          subtasks: List.of(_subtasks),
        ),
      );
      return;
    }
    if (!_currentCard.checklists.any((item) => item.id == id)) {
      return;
    }
    _applyCard(
      _currentCard.copyWith(
        checklists: [
          for (final item in _currentCard.checklists)
            item.id == id ? (id: item.id, title: title) : item,
        ],
      ),
    );
  }

  Future<void> _deleteChecklist(String? id, String title) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => DeleteConfirmationDialog(
        title: 'Xóa danh sách công việc?',
        confirmLabel: 'Xóa danh sách',
        message: [
          const TextSpan(text: 'Danh sách '),
          deleteObjectName(context, title),
          const TextSpan(
            text: ' và toàn bộ công việc phụ bên trong sẽ bị xóa vĩnh viễn. Bạn có chắc chắn muốn xóa không?',
          ),
        ],
        onConfirm: () => Navigator.pop(context, true),
      ),
    );
    if (confirmed != true || !mounted || !widget.enabled) return;
    _subtasks = _subtasks.where((task) => task.checklistId != id).toList();
    _applyCard(
      _currentCard.copyWith(
        checklists: _currentCard.checklists
            .where((item) => item.id != id)
            .toList(),
        subtasks: List.of(_subtasks),
        subtasksCount: _subtasks.length,
        completedSubtasksCount: _subtasks
            .where((task) => task.isCompleted)
            .length,
      ),
    );
  }

  Future<void> _toggleSubtask(int index) async {
    if (index < 0 || index >= _subtasks.length) return;
    final subtask = _subtasks[index];
    final newCompleted = !subtask.isCompleted;

    setState(() {
      _subtasks[index] = subtask.copyWith(isCompleted: newCompleted);
    });
    _syncCardSubtasksCount();

    _scheduleActivityLogSync();
  }

  Future<void> _addSubtask(String? checklistId, String text) async {
    if (!widget.enabled || text.isEmpty) return;

    final updated = _currentCard
        .copyWith(subtasks: _subtasks)
        .appendSubtask(
          CardSubtask(
            id: UuidService.generate(),
            cardId: _currentCard.id,
            title: text,
            checklistId: checklistId,
            position: 0,
          ),
        );

    setState(() {
      _subtasks = List.from(updated.subtasks);
    });
    _syncCardSubtasksCount();

    _scheduleActivityLogSync();
  }

  Future<void> _deleteSubtask(int index) async {
    if (index < 0 || index >= _subtasks.length) return;

    setState(() {
      _subtasks.removeAt(index);
    });
    _syncCardSubtasksCount();

    _scheduleActivityLogSync();
  }

  Future<void> _showLabelPicker() async {
    LabelBloc? labelBloc;
    try {
      labelBloc = context.read<LabelBloc>();
    } catch (_) {}

    if (labelBloc == null) return;

    await Navigator.push<List<BoardLabel>>(
      context,
      shortSlideRoute<List<BoardLabel>>(
        context,
        (_) => BlocProvider.value(
          value: labelBloc!,
          child: LabelManagementScreen(
            boardId: widget.card.boardId,
            card: _currentCard,
            onCardLabelsChanged: (updatedLabels) {
              final updated = _currentCard.copyWith(labels: updatedLabels);
              _applyCard(updated);
              _scheduleActivityLogSync();
            },
          ),
        ),
      ),
    );
    _scheduleActivityLogSync();
  }

  Future<void> _assignMember(BoardMember m) async {
    if (_assignees.any((a) => a.id == m.userId)) return;

    final newAssignee = CardAssignee(
      id: m.userId,
      name: m.fullName ?? m.email ?? 'Thành viên',
      avatar: m.avatarUrl ?? '',
    );

    setState(() {
      _assignees.add(newAssignee);
      _currentCard = _currentCard.copyWith(assignees: _assignees);
    });
    _notifyCardChanged(_currentCard);

    _scheduleActivityLogSync();
  }

  Future<void> _unassignMember(String userId) async {
    if (!_assignees.any((a) => a.id == userId)) return;

    setState(() {
      _assignees.removeWhere((a) => a.id == userId);
      _currentCard = _currentCard.copyWith(assignees: _assignees);
    });
    _notifyCardChanged(_currentCard);

    _scheduleActivityLogSync();
  }

  void _showAddAssigneeModal() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (modalCtx, setModalState) => CardAssigneePicker(
          members: widget.members,
          assignedIds: _assignees.map((member) => member.id).toList(),
          onToggle: (member, isAssigned) {
            if (isAssigned) {
              _unassignMember(member.userId);
            } else {
              _assignMember(member);
            }
            setModalState(() {});
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fields = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CardTitleSection(
          readOnly: !widget.enabled,
          controller: _titleController,
          focusNode: _titleFocusNode,
          isCompleted: _currentCard.isCompleted,
          onSubmit: _saveTitleIfChanged,
          onToggleCompletion: _toggleCompletion,
        ),
        const SizedBox(height: 14),

        RepaintBoundary(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CardDatesSection(
                startDate: _currentCard.startDate,
                dueDate: _currentCard.dueDate,
                isCompleted: _currentCard.isCompleted,
                onPickStartDate: widget.enabled ? _pickStartDate : null,
                onClearStartDate: widget.enabled ? _clearStartDate : null,
                onPickDueDate: widget.enabled ? _pickDueDate : null,
                onClearDueDate: widget.enabled ? _clearDueDate : null,
              ),
              const SizedBox(height: 18),

              CardLabelsSection(
                labels: _currentCard.labels,
                onManage: widget.enabled ? _showLabelPicker : null,
              ),
              const SizedBox(height: 20),
              CardAssigneesSection(
                assignees: _assignees,
                onManage: widget.enabled ? _showAddAssigneeModal : null,
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        CardDescriptionSection(
          readOnly: !widget.enabled,
          controller: _descriptionController,
          focusNode: _descriptionFocusNode,
          isEditing: _isEditingDescription,
          onEdit: _startDescriptionEdit,
        ),
        const SizedBox(height: 24),
      ],
    );
    final checklist = CardChecklistsSection(
      readOnly: !widget.enabled,
      asSliver: widget.asSliver,
      subtasks: _subtasks,
      checklists: _currentCard.checklists,
      onAddChecklist: _addChecklist,
      onRenameChecklist: _renameChecklist,
      onDeleteChecklist: _deleteChecklist,
      onToggle: _toggleSubtask,
      onDelete: _deleteSubtask,
      onAdd: _addSubtask,
    );
    const spacing = SizedBox(height: 24);
    if (widget.asSliver) {
      return SliverMainAxisGroup(
        slivers: [
          SliverToBoxAdapter(child: fields),
          checklist,
          const SliverToBoxAdapter(child: spacing),
        ],
      );
    }
    return Column(children: [fields, checklist, spacing]);
  }
}

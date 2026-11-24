import 'package:flutter/material.dart';

import '../../domain/entities/card_subtask.dart';
import 'card_subtasks_section.dart';

class CardChecklistsSection extends StatefulWidget {
  const CardChecklistsSection({
    super.key,
    required this.subtasks,
    required this.checklists,
    required this.onToggle,
    required this.onDelete,
    required this.onAdd,
    required this.onAddChecklist,
    required this.onRenameChecklist,
    required this.onDeleteChecklist,
    this.readOnly = false,
    this.asSliver = false,
  });

  final List<CardSubtask> subtasks;
  final List<CardChecklist> checklists;
  final ValueChanged<int> onToggle, onDelete;
  final void Function(String? checklistId, String title) onAdd;
  final VoidCallback onAddChecklist;
  final void Function(String? id, String title) onRenameChecklist,
      onDeleteChecklist;
  final bool readOnly, asSliver;

  @override
  State<CardChecklistsSection> createState() => _CardChecklistsSectionState();
}

class _CardChecklistsSectionState extends State<CardChecklistsSection> {
  final _expanded = <String?>{null};
  final _controllers = <String?, TextEditingController>{};
  final _nameController = TextEditingController();
  final _nameFocus = FocusNode();
  String? _renamingId;
  bool _isRenaming = false;

  @override
  void initState() {
    super.initState();
    _nameFocus.addListener(_onNameFocusChanged);
  }

  void _onNameFocusChanged() {
    if (!_nameFocus.hasFocus) _finishRename();
  }

  void _startRename(String? id, String title) {
    _nameController.text = title;
    _nameController.selection = TextSelection.collapsed(offset: title.length);
    setState(() {
      _renamingId = id;
      _isRenaming = true;
    });
    _nameFocus.requestFocus();
  }

  void _finishRename() {
    final id = _renamingId;
    if (!_isRenaming || !mounted) return;
    final title = _nameController.text.trim();
    setState(() => _isRenaming = false);
    _nameFocus.unfocus();
    if (!widget.readOnly &&
        title.isNotEmpty &&
        title.length <= 80 &&
        (id == null
            ? widget.subtasks.any((task) => task.checklistId == null) &&
                  title != 'Công việc phụ'
            : widget.checklists.any(
                (list) => list.id == id && list.title != title,
              ))) {
      widget.onRenameChecklist(id, title);
    }
  }

  @override
  void didUpdateWidget(covariant CardChecklistsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_isRenaming &&
        (widget.readOnly ||
            (_renamingId == null
                ? !widget.subtasks.any((task) => task.checklistId == null)
                : !widget.checklists.any((list) => list.id == _renamingId)))) {
      _isRenaming = false;
      _nameFocus.unfocus();
    }
    final previous = oldWidget.checklists.map((list) => list.id).toSet();
    _expanded.addAll(
      widget.checklists
          .where((list) => !previous.contains(list.id))
          .map((list) => list.id),
    );
  }

  @override
  void dispose() {
    _nameFocus.removeListener(_onNameFocusChanged);
    _nameFocus.dispose();
    _nameController.dispose();
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final indices = <String?, List<int>>{};
    for (final (index, task) in widget.subtasks.indexed) {
      indices.putIfAbsent(task.checklistId, () => []).add(index);
    }
    final groups = <({String? id, String title})>[
      if (indices.containsKey(null)) (id: null, title: 'Công việc phụ'),
      ...widget.checklists,
    ];
    final sections = <Widget>[];
    void addBox(Widget child) => sections.add(
      widget.asSliver ? SliverToBoxAdapter(child: child) : child,
    );
    addBox(
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(
          'CÔNG VIỆC PHỤ',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            letterSpacing: .5,
            color: colors.onSurfaceVariant,
          ),
        ),
      ),
    );
    for (final group in groups) {
      final groupIndices = indices[group.id] ?? const <int>[];
      final tasks = [for (final index in groupIndices) widget.subtasks[index]];
      final completed = tasks.where((task) => task.isCompleted).length;
      final percentage = tasks.isEmpty
          ? 0
          : (completed * 100 / tasks.length).round();
      final expanded = _expanded.contains(group.id);
      addBox(
        Material(
          color: colors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            key: ValueKey('checklist-header:${group.id ?? 'default'}'),
            borderRadius: BorderRadius.circular(10),
            onTap: () => setState(() {
              if (expanded) {
                _expanded.remove(group.id);
              } else {
                _expanded.add(group.id);
              }
            }),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  children: [
                    Icon(
                      expanded ? Icons.expand_more : Icons.chevron_right,
                      size: 20,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _isRenaming && _renamingId == group.id
                          ? TextField(
                              key: ValueKey(
                                'checklist-name:${group.id ?? 'default'}',
                              ),
                              controller: _nameController,
                              focusNode: _nameFocus,
                              autofocus: true,
                              maxLength: 80,
                              textInputAction: TextInputAction.done,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                              decoration: InputDecoration(
                                isDense: true,
                                filled: false,
                                counterText: '',
                                contentPadding: const EdgeInsets.only(
                                  bottom: 4,
                                ),
                                border: UnderlineInputBorder(
                                  borderSide: BorderSide(
                                    color: colors.primary,
                                    width: 2,
                                  ),
                                ),
                                enabledBorder: UnderlineInputBorder(
                                  borderSide: BorderSide(
                                    color: colors.primary,
                                    width: 2,
                                  ),
                                ),
                                focusedBorder: UnderlineInputBorder(
                                  borderSide: BorderSide(
                                    color: colors.primary,
                                    width: 2,
                                  ),
                                ),
                              ),
                              onTapOutside: (_) => _nameFocus.unfocus(),
                              onSubmitted: (_) => _finishRename(),
                            )
                          : Text(
                              group.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '$completed/${tasks.length} · $percentage%',
                      style: TextStyle(
                        fontSize: 11,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    if (!widget.readOnly)
                      PopupMenuButton<String>(
                        tooltip: 'Tùy chọn danh sách',
                        icon: const Icon(Icons.more_horiz, size: 20),
                        onSelected: (action) {
                          if (action == 'rename') {
                            _startRename(group.id, group.title);
                          } else {
                            widget.onDeleteChecklist(group.id, group.title);
                          }
                        },
                        itemBuilder: (context) => [
                          const PopupMenuItem(
                            value: 'rename',
                            child: Text('Đổi tên danh sách'),
                          ),
                          PopupMenuItem(
                            value: 'delete',
                            child: Text(
                              'Xóa danh sách',
                              style: TextStyle(color: colors.error),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      if (expanded) {
        final controller = _controllers.putIfAbsent(
          group.id,
          TextEditingController.new,
        );
        final content = CardSubtasksSection(
          key: ValueKey('checklist-content:${group.id ?? 'default'}'),
          asSliver: widget.asSliver,
          showHeader: false,
          readOnly: widget.readOnly,
          subtasks: tasks,
          controller: controller,
          onToggle: (index) => widget.onToggle(groupIndices[index]),
          onDelete: (index) => widget.onDelete(groupIndices[index]),
          onAdd: () {
            final text = controller.text.trim();
            if (text.isEmpty) return;
            widget.onAdd(group.id, text);
            controller.clear();
          },
        );
        if (widget.asSliver) {
          sections.add(
            SliverPadding(
              padding: const EdgeInsets.only(left: 12, top: 4),
              sliver: content,
            ),
          );
        } else {
          sections.add(
            Padding(
              padding: const EdgeInsets.only(left: 12, top: 4),
              child: content,
            ),
          );
        }
      }
      addBox(const SizedBox(height: 12));
    }
    if (!widget.readOnly) {
      addBox(
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: widget.onAddChecklist,
            icon: const Icon(Icons.playlist_add_rounded, size: 18),
            label: const Text('Thêm danh sách công việc'),
          ),
        ),
      );
    }
    return widget.asSliver
        ? SliverMainAxisGroup(slivers: sections)
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: sections,
          );
  }
}

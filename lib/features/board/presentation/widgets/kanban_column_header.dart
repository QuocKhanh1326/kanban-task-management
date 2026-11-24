import 'package:flutter/material.dart';

class KanbanColumnHeader extends StatefulWidget {
  final String title;
  final int cardCount;
  final ValueChanged<String> onRename;
  final VoidCallback onCreateCard, onDelete;
  final VoidCallback? onArchive;
  final bool readOnly;
  const KanbanColumnHeader({
    super.key,
    required this.title,
    required this.cardCount,
    required this.onRename,
    required this.onCreateCard,
    required this.onDelete,
    this.onArchive,
    this.readOnly = false,
  });
  @override
  State<KanbanColumnHeader> createState() => _KanbanColumnHeaderState();
}

class _KanbanColumnHeaderState extends State<KanbanColumnHeader> {
  late TextEditingController _titleController;
  late FocusNode _focusNode;
  bool _isEditing = false;
  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.title);
    _focusNode = FocusNode();
    _focusNode.addListener(() {
      if (!_focusNode.hasFocus && _isEditing) {
        _submitTitle();
      }
    });
  }

  @override
  void didUpdateWidget(covariant KanbanColumnHeader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.title != widget.title && !_isEditing) {
      _titleController.text = widget.title;
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _submitTitle() {
    final newTitle = _titleController.text.trim();
    if (!widget.readOnly && newTitle.isNotEmpty && newTitle != widget.title) {
      widget.onRename(newTitle);
    } else {
      _titleController.text = widget.title;
    }
    if (mounted) {
      setState(() {
        _isEditing = false;
      });
    }
  }

  void _startEditing() {
    setState(() {
      _isEditing = true;
    });
    _focusNode.requestFocus();
  }

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
      border: Border(
        bottom: BorderSide(
          color: Theme.of(context).colorScheme.outlineVariant,
          width: 1,
        ),
      ),
    ),
    child: Row(
      children: [
        Expanded(
          child: Row(
            children: [
              if (_isEditing && !widget.readOnly)
                Expanded(
                  child: TextField(
                    controller: _titleController,
                    focusNode: _focusNode,
                    autofocus: true,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      filled: false,
                      contentPadding: EdgeInsets.only(bottom: 4),
                      border: UnderlineInputBorder(
                        borderSide: BorderSide(
                          color: Theme.of(context).colorScheme.primary,
                          width: 2,
                        ),
                      ),
                      enabledBorder: UnderlineInputBorder(
                        borderSide: BorderSide(
                          color: Theme.of(context).colorScheme.primary,
                          width: 2,
                        ),
                      ),
                      focusedBorder: UnderlineInputBorder(
                        borderSide: BorderSide(
                          color: Theme.of(context).colorScheme.primary,
                          width: 2,
                        ),
                      ),
                    ),
                    onSubmitted: (_) => _submitTitle(),
                  ),
                )
              else
                Flexible(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(4),
                    onTap: widget.readOnly ? null : _startEditing,
                    child: Text(
                      widget.title,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              const SizedBox(width: 8),
              // Badge đếm số lượng thẻ (nằm ngay kế bên tiêu đề cột)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Theme.of(context).colorScheme.outlineVariant,
                    width: 1,
                  ),
                ),
                child: Text(
                  '${widget.cardCount}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (!widget.readOnly) ...[
          const SizedBox(width: 4),
          // Nút Thêm nhanh thẻ (+) trên Header cột
          IconButton(
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            icon: Icon(
              Icons.add,
              size: 18,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            onPressed: () => widget.onCreateCard(),
            tooltip: 'Thêm thẻ',
          ),
          // Menu 3 chấm (⋮)
          PopupMenuButton<String>(
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            icon: Icon(
              Icons.more_vert,
              size: 18,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),

            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            onSelected: (action) {
              if (action == 'edit') {
                _startEditing();
              } else if (action == 'archive') {
                widget.onArchive?.call();
              } else if (action == 'delete') {
                widget.onDelete();
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'edit',
                child: Builder(
                  builder: (context) => Row(
                    children: [
                      Icon(
                        Icons.edit_outlined,
                        size: 16,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                      SizedBox(width: 8),
                      Text(
                        'Đổi tên cột',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurface,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (widget.onArchive != null)
                const PopupMenuItem(
                  value: 'archive',
                  child: Row(
                    children: [
                      Icon(Icons.archive_outlined, size: 16),
                      SizedBox(width: 8),
                      Text('Lưu trữ cột', style: TextStyle(fontSize: 13)),
                    ],
                  ),
                ),
              PopupMenuItem(
                value: 'delete',
                child: Builder(
                  builder: (context) => Row(
                    children: [
                      Icon(
                        Icons.delete_outline,
                        size: 16,
                        color: Theme.of(context).colorScheme.error,
                      ),
                      SizedBox(width: 8),
                      Text(
                        'Xóa cột',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    ),
  );
}

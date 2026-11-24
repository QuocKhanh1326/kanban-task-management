import 'package:flutter/material.dart';

import '../../domain/entities/assigned_task.dart';
import '../../domain/entities/board.dart';

class MyTasksControls extends StatelessWidget {
  const MyTasksControls({
    super.key,
    required this.controller,
    required this.onSearch,
    required this.category,
    required this.onCategory,
    required this.tasks,
    required this.boards,
    required this.boardId,
    required this.onBoard,
  });

  final TextEditingController controller;
  final ValueChanged<String> onSearch;
  final int category;
  final ValueChanged<int> onCategory;
  final List<AssignedTask> tasks;
  final List<Board> boards;
  final String? boardId;
  final ValueChanged<String?> onBoard;

  @override
  Widget build(BuildContext context) {
    final boards = {for (final board in this.boards) board.id: board.title};
    final boardOptions = {'': 'Tất cả bảng', ...boards};
    const categories = ['Tất cả việc', 'Chưa hoàn thành', 'Hoàn thành'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 44,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              Icon(
                Icons.search_rounded,
                size: 20,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: controller,
                  onChanged: onSearch,
                  style: TextStyle(
                    fontSize: 13,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                  decoration: const InputDecoration(
                    hintText: 'Tìm việc hoặc bảng...',
                    isDense: true,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    errorBorder: InputBorder.none,
                    focusedErrorBorder: InputBorder.none,
                    filled: false,
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ),
              if (controller.text.isNotEmpty)
                IconButton(
                  tooltip: 'Xóa tìm kiếm',
                  onPressed: () {
                    controller.clear();
                    onSearch('');
                  },
                  icon: const Icon(Icons.close_rounded, size: 16),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var index = 0; index < categories.length; index++)
                  InkWell(
                    onTap: () => onCategory(index),
                    splashFactory: NoSplash.splashFactory,
                    overlayColor: const WidgetStatePropertyAll(
                      Colors.transparent,
                    ),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 48),
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                            color: category == index
                                ? Theme.of(context).colorScheme.primary
                                : Colors.transparent,
                            width: 2.5,
                          ),
                        ),
                      ),
                      child: Row(
                        children: [
                          Text(
                            categories[index],
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: category == index
                                  ? Theme.of(context).colorScheme.primary
                                  : Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                            ),
                          ),
                          if (index == 0) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerHigh,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .outlineVariant,
                                ),
                              ),
                              child: Text(
                                '${tasks.length}',
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: SizedBox(
                width: 182,
                child: PopupMenuButton<String>(
                  tooltip: 'Lọc theo bảng',
                  position: PopupMenuPosition.under,
                  // Khung cao 28 px trong vùng bấm 48 px; menu bám đáy khung.
                  offset: const Offset(0, -10),
                  constraints: const BoxConstraints(
                    minWidth: 224,
                    maxWidth: 224,
                    maxHeight: 320,
                  ),
                  elevation: 8,
                  surfaceTintColor: Colors.transparent,
                  shadowColor: Colors.black.withValues(alpha: 0.12),
                  menuPadding: const EdgeInsets.all(8),
                  shape: RoundedRectangleBorder(
                    side: BorderSide(
                      color: Theme.of(context).colorScheme.outlineVariant,
                    ),
                    borderRadius: BorderRadius.all(Radius.circular(16)),
                  ),
                  onSelected: (value) => onBoard(value.isEmpty ? null : value),
                  itemBuilder: (_) => [
                    _BoardMenuList(
                      entries: boardOptions.entries.toList(),
                      selectedId: boardId ?? '',
                    ),
                  ],
                  child: SizedBox(
                    height: 48,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        key: const ValueKey('my-tasks-board-field'),
                        height: 28,
                        padding: const EdgeInsets.only(right: 6),
                        child: Row(
                          children: [
                            Icon(
                              Icons.layers_outlined,
                              size: 16,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                boards[boardId] ?? 'Tất cả bảng',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface,
                                ),
                              ),
                            ),
                            Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 16,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _BoardMenuList extends PopupMenuEntry<String> {
  const _BoardMenuList({required this.entries, required this.selectedId});

  final List<MapEntry<String, String>> entries;
  final String selectedId;

  @override
  double get height => (entries.length * 48.0).clamp(48.0, 304.0);

  @override
  bool represents(String? value) => false;

  @override
  State<_BoardMenuList> createState() => _BoardMenuListState();
}

class _BoardMenuListState extends State<_BoardMenuList> {
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 208,
    height: widget.height,
    child: ListView.builder(
      primary: false,
      padding: EdgeInsets.zero,
      itemExtent: 48,
      itemCount: widget.entries.length,
      itemBuilder: (context, index) {
        final entry = widget.entries[index];
        final selected = entry.key == widget.selectedId;
        return PopupMenuItem<String>(
          value: entry.key,
          height: 48,
          padding: EdgeInsets.zero,
          child: Builder(
            builder: (context) => Semantics(
              selected: selected,
              child: Container(
                height: 48,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: selected
                      ? Theme.of(context).colorScheme.primary
                            .withValues(alpha: 0.10)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        entry.value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: selected
                              ? FontWeight.w600
                              : FontWeight.w500,
                          color: selected
                              ? Theme.of(context).colorScheme.primary
                              : Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                    ),
                    if (selected) ...[
                      const SizedBox(width: 8),
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}

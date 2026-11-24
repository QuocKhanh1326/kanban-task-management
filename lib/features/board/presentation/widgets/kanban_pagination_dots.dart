import 'package:flutter/material.dart';

class KanbanPaginationDots extends StatelessWidget {
  final ScrollController scrollController;
  final int columnCount;
  final void Function(int index) onTap;

  const KanbanPaginationDots({
    super.key,
    required this.scrollController,
    required this.columnCount,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12, top: 4),
      child: ListenableBuilder(
        listenable: scrollController,
        builder: (context, _) {
          final colWidth =
              (MediaQuery.of(context).size.width * 0.85).clamp(280.0, 340.0) +
              14.0;
          final activeIndex = scrollController.hasClients
              ? (scrollController.offset / colWidth).round().clamp(
                  0,
                  columnCount - 1,
                )
              : 0;
          return Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(columnCount, (idx) {
              final isActive = activeIndex == idx;
              return GestureDetector(
                onTap: () => onTap(idx),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  height: 6,
                  width: isActive ? 24 : 6,
                  decoration: BoxDecoration(
                    color: isActive
                        ? Colors.white
                        : Colors.white.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              );
            }),
          );
        },
      ),
    );
  }
}

// Widget hiển thị cột Kanban khi đang được kéo (Feedback trong Overlay, độc lập hoàn toàn không phụ thuộc Provider)

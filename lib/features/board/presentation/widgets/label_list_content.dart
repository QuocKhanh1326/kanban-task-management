import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';

import '../../domain/entities/board_label.dart';
import '../bloc/label_state.dart';

Color parseLabelColor(String hex) {
  try {
    final buffer = StringBuffer();
    if (hex.length == 6 || hex.length == 7) buffer.write('ff');
    buffer.write(hex.replaceFirst('#', ''));
    return Color(int.parse(buffer.toString(), radix: 16));
  } catch (_) {
    return const Color(0xFF6366F1);
  }
}

class LabelListContent extends StatelessWidget {
  final LabelState state;
  final String query;
  final bool isCard;
  final List<String> assignedIds;
  final TextEditingController searchController;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<BoardLabel> onToggle, onEdit;
  const LabelListContent({
    super.key,
    required this.state,
    required this.query,
    required this.isCard,
    required this.assignedIds,
    required this.searchController,
    required this.onSearchChanged,
    required this.onToggle,
    required this.onEdit,
  });
  @override
  Widget build(BuildContext context) {
    final state = this.state;

    final allLabels = state is LabelLoaded
        ? state.labels
        : (state is LabelFailureState ? state.previousLabels : <BoardLabel>[]);

    final filteredLabels = allLabels.where((label) {
      if (query.isEmpty) return true;
      return label.name.toLowerCase().contains(query);
    }).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        TextField(
          controller: searchController,
          onChanged: onSearchChanged,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurface,
            fontSize: 13,
          ),
          decoration: InputDecoration(
            filled: true,
            fillColor: Theme.of(context).colorScheme.surface,
            hintText: 'Tìm kiếm nhãn trong bảng...',
            hintStyle: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 13,
            ),
            prefixIcon: Icon(
              Icons.search,
              size: 18,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 12,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color: Theme.of(context).colorScheme.primary,
                width: 1.5,
              ),
            ),
          ),
        ),
        const SizedBox(height: 18),

        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              isCard
                  ? 'CHẠM ĐỂ GÁN VÀO THẺ (${filteredLabels.length})'
                  : 'DANH SÁCH NHÃN TRONG BẢNG (${filteredLabels.length})',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                letterSpacing: 0.5,
              ),
            ),
            if (isCard)
              Text(
                'Đã chọn: ${assignedIds.length}',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),

        if (state is LabelFailureState && allLabels.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Semantics(
              liveRegion: true,
              child: Text(
                state.message,
                textAlign: TextAlign.center,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          )
        else if (filteredLabels.isEmpty &&
            (state is LabelLoaded || allLabels.isNotEmpty)) ...[
          Container(
            padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 16),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: Theme.of(context).colorScheme.outlineVariant,
                width: 1,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.label_off_outlined,
                  size: 36,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                const SizedBox(height: 10),
                Text(
                  query.isEmpty
                      ? 'Chưa có nhãn nào trong bảng này.\nNhấn nút "+" ở góc phải trên để tạo nhãn mới.'
                      : 'Không tìm thấy nhãn nào phù hợp với từ khóa.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ] else ...[
          ...filteredLabels.map((label) {
            final isAssigned = assignedIds.contains(label.id);
            final color = parseLabelColor(label.colorHex);

            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => onToggle(label),
                      child: Container(
                        height: 42,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isAssigned
                                ? AppTheme.onColor(color).withAlpha(200)
                                : Colors.transparent,
                            width: 1.5,
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: label.name.isNotEmpty
                                  ? Text(
                                      label.name,
                                      style: TextStyle(
                                        color: AppTheme.onColor(color),
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    )
                                  : const SizedBox.shrink(),
                            ),

                            if (isAssigned)
                              Icon(
                                Icons.check_rounded,
                                size: 20,
                                color: AppTheme.onColor(color),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),

                  IconButton(
                    icon: Icon(
                      Icons.edit_square,
                      size: 18,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    splashRadius: 20,
                    tooltip: 'Chỉnh sửa nhãn',
                    onPressed: () => onEdit(label),
                  ),
                ],
              ),
            );
          }),
        ],
      ],
    );
  }
}

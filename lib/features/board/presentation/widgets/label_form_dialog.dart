import 'package:flutter/material.dart';

import '../../../../core/widgets/delete_confirmation_dialog.dart';

import '../../../../core/theme/app_theme.dart';

import '../../domain/entities/board_label.dart';
import 'label_list_content.dart';

// Bảng màu của hộp thoại tạo và sửa nhãn.
const List<Map<String, String>> kLabelPalette = [
  {'name': 'Xanh dương', 'hex': '#2563EB'},
  {'name': 'Xanh ngọc', 'hex': '#0D9488'},
  {'name': 'Cam', 'hex': '#EA580C'},
  {'name': 'Xanh lá', 'hex': '#16A34A'},
  {'name': 'Tím', 'hex': '#7C3AED'},
  {'name': 'Vàng cam', 'hex': '#D97706'},
  {'name': 'Đỏ', 'hex': '#DC2626'},
  {'name': 'Hồng', 'hex': '#DB2777'},
  {'name': 'Chàm', 'hex': '#4F46E5'},
  {'name': 'Lục đậm', 'hex': '#047857'},
  {'name': 'Hổ phách', 'hex': '#B45309'},
  {'name': 'Xám đá', 'hex': '#475569'},
  {'name': 'Đỏ tươi', 'hex': '#EF4444'},
  {'name': 'Đỏ thẫm', 'hex': '#B91C1C'},
  {'name': 'Cam tươi', 'hex': '#F97316'},
  {'name': 'Vàng cam sáng', 'hex': '#F59E0B'},
  {'name': 'Xanh cốm', 'hex': '#84CC16'},
  {'name': 'Ngọc bích', 'hex': '#10B981'},
  {'name': 'Xanh lơ', 'hex': '#06B6D4'},
  {'name': 'Xanh biển', 'hex': '#0284C7'},
  {'name': 'Xanh chàm', 'hex': '#6366F1'},
  {'name': 'Tím lavender', 'hex': '#A855F7'},
  {'name': 'Hồng tím', 'hex': '#D946EF'},
  {'name': 'Đỏ hoa hồng', 'hex': '#E11D48'},
];

class LabelFormDialog extends StatefulWidget {
  const LabelFormDialog({
    super.key,
    required this.labels,
    required this.initialName,
    required this.onSave,
    this.labelToEdit,
    this.onDelete,
  }) : assert(labelToEdit == null || onDelete != null);

  final List<BoardLabel> labels;
  final String initialName;
  final BoardLabel? labelToEdit;
  final void Function(String name, String colorHex) onSave;
  final VoidCallback? onDelete;

  @override
  State<LabelFormDialog> createState() => _LabelFormDialogState();
}

class _LabelFormDialogState extends State<LabelFormDialog> {
  late final TextEditingController _nameController;
  late final Set<String> usedColors;
  late String selectedColorHex;
  bool _showColorError = false;
  bool get isEditing => widget.labelToEdit != null;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(
      text: widget.labelToEdit?.name ?? widget.initialName,
    );
    usedColors = widget.labels
        .where((label) => label.id != widget.labelToEdit?.id)
        .map((label) => label.colorHex.toUpperCase())
        .toSet();
    selectedColorHex =
        widget.labelToEdit?.colorHex ??
        kLabelPalette.firstWhere(
          (color) => !usedColors.contains(color['hex']!.toUpperCase()),
          orElse: () => kLabelPalette.first,
        )['hex']!;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _save() {
    if (usedColors.contains(selectedColorHex.toUpperCase())) {
      setState(() => _showColorError = true);
      return;
    }
    widget.onSave(_nameController.text.trim(), selectedColorHex);
    Navigator.pop(context);
  }

  void _confirmDeleteLabel() {
    final label = widget.labelToEdit!;
    showDialog(
      context: context,
      builder: (confirmCtx) => DeleteConfirmationDialog(
        title: 'Xóa nhãn phân loại?',
        confirmLabel: 'Xóa nhãn',
        message: [
          const TextSpan(text: 'Hành động này sẽ xóa vĩnh viễn nhãn '),
          deleteObjectName(
            confirmCtx,
            label.name.isNotEmpty ? label.name : 'này',
          ),
          const TextSpan(text: ' khỏi bảng và toàn bộ các thẻ liên quan.'),
        ],
        onConfirm: () {
          Navigator.pop(confirmCtx);
          Navigator.pop(context);
          widget.onDelete!();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: Theme.of(context).colorScheme.outlineVariant,
          width: 1,
        ),
      ),
      titlePadding: const EdgeInsets.fromLTRB(20, 16, 12, 0),
      title: Row(
        children: [
          Expanded(
            child: Text(
              isEditing ? 'Chỉnh sửa nhãn phân loại' : 'Tạo nhãn phân loại mới',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurface,
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          IconButton(
            icon: Icon(
              Icons.close,
              size: 20,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            tooltip: 'Đóng',
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'TÊN NHÃN',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _nameController,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurface,
                fontSize: 13,
              ),
              decoration: InputDecoration(
                filled: true,
                fillColor: Theme.of(context).colorScheme.surfaceContainerLow,
                hintText: 'Nhập tên nhãn...',
                hintStyle: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 12,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(
                    color: Theme.of(context).colorScheme.primary,
                    width: 1.5,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'CHỌN MÀU SẮC',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    letterSpacing: 0.5,
                  ),
                ),
                Text(
                  'Đã dùng ${usedColors.length}/${kLabelPalette.length} màu',
                  style: TextStyle(
                    fontSize: 10,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: kLabelPalette.map((item) {
                final hex = item['hex']!;
                final color = parseLabelColor(hex);
                final isSelected =
                    selectedColorHex.toUpperCase() == hex.toUpperCase();
                final isAlreadyUsed = usedColors.contains(hex.toUpperCase());

                return Tooltip(
                  message: isAlreadyUsed
                      ? 'Màu này đã có trong bảng'
                      : item['name']!,
                  child: InkWell(
                    onTap: () => setState(() {
                      _showColorError = isAlreadyUsed;
                      if (!isAlreadyUsed) selectedColorHex = hex;
                    }),
                    borderRadius: BorderRadius.circular(8),
                    child: Opacity(
                      opacity: isAlreadyUsed ? 0.35 : 1.0,
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isSelected
                                ? AppTheme.onColor(color)
                                : Colors.transparent,
                            width: isSelected ? 2.5 : 0,
                          ),
                        ),
                        child: isSelected
                            ? Icon(
                                Icons.check,
                                size: 20,
                                color: AppTheme.onColor(color),
                              )
                            : (isAlreadyUsed
                                  ? Icon(
                                      Icons.block,
                                      size: 16,
                                      color: AppTheme.onColor(color)
                                          .withValues(alpha: .70),
                                    )
                                  : null),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            if (_showColorError)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    'Màu này đã tồn tại trong bảng. Vui lòng chọn màu khác!',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      actions: [
        if (!isEditing)
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _save,
              style: ElevatedButton.styleFrom(
                backgroundColor: Theme.of(context).primaryColor,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: const Text(
                'Lưu nhãn',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          )
        else
          Row(
            children: [
              Expanded(
                child: ElevatedButton(
                  onPressed: _save,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Theme.of(context).primaryColor,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: const Text(
                    'Lưu',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () {
                    _confirmDeleteLabel();
                  },
                  icon: Icon(
                    Icons.delete_outline,
                    size: 16,
                    color: Theme.of(context).colorScheme.onError,
                  ),
                  label: const Text(
                    'Xóa',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.error,
                    foregroundColor: Theme.of(context).colorScheme.onError,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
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

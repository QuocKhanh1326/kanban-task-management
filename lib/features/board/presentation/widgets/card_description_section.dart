import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

class CardDescriptionSection extends StatelessWidget {
  const CardDescriptionSection({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.isEditing,
    this.readOnly = false,
    this.onEdit,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool isEditing;
  final bool readOnly;
  final VoidCallback? onEdit;

  static final _markdownMarks = RegExp(
    r'[*_`]|^[ \t]*(?:[-+]\s|\d+[.)]\s|~~~)',
    multiLine: true,
  );

  void _format(String prefix, [String suffix = '']) {
    final text = controller.text;
    final selection = controller.selection;
    var start = selection.isValid ? selection.start : text.length;
    final end = selection.isValid ? selection.end : text.length;
    if (suffix.isEmpty && start > 0) {
      start = text.lastIndexOf('\n', start - 1) + 1;
    }
    final selected = text.substring(start, end);
    final replacement = suffix.isEmpty
        ? selected.split('\n').map((line) => '$prefix$line').join('\n')
        : '$prefix$selected$suffix';
    controller.value = TextEditingValue(
      text: text.replaceRange(start, end, replacement),
      selection: TextSelection.collapsed(
        offset: start + replacement.length - suffix.length,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        'MÔ TẢ CHI TIẾT',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          letterSpacing: 0.5,
        ),
      ),
      const SizedBox(height: 8),
      if (isEditing && !readOnly)
        ExcludeFocus(
          child: Wrap(
            children: [
              for (final (icon, title, before, after) in const [
                (Icons.format_bold, 'In đậm', '**', '**'),
                (Icons.format_italic, 'In nghiêng', '*', '*'),
                (
                  Icons.format_list_bulleted,
                  'Danh sách gạch đầu dòng',
                  '- ',
                  '',
                ),
                (Icons.format_list_numbered, 'Danh sách đánh số', '1. ', ''),
                (Icons.code, 'Khối mã', '\n```\n', '\n```\n'),
              ])
                IconButton(
                  tooltip: title,
                  icon: Icon(icon, size: 20),
                  onPressed: () => _format(before, after),
                ),
            ],
          ),
        ),
      Container(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isEditing && !readOnly
                ? Theme.of(context).colorScheme.primary
                : Theme.of(context).colorScheme.outlineVariant,
            width: isEditing ? 1.5 : 1,
          ),
        ),
        child: !isEditing && _markdownMarks.hasMatch(controller.text)
            ? InkWell(
                onTap: readOnly ? null : onEdit,
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: MarkdownBody(
                    data: controller.text,
                    softLineBreak: true,
                    fitContent: false,
                    imageBuilder: (_, title, alt) =>
                        Text(alt ?? title ?? 'Ảnh'),
                    styleSheet: MarkdownStyleSheet.fromTheme(
                      Theme.of(context),
                    ).copyWith(p: const TextStyle(fontSize: 13, height: 1.4)),
                  ),
                ),
              )
            : TextFormField(
                controller: controller,
                focusNode: focusNode,
                readOnly: readOnly,
                canRequestFocus: !readOnly,
                maxLines: 4,
                minLines: 3,
                textInputAction: TextInputAction.newline,
                style: TextStyle(
                  fontSize: 13,
                  color: Theme.of(context).colorScheme.onSurface,
                  height: 1.4,
                ),
                decoration: InputDecoration(
                  filled: false,
                  fillColor: Colors.transparent,
                  contentPadding: EdgeInsets.all(12),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  hintText: 'Chạm để thêm mô tả chi tiết cho công việc...',
                  hintStyle: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 13,
                  ),
                ),
              ),
      ),
    ],
  );
}

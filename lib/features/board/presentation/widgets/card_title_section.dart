import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';

class CardTitleSection extends StatelessWidget {
  const CardTitleSection({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.isCompleted,
    required this.onSubmit,
    required this.onToggleCompletion,
    this.readOnly = false,
  });
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool isCompleted;
  final VoidCallback onSubmit;
  final VoidCallback onToggleCompletion;
  final bool readOnly;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Nút tròn tích hoàn thành công việc
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: readOnly
              ? Tooltip(
                  message: isCompleted ? 'Hoàn thành' : 'Chưa hoàn thành',
                  child: Icon(
                    isCompleted
                        ? Icons.check_circle_outline
                        : Icons.pending_outlined,
                    size: 22,
                    color: isCompleted
                        ? AppTheme.successOf(context)
                        : Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                )
              : InkWell(
                  customBorder: const CircleBorder(),
                  splashColor: AppTheme.successOf(context)
                      .withValues(alpha: 0.2),
                  highlightColor: Colors.transparent,
                  onTap: onToggleCompletion,
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isCompleted
                          ? AppTheme.successOf(context)
                          : Colors.transparent,
                      border: Border.all(
                        color: isCompleted
                            ? AppTheme.successOf(context)
                            : Theme.of(context).colorScheme.onSurfaceVariant,
                        width: 2.0,
                      ),
                    ),
                    child: isCompleted
                        ? Icon(
                            Icons.check,
                            size: 14,
                            color: AppTheme.onColor(
                              AppTheme.successOf(context),
                            ),
                          )
                        : null,
                  ),
                ),
        ),
        Expanded(
          child: TextFormField(
            controller: controller,
            focusNode: focusNode,
            readOnly: readOnly,
            canRequestFocus: !readOnly,
            maxLines: null,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => onSubmit(),
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: isCompleted
                  ? Theme.of(context).colorScheme.onSurfaceVariant
                  : Theme.of(context).colorScheme.onSurface,
              decoration: isCompleted
                  ? TextDecoration.lineThrough
                  : TextDecoration.none,
              decorationColor: isCompleted
                  ? Theme.of(context).colorScheme.onSurfaceVariant
                  : null,
              decorationThickness: 1.5,
              height: 1.3,
            ),
            decoration: InputDecoration(
              isDense: true,
              filled: false,
              fillColor: Colors.transparent,
              contentPadding: EdgeInsets.symmetric(vertical: 4),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: UnderlineInputBorder(
                borderSide: BorderSide(
                  color: Theme.of(context).colorScheme.primary,
                  width: 2,
                ),
              ),
              hintText: 'Nhập tiêu đề thẻ...',
              hintStyle: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

import 'package:flutter/material.dart';

import '../../../../core/widgets/delete_confirmation_dialog.dart';

class CardDeleteDialog extends StatelessWidget {
  const CardDeleteDialog({
    super.key,
    required this.title,
    required this.onConfirm,
  });

  final String title;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) => DeleteConfirmationDialog(
    title: 'Xóa thẻ công việc?',
    confirmLabel: 'Xóa thẻ',
    message: [
      const TextSpan(text: 'Hành động này sẽ xóa vĩnh viễn thẻ '),
      deleteObjectName(context, title),
      const TextSpan(text: '. Bạn có chắc chắn muốn xóa không?'),
    ],
    onConfirm: onConfirm,
  );
}

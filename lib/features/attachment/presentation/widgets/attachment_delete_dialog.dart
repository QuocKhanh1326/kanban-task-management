import 'package:flutter/material.dart';

import '../../../../core/widgets/delete_confirmation_dialog.dart';

class AttachmentDeleteDialog extends StatelessWidget {
  const AttachmentDeleteDialog({
    super.key,
    required this.fileName,
    required this.onConfirm,
  });

  final String fileName;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) => DeleteConfirmationDialog(
    title: 'Xác nhận xóa tệp',
    confirmLabel: 'Xóa tệp',
    message: [
      const TextSpan(text: 'Bạn có chắc chắn muốn xóa tệp '),
      deleteObjectName(context, fileName),
      const TextSpan(
        text: ' không? Hành động này sẽ xóa vĩnh viễn tệp trên hệ thống.',
      ),
    ],
    onConfirm: onConfirm,
  );
}

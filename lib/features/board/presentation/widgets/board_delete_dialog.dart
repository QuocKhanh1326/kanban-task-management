import 'package:flutter/material.dart';

import '../../../../core/widgets/delete_confirmation_dialog.dart';

class BoardDeleteDialog extends StatelessWidget {
  const BoardDeleteDialog({
    super.key,
    required this.boardTitle,
    required this.onConfirm,
  });

  final String boardTitle;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) => DeleteConfirmationDialog(
    title: 'Xóa bảng',
    confirmLabel: 'Xóa bảng',
    message: [
      const TextSpan(text: 'Bạn có chắc chắn muốn xóa bảng '),
      deleteObjectName(context, boardTitle),
      const TextSpan(
        text: ' không? Hành động này không thể hoàn tác và sẽ xóa vĩnh viễn toàn bộ cột và công việc bên trong.',
      ),
    ],
    onConfirm: () {
      Navigator.pop(context);
      onConfirm();
    },
  );
}

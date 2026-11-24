import 'package:flutter/material.dart';

import '../../domain/entities/board_invite_link.dart';
import '../../domain/entities/public_board_link.dart';

class BoardInviteLinkEntry extends StatefulWidget {
  const BoardInviteLinkEntry({super.key});
  @override
  State<BoardInviteLinkEntry> createState() => _BoardInviteLinkEntryState();
}

class _BoardInviteLinkEntryState extends State<BoardInviteLinkEntry> {
  final _controller = TextEditingController();
  String? _error;
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Mở liên kết bảng'),
    content: TextField(
      controller: _controller,
      autofocus: true,
      decoration: InputDecoration(
        labelText: 'Liên kết',
        errorText: _error,
        errorMaxLines: 2,
      ),
      onChanged: (_) {
        if (_error != null) setState(() => _error = null);
      },
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Hủy'),
      ),
      FilledButton(
        onPressed: () {
          final value = _controller.text.trim();
          if (BoardInviteLink.parse(value) == null &&
              PublicBoardLink.parse(value) == null) {
            setState(() => _error = 'Liên kết bảng không hợp lệ.');
          } else {
            Navigator.pop(context, value);
          }
        },
        child: const Text('Tiếp tục'),
      ),
    ],
  );
}

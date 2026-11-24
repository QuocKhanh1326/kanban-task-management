import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../../../core/errors/failures.dart';
import '../../domain/entities/board_invite_link.dart';
import '../../domain/repositories/board_invite_link_repository.dart';

class BoardInviteLinkManager extends StatefulWidget {
  const BoardInviteLinkManager({
    super.key,
    required this.boardId,
    required this.repository,
  });
  final String boardId;
  final BoardInviteLinkRepository repository;
  @override
  State<BoardInviteLinkManager> createState() => _BoardInviteLinkManagerState();
}

class _BoardInviteLinkManagerState extends State<BoardInviteLinkManager> {
  BoardInviteLink? _link;
  String _role = 'MEMBER';
  String? _error, _message;
  bool _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _message = null;
    });
    try {
      await action();
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error is Failure
              ? error.message
              : 'Không thể xử lý liên kết mời.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmRevoke() async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text(
          'Xác nhận thu hồi liên kết',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        ),
        content: const Text(
          'Thu hồi liên kết không xóa những thành viên đã tham gia. Đổi vai trò rồi tạo liên kết sẽ vô hiệu liên kết cũ.',
        ),
        actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        actions: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 48),
                  ),
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text('Hủy'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    backgroundColor: Theme.of(context).colorScheme.error,
                    foregroundColor: Theme.of(context).colorScheme.onError,
                  ),
                  onPressed: () => Navigator.pop(dialogContext, true),
                  child: const Text('Thu hồi'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    await _run(() async {
      await widget.repository.revoke(widget.boardId);
      if (mounted) {
        setState(() {
          _link = null;
          _message = 'Đã thu hồi liên kết mời.';
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Row(
      children: [
        const Expanded(
          child: Text('Tạo liên kết mời bảng', style: TextStyle(fontSize: 18)),
        ),
        IconButton(
          tooltip: 'Đóng',
          onPressed: _busy ? null : () => Navigator.pop(context),
          icon: const Icon(Icons.close),
        ),
      ],
    ),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Ai có liên kết đều có thể đăng nhập và xác nhận tham gia. Liên kết có hiệu lực 7 ngày.',
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: _role,
          decoration: const InputDecoration(labelText: 'Vai trò'),
          items: const [
            DropdownMenuItem(value: 'MEMBER', child: Text('Thành viên')),
            DropdownMenuItem(value: 'OBSERVER', child: Text('Người quan sát')),
          ],
          onChanged: _busy
              ? null
              : (value) {
                  if (value != null) {
                    setState(() {
                      _role = value;
                      _link = null;
                      _message = null;
                    });
                  }
                },
        ),
        const SizedBox(height: 12),
        if (_link case final link?) ...[
          SelectableText(
            link.uri.toString(),
            style: const TextStyle(fontSize: 12),
          ),
          const SizedBox(height: 8),
          Text(
            'Hết hạn: ${DateFormat('dd/MM/yyyy HH:mm').format(link.expiresAt.toLocal())}',
          ),
          TextButton.icon(
            onPressed: _busy
                ? null
                : () => _run(() async {
                    await Clipboard.setData(
                      ClipboardData(text: link.uri.toString()),
                    );
                    if (mounted) {
                      setState(() => _message = 'Đã sao chép liên kết mời.');
                    }
                  }),
            icon: const Icon(Icons.copy),
            label: const Text('Sao chép liên kết'),
          ),
        ],
        if (_error != null)
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (_message != null) Text(_message!),
      ],
    ),
    actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
    actions: [
      Row(
        children: [
          Expanded(
            child: TextButton(
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 48),
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              onPressed: _busy ? null : _confirmRevoke,
              child: const Text('Thu hồi liên kết'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 48),
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              onPressed: _busy
                  ? null
                  : () => _run(() async {
                      final link = await widget.repository.create(
                        widget.boardId,
                        _role,
                      );
                      if (mounted) setState(() => _link = link);
                    }),
              child: Text(_busy ? 'Đang xử lý…' : 'Tạo liên kết'),
            ),
          ),
        ],
      ),
    ],
  );
}

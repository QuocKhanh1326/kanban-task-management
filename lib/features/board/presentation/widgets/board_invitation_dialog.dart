import 'package:flutter/material.dart';

import '../../../../core/errors/failures.dart';
import '../../domain/entities/board_invitation.dart';
import '../../domain/repositories/board_member_repository.dart';
import '../../domain/repositories/board_invite_link_repository.dart';

class BoardInvitationDialog extends StatefulWidget {
  const BoardInvitationDialog({
    super.key,
    required this.invitationId,
    required this.repository,
    required this.isCurrentAccount,
  }) : linkRepository = null;

  const BoardInvitationDialog.link({
    super.key,
    required this.invitationId,
    required BoardInviteLinkRepository repository,
    required this.isCurrentAccount,
  }) : repository = null,
       linkRepository = repository;

  final String invitationId;
  final BoardMemberRepository? repository;
  final BoardInviteLinkRepository? linkRepository;
  final bool Function() isCurrentAccount;

  @override
  State<BoardInvitationDialog> createState() => _BoardInvitationDialogState();
}

class _BoardInvitationDialogState extends State<BoardInvitationDialog> {
  BoardInvitation? _invitation;
  String? _error;
  bool _loading = true, _submitting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final invitation = widget.linkRepository != null
          ? await widget.linkRepository!.preview(widget.invitationId)
          : await widget.repository!.getBoardInvitation(widget.invitationId);
      if (!mounted || !widget.isCurrentAccount()) return;
      setState(() {
        _invitation = invitation;
        if (invitation == null) {
          _error =
              'Lời mời không còn tồn tại hoặc bạn không có quyền truy cập.';
        }
      });
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error is Failure
              ? error.message
              : 'Không thể tải lời mời.',
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _respond(bool accept) async {
    if (_submitting || !widget.isCurrentAccount()) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      if (widget.linkRepository != null) {
        if (accept) await widget.linkRepository!.accept(widget.invitationId);
      } else {
        await widget.repository!.respondToBoardInvitation(
          widget.invitationId,
          accept: accept,
        );
      }
      if (mounted && widget.isCurrentAccount()) Navigator.pop(context, accept);
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error is Failure
              ? error.message
              : 'Không thể xử lý lời mời.',
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final invitation = _invitation;
    final pending = invitation?.status == 'PENDING';
    final accepted = invitation?.status == 'ACCEPTED';
    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(24, 12, 12, 8),
      contentPadding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
      actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
      title: Row(
        children: [
          const Expanded(
            child: Text(
              'Lời mời tham gia bảng',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
          ),
          IconButton(
            tooltip: 'Đóng',
            icon: const Icon(Icons.close, size: 20),
            onPressed: _submitting ? null : () => Navigator.pop(context, false),
          ),
        ],
      ),
      scrollable: true,
      content: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (invitation != null) ...[
                  Text(
                    invitation.boardTitle,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    pending
                        ? 'Bạn được mời tham gia với vai trò ${invitation.role == 'OBSERVER' ? 'Người quan sát' : 'Thành viên'}. Chấp nhận để truy cập bảng.'
                        : accepted
                        ? 'Bạn đã chấp nhận lời mời này.'
                        : 'Bạn đã từ chối lời mời này.',
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                  TextButton(
                    onPressed: _submitting ? null : _load,
                    child: const Text('Tải lại'),
                  ),
                ],
              ],
            ),
      actions: [
        if (!_loading && pending)
          Row(
            children: [
              Expanded(
                child: TextButton(
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  onPressed: _submitting ? null : () => _respond(false),
                  child: const Text('Từ chối'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  onPressed: _submitting ? null : () => _respond(true),
                  child: Text(_submitting ? 'Đang xử lý…' : 'Chấp nhận'),
                ),
              ),
            ],
          ),
        if (!_loading && accepted)
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Mở bảng'),
          ),
      ],
    );
  }
}

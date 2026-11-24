import 'dart:async';

import 'package:flutter/services.dart';

import '../../../../core/widgets/app_snack_bar.dart';
import '../../domain/entities/public_board_link.dart';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/theme/app_typography.dart';

import '../../domain/repositories/board_invite_link_repository.dart';
import 'board_invite_link_manager.dart';

import '../../../../core/widgets/delete_confirmation_dialog.dart';

import '../../../../core/errors/failures.dart';
import '../../domain/entities/board_member.dart';
import '../../domain/entities/board_invitation.dart';
import '../../domain/entities/board.dart';
import '../../domain/repositories/board_member_repository.dart';

import 'board_members_body.dart';

class BoardMembersSheet extends StatefulWidget {
  final Board board;
  final String? currentUserId;
  final BoardMemberRepository memberRepository;

  const BoardMembersSheet({
    super.key,
    this.currentUserId,
    required this.board,
    required this.memberRepository,
  });

  @override
  State<BoardMembersSheet> createState() => _BoardMembersSheetState();
}

class _BoardMembersSheetState extends State<BoardMembersSheet> {
  final _emailController = TextEditingController();
  List<BoardMember> _members = [];
  List<BoardInvitation> _pendingInvitations = [];
  bool _isLoading = true;
  bool _isSubmitting = false;
  String _selectedRole = 'MEMBER';
  String? _errorMessage;
  String? _inviteError;
  String? _removeError;
  String? _updatingMemberId;

  @override
  void initState() {
    super.initState();
    _loadMembers();
    if (widget.board.ownerId == widget.currentUserId) _loadInvitations();
  }

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _loadMembers() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final members = await widget.memberRepository.fetchBoardMembers(
        widget.board.id,
      );
      if (mounted) {
        setState(() {
          _members = members;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Không thể tải danh sách thành viên.';
        });
      }
    }
  }

  Future<void> _inviteMember() async {
    if (_isSubmitting) return;
    final email = _emailController.text.trim();
    if (email.isEmpty) {
      setState(() => _inviteError = 'Vui lòng nhập địa chỉ email.');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _inviteError = null;
    });

    try {
      await widget.memberRepository.inviteMemberByEmail(
        boardId: widget.board.id,
        email: email,
        role: _selectedRole,
      );

      if (!mounted) return;
      _emailController.clear();
      await _loadInvitations();
    } on Failure catch (e) {
      if (mounted) setState(() => _inviteError = e.message);
    } catch (_) {
      if (mounted) setState(() => _inviteError = 'Lỗi khi mời thành viên.');
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  Future<void> _loadInvitations() async {
    try {
      final invitations = await widget.memberRepository
          .getPendingBoardInvitations(widget.board.id);
      if (mounted) setState(() => _pendingInvitations = invitations);
    } catch (error) {
      if (mounted) {
        setState(
          () => _inviteError = error is Failure
              ? error.message
              : 'Không thể tải lời mời đang chờ.',
        );
      }
    }
  }

  Future<void> _changeMemberRole(BoardMember member, String newRole) async {
    if (_updatingMemberId != null) return;
    if (member.role.toUpperCase() == newRole.toUpperCase()) return;

    setState(() {
      _updatingMemberId = member.id;
      _removeError = null;
    });

    try {
      await widget.memberRepository.updateBoardMemberRole(
        memberId: member.id,
        role: newRole,
      );
      if (!mounted) return;
      await _loadMembers();
      if (mounted) {
        showAppSnackBar(
          context,
          'Đã cập nhật vai trò thành viên.',
          kind: AppSnackBarKind.success,
        );
      }
    } on Failure catch (failure) {
      if (mounted) setState(() => _removeError = failure.message);
    } catch (_) {
      if (mounted) setState(() => _removeError = 'Lỗi khi đổi vai trò thành viên.');
    } finally {
      if (mounted) setState(() => _updatingMemberId = null);
    }
  }

  Future<void> _removeMember(BoardMember member) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => DeleteConfirmationDialog(
        title: 'Xác nhận xóa thành viên',
        confirmLabel: 'Xóa thành viên',
        message: [
          const TextSpan(text: 'Bạn có chắc chắn muốn xóa thành viên '),
          deleteObjectName(dialogCtx, member.fullName ?? member.email ?? 'này'),
          const TextSpan(text: ' khỏi bảng không?'),
        ],
        onConfirm: () => Navigator.pop(dialogCtx, true),
      ),
    );

    if (confirmed != true || !mounted) return;
    setState(() => _removeError = null);

    try {
      await widget.memberRepository.removeBoardMember(member.id);
      if (mounted) await _loadMembers();
    } on Failure catch (failure) {
      if (mounted) setState(() => _removeError = failure.message);
    } catch (_) {
      if (mounted) setState(() => _removeError = 'Lỗi khi xóa thành viên.');
    }
  }

  @override
  Widget build(BuildContext context) => BoardMembersBody(
    publicLinkAction: widget.board.isPrivate
        ? null
        : ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.link_rounded),
            title: const Text('Liên kết xem bảng'),
            subtitle: const Text(
              'Người đã đăng nhập chỉ được xem, không tham gia bảng.',
            ),
            trailing: IconButton(
              tooltip: 'Sao chép liên kết xem bảng',
              icon: const Icon(Icons.copy_rounded),
              onPressed: () async {
                await Clipboard.setData(
                  ClipboardData(
                    text: PublicBoardLink.uri(widget.board.id).toString(),
                  ),
                );
                if (context.mounted) {
                  showAppSnackBar(
                    context,
                    'Đã sao chép liên kết xem bảng.',
                    kind: AppSnackBarKind.success,
                  );
                }
              },
            ),
          ),
    members: _members,
    pendingInvitations: _pendingInvitations,
    isOwner: widget.board.ownerId == widget.currentUserId,
    loading: _isLoading,
    submitting: _isSubmitting,
    ownerId: widget.board.ownerId,
    selectedRole: _selectedRole,
    errorMessage: _errorMessage,
    inviteError: _inviteError,
    removeError: _removeError,
    emailController: _emailController,
    onEmailChanged: (_) {
      if (_inviteError != null) setState(() => _inviteError = null);
    },
    onInvite: _inviteMember,
    onRoleChanged: (role) => setState(() => _selectedRole = role),
    onChangeMemberRole: _changeMemberRole,
    updatingMemberId: _updatingMemberId,
    onRemove: _removeMember,
    inviteLinkAction: context.read<BoardInviteLinkRepository?>() == null
        ? null
        : Container(
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Theme.of(context).scaffoldBackgroundColor,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Tạo liên kết mời bảng',
                    style: AppTypography.bodySmall.copyWith(
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Tạo liên kết mời bảng',
                  icon: const Icon(Icons.add_rounded),
                  color: Theme.of(context).colorScheme.primary,
                  onPressed: () => showDialog<void>(
                    context: context,
                    barrierDismissible: false,
                    builder: (_) => BoardInviteLinkManager(
                      boardId: widget.board.id,
                      repository: context.read<BoardInviteLinkRepository>(),
                    ),
                  ),
                ),
              ],
            ),
          ),
  );
}

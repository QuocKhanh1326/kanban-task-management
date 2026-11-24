import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../bloc/auth_bloc.dart';
import '../bloc/auth_event.dart';
import '../bloc/auth_state.dart';

class ProfileAvatarDialog extends StatefulWidget {
  const ProfileAvatarDialog({
    super.key,
    required this.accountId,
    required this.bytes,
  });

  final String accountId;
  final Uint8List bytes;

  @override
  State<ProfileAvatarDialog> createState() => _ProfileAvatarDialogState();
}

class _ProfileAvatarDialogState extends State<ProfileAvatarDialog> {
  bool _submitted = false;

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<AuthBloc, AuthState>(
      listenWhen: (previous, current) =>
          previous is AuthAuthenticated && previous.profileSaving,
      listener: (context, state) {
        if (_submitted &&
            state is AuthAuthenticated &&
            state.user.id == widget.accountId &&
            !state.profileSaving &&
            state.profileSaveError == null &&
            ModalRoute.of(context)?.isCurrent == true) {
          Navigator.of(context).pop();
        }
      },
      builder: (context, state) {
        final active =
            state is AuthAuthenticated && state.user.id == widget.accountId;
        final saving = active && state.profileSaving;
        final error = active && _submitted ? state.profileSaveError : null;
        return PopScope(
          canPop: !saving,
          child: AlertDialog(
            title: const Text('Xem trước ảnh đại diện'),
            scrollable: true,
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ClipOval(
                  child: Image.memory(
                    widget.bytes,
                    width: 96,
                    height: 96,
                    cacheWidth: 192,
                    fit: BoxFit.cover,
                  ),
                ),
                if (error != null)
                  Text(
                    error,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.of(context).pop(),
                child: const Text('Hủy'),
              ),
              FilledButton(
                onPressed: !active || saving
                    ? null
                    : () {
                        _submitted = true;
                        context.read<AuthBloc>().add(
                          AuthAvatarSaveRequested(
                            widget.accountId,
                            widget.bytes,
                          ),
                        );
                      },
                child: Text(saving ? 'Đang lưu…' : 'Lưu ảnh'),
              ),
            ],
          ),
        );
      },
    );
  }
}

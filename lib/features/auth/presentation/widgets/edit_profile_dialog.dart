import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme.dart';
import '../../domain/entities/user_profile.dart';
import '../bloc/auth_bloc.dart';
import '../bloc/auth_event.dart';
import '../bloc/auth_state.dart';

class EditProfileDialog extends StatefulWidget {
  const EditProfileDialog({super.key, required this.profile});

  final UserProfile profile;

  @override
  State<EditProfileDialog> createState() => _EditProfileDialogState();
}

class _EditProfileDialogState extends State<EditProfileDialog> {
  late String _name = widget.profile.fullName ?? '';
  late String _bio = widget.profile.bio ?? '';
  bool _submitted = false;

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<AuthBloc, AuthState>(
      listenWhen: (previous, current) =>
          previous is AuthAuthenticated && previous.profileSaving,
      listener: (context, state) {
        if (_submitted &&
            state is AuthAuthenticated &&
            state.user.id == widget.profile.id &&
            !state.profileSaving &&
            state.profileSaveError == null &&
            ModalRoute.of(context)?.isCurrent == true) {
          Navigator.of(context).pop();
        }
      },
      builder: (context, state) {
        final active =
            state is AuthAuthenticated && state.user.id == widget.profile.id;
        final saving = active && state.profileSaving;
        final error = active && _submitted ? state.profileSaveError : null;
        return PopScope(
          canPop: !saving,
          child: Theme(
            data: AppTheme.lightTheme,
            child: AlertDialog(
              title: const Text('Sửa hồ sơ'),
              scrollable: true,
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextFormField(
                    initialValue: _name,
                    enabled: active && !saving,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Tên hiển thị',
                    ),
                    onChanged: (value) => _name = value,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    initialValue: _bio,
                    enabled: active && !saving,
                    minLines: 2,
                    maxLines: 4,
                    decoration: const InputDecoration(labelText: 'Tiểu sử'),
                    onChanged: (value) => _bio = value,
                  ),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        error,
                        style: const TextStyle(color: AppColors.error),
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
                          FocusScope.of(context).unfocus();
                          context.read<AuthBloc>().add(
                            AuthProfileSaveRequested(
                              accountId: widget.profile.id,
                              fullName: _name,
                              bio: _bio,
                            ),
                          );
                        },
                  child: Text(saving ? 'Đang lưu…' : 'Lưu'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

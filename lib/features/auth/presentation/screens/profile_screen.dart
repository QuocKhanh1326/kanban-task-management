import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/constants/app_version.dart';
import '../../../../core/theme/theme_cubit.dart';
import '../../../../core/widgets/app_snack_bar.dart';
import '../../domain/profile_avatar.dart';
import '../../domain/repositories/auth_repository.dart';
import '../bloc/auth_bloc.dart';
import '../bloc/auth_event.dart';
import '../bloc/auth_state.dart';
import '../widgets/auth_form_error.dart';
import '../widgets/change_password_dialog.dart';
import '../widgets/profile_avatar_dialog.dart';
import '../widgets/profile_account_link_section.dart';
import '../widgets/profile_email_link_card.dart';
import '../widgets/profile_email_status_monitor.dart';
import '../widgets/profile_hero_card.dart';
import '../widgets/profile_settings_tile.dart';

// Màn hình Tài khoản giữ bố cục hồ sơ và thiết lập đã duyệt.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, this.pickAvatar});
  final Future<XFile?> Function()? pickAvatar;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  (String, String)? _avatarError;

  Future<void> _chooseAvatar(BuildContext context, String accountId) async {
    final auth = context.read<AuthBloc>();
    bool sameAccount() {
      final state = auth.state;
      return state is AuthAuthenticated && state.user.id == accountId;
    }

    if (_avatarError != null) setState(() => _avatarError = null);
    try {
      final file =
          await (widget.pickAvatar?.call() ??
              ImagePicker().pickImage(source: ImageSource.gallery));
      if (file == null || !context.mounted || !sameAccount()) return;
      if (await file.length() > profileAvatarMaxBytes) {
        if (context.mounted && sameAccount()) {
          setState(
            () => _avatarError = (
              accountId,
              'Ảnh đại diện không được vượt quá 2 MiB.',
            ),
          );
        }
        return;
      }
      final bytes = await file.readAsBytes();
      if (profileAvatarContentType(bytes) == null) {
        throw const FormatException();
      }
      final codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: 192,
        allowUpscaling: false,
      );
      try {
        final frame = await codec.getNextFrame();
        frame.image.dispose();
      } finally {
        codec.dispose();
      }
      if (!context.mounted || !sameAccount()) return;
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => BlocProvider.value(
          value: auth,
          child: ProfileAvatarDialog(accountId: accountId, bytes: bytes),
        ),
      );
    } catch (_) {
      if (context.mounted && sameAccount()) {
        setState(
          () => _avatarError = (
            accountId,
            'Không thể mở ảnh. Hãy chọn ảnh JPEG, PNG hoặc WebP hợp lệ.',
          ),
        );
      }
    }
  }

  Future<void> _confirmLogout(BuildContext context, String accountId) async {
    final auth = context.read<AuthBloc>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Theme.of(context).colorScheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        icon: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.error.withValues(alpha: 0.1),
            shape: BoxShape.circle,
          ),
          child: Icon(
            Icons.logout_rounded,
            color: Theme.of(context).colorScheme.error,
            size: 24,
          ),
        ),
        title: const Text('Đăng xuất khỏi KBoard?'),
        titleTextStyle: Theme.of(context).textTheme.titleMedium?.copyWith(
          color: Theme.of(context).colorScheme.onSurface,
          fontWeight: FontWeight.bold,
        ),
        content: Text(
          'Bạn sẽ cần đăng nhập lại để truy cập các bảng công việc và nhận thông báo mới.',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: 13,
          ),
          textAlign: TextAlign.center,
        ),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        actions: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.onSurface,
                    side: BorderSide(
                      color: Theme.of(context).colorScheme.outlineVariant,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: const Text('Hủy'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.error,
                    foregroundColor: Theme.of(context).colorScheme.onError,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  child: const Text('Đăng xuất'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    if (!context.mounted || confirmed != true) return;
    final current = auth.state;
    if (current is AuthAuthenticated && current.user.id == accountId) {
      auth.add(const AuthLogoutRequested());
    }
  }

  Future<void> _openChangePassword(
    BuildContext context,
    String accountId,
    AuthRepository repository,
  ) async {
    final changed = await ChangePasswordDialog.show(
      context,
      onSave: (current, next) => repository.changePassword(
        accountId: accountId,
        currentPassword: current,
        newPassword: next,
      ),
    );
    if (context.mounted &&
        changed == true &&
        repository.currentAccountId == accountId) {
      showAppSnackBar(
        context,
        'Đã đổi mật khẩu.',
        kind: AppSnackBarKind.success,
      );
    }
  }

  Future<void> _openEmailLink(
    AuthRepository repository,
    String accountId,
  ) async {
    final sent = await ProfileEmailLinkCard.showSheet(
      context,
      pendingEmail: repository.pendingEmailFor(accountId),
      onSubmit: (email) =>
          repository.requestEmailLink(accountId: accountId, email: email),
    );
    if (mounted && sent == true && repository.currentAccountId == accountId) {
      setState(() {});
      showAppSnackBar(
        context,
        'Đã gửi thư xác nhận. Hãy kiểm tra hộp thư của bạn.',
        kind: AppSnackBarKind.success,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: SafeArea(
        bottom: false,
        child: BlocSelector<AuthBloc, AuthState, AuthAuthenticated?>(
          selector: (state) => state is AuthAuthenticated ? state : null,
          builder: (context, session) {
            final profile = session?.user;
            if (profile == null) {
              return Center(
                child: Text(
                  'Không có thông tin hồ sơ.',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              );
            }
            final repository = context.read<AuthBloc>().repository;
            final email = profile.email.trim();
            final pending =
                email.isEmpty && repository.pendingEmailFor(profile.id) != null;
            return ProfileEmailStatusMonitor(
              pendingAccountId: pending ? profile.id : null,
              child: AbsorbPointer(
                absorbing: session!.loggingOut,
                child: Column(
                  children: [
                    const _TopBar(),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                        children: [
                          ProfileHeroCard(
                            profile: profile,
                            emailPending: pending,
                            onChooseAvatar: () =>
                                _chooseAvatar(context, profile.id),
                          ),
                          if (_avatarError case (final owner, final message)
                              when owner == profile.id)
                            AuthFormError(message),
                          if (email.isEmpty && !pending) ...[
                            const SizedBox(height: 16),
                            ProfileEmailLinkCard(
                              onTap: () =>
                                  _openEmailLink(repository, profile.id),
                            ),
                          ],
                          const SizedBox(height: 16),
                          ProfileAccountLinkSection(
                            key: ValueKey(profile.id),
                            accountId: profile.id,
                            repository: repository,
                            email: email,
                            pending: pending,
                            onAdd: () => _openEmailLink(repository, profile.id),
                          ),
                          const SizedBox(height: 16),
                          const _AppearanceSection(),
                          if (repository.canChangePassword(profile.id)) ...[
                            const SizedBox(height: 16),
                            _AccountSecuritySection(
                              onChangePassword: () => _openChangePassword(
                                context,
                                profile.id,
                                repository,
                              ),
                            ),
                          ],
                          const SizedBox(height: 20),
                          _DangerZone(
                            loggingOut: session.loggingOut,
                            onLogout: () => _confirmLogout(context, profile.id),
                          ),
                          const SizedBox(height: 20),
                          Text(
                            'KBoard · Phiên bản $kAppVersion',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          border: Border(
            bottom: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          child: Text(
            'Tài khoản',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Theme.of(context).colorScheme.onSurface,
              letterSpacing: -0.3,
            ),
          ),
        ),
      ),
    );
  }
}

class _AppearanceSection extends StatelessWidget {
  const _AppearanceSection();

  static const _labels = {
    ThemeMode.light: 'Sáng',
    ThemeMode.dark: 'Tối',
    ThemeMode.system: 'Theo hệ thống',
  };

  Future<void> _selectMode(BuildContext context, ThemeMode mode) async {
    final selected = await showDialog<ThemeMode>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('Chọn giao diện'),
        children: _labels.entries
            .map(
              (entry) => Semantics(
                checked: entry.key == mode,
                inMutuallyExclusiveGroup: true,
                child: ListTile(
                  minTileHeight: 56,
                  selected: entry.key == mode,
                  leading: Icon(
                    entry.key == mode
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_off_rounded,
                  ),
                  title: Text(entry.value),
                  onTap: () => Navigator.of(dialogContext).pop(entry.key),
                ),
              ),
            )
            .toList(),
      ),
    );
    if (selected == null || !context.mounted) return;
    final saved = await context.read<ThemeCubit>().selectMode(selected);
    if (!saved && context.mounted) {
      showAppSnackBar(
        context,
        'Chưa lưu được lựa chọn giao diện. Chế độ vẫn áp dụng trong phiên này.',
        kind: AppSnackBarKind.warning,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return BlocBuilder<ThemeCubit, ThemeMode>(
      builder: (context, mode) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              'GIAO DIỆN',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: colors.onSurfaceVariant,
                letterSpacing: 0.8,
              ),
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: ProfileSettingsTile(
              icon: Icons.brightness_6_outlined,
              iconColor: colors.primary,
              iconBgColor: colors.primary.withValues(alpha: 0.08),
              title: 'Chế độ hiển thị',
              subtitle: _labels[mode]!,
              onTap: () => _selectMode(context, mode),
              trailing: Icon(
                Icons.chevron_right_rounded,
                color: colors.onSurfaceVariant,
                size: 20,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AccountSecuritySection extends StatelessWidget {
  const _AccountSecuritySection({required this.onChangePassword});

  final VoidCallback onChangePassword;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            'TÀI KHOẢN & BẢO MẬT',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              letterSpacing: 0.8,
            ),
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          child: ProfileSettingsTile(
            icon: Icons.lock_outline_rounded,
            iconColor: Theme.of(context).colorScheme.primary,
            iconBgColor: Theme.of(context).colorScheme.primary
                .withValues(alpha: 0.08),
            title: 'Đổi mật khẩu',
            subtitle: 'Cập nhật mật khẩu bảo mật tài khoản',
            trailing: Icon(
              Icons.chevron_right_rounded,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              size: 20,
            ),
            onTap: onChangePassword,
          ),
        ),
      ],
    );
  }
}

class _DangerZone extends StatelessWidget {
  const _DangerZone({required this.onLogout, required this.loggingOut});

  final VoidCallback onLogout;
  final bool loggingOut;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        foregroundColor: Theme.of(context).colorScheme.error,
        backgroundColor: Theme.of(context).colorScheme.error
            .withValues(alpha: 0.05),
        side: BorderSide(
          color: Theme.of(context).colorScheme.error.withValues(alpha: 0.2),
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        minimumSize: const Size.fromHeight(50),
      ),
      onPressed: loggingOut ? null : onLogout,
      icon: loggingOut
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.logout_rounded, size: 20),
      label: Text(
        loggingOut ? 'Đang đăng xuất…' : 'Đăng xuất',
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
      ),
    );
  }
}

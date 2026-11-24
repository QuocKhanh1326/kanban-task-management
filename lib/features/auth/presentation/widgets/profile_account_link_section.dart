import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/errors/failures.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_snack_bar.dart';
import '../../domain/repositories/auth_repository.dart';
import 'profile_settings_tile.dart';

class ProfileAccountLinkSection extends StatelessWidget {
  const ProfileAccountLinkSection({
    super.key,
    required this.accountId,
    required this.repository,
    required this.email,
    required this.pending,
    required this.onAdd,
  });

  final String accountId;
  final AuthRepository repository;
  final String email;
  final bool pending;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final missing = email.isEmpty;
    final iconColor = missing ? AppTheme.warningOf(context) : colors.primary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            'LIÊN KẾT TÀI KHOẢN',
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
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _FacebookLinkTile(accountId: accountId, repository: repository),
              Divider(height: 1, color: colors.outlineVariant),
              ProfileSettingsTile(
                icon: Icons.alternate_email_rounded,
                iconColor: iconColor,
                iconBgColor: iconColor.withValues(alpha: 0.12),
                title: 'Địa chỉ email',
                subtitle: pending
                    ? 'Đang chờ xác minh'
                    : missing
                    ? 'Chưa liên kết'
                    : email,
                subtitleColor: missing ? iconColor : null,
                trailing: missing
                    ? DecoratedBox(
                        decoration: BoxDecoration(
                          color: colors.primary.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: colors.primary.withValues(alpha: 0.24),
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          child: Text(
                            pending ? 'Gửi lại' : '+ Thêm',
                            style: TextStyle(
                              color: colors.primary,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      )
                    : const SizedBox.shrink(),
                onTap: missing ? onAdd : null,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FacebookLinkTile extends StatefulWidget {
  const _FacebookLinkTile({required this.accountId, required this.repository});

  final String accountId;
  final AuthRepository repository;

  @override
  State<_FacebookLinkTile> createState() => _FacebookLinkTileState();
}

class _FacebookLinkTileState extends State<_FacebookLinkTile> {
  StreamSubscription<String>? _linkResult;
  String? _connectedName;
  bool _opening = false;

  bool get _sameAccount =>
      mounted && widget.repository.currentAccountId == widget.accountId;

  Future<void> _link() async {
    if (_opening || !_sameAccount) return;
    setState(() => _opening = true);
    try {
      await _linkResult?.cancel();
      if (!_sameAccount) return;
      final repository = widget.repository;
      final accountId = widget.accountId;
      _linkResult = repository
          .watchFacebookLink(accountId)
          .take(1)
          .listen(
            (name) {
              if (!_sameAccount) return;
              setState(() => _connectedName = name);
            },
            onError: _showLinkError,
            cancelOnError: true,
          );
      if (!await repository.startFacebookLink(accountId)) {
        throw const AuthFailure('Không thể mở Facebook. Vui lòng thử lại.');
      }
    } catch (error) {
      unawaited(_linkResult?.cancel());
      _showLinkError(error);
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  void _showLinkError(Object error) {
    if (!_sameAccount || _connectedName != null) return;
    showAppSnackBar(
      context,
      error is Failure
          ? error.message
          : 'Không thể liên kết Facebook. Vui lòng thử lại.',
    );
  }

  @override
  void dispose() {
    unawaited(_linkResult?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final name =
        _connectedName ??
        widget.repository.facebookConnectionFor(widget.accountId);
    final linked = name != null;
    final color = linked ? AppTheme.successOf(context) : colors.primary;
    const facebookBlue = Color(0xFF1877F2);

    return ProfileSettingsTile(
      icon: Icons.facebook,
      iconColor: facebookBlue,
      iconBgColor: facebookBlue.withValues(alpha: 0.14),
      title: 'Facebook',
      subtitle: switch (name) {
        null => 'Chưa liên kết',
        '' => 'Đã kết nối',
        _ => 'Đã kết nối ($name)',
      },
      trailing: DecoratedBox(
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(linked ? 20 : 8),
          border: Border.all(color: color.withValues(alpha: 0.24)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          child: Text(
            linked
                ? 'Đã liên kết'
                : _opening
                ? 'Đang mở…'
                : '+ Liên kết',
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
      onTap: linked || _opening ? null : _link,
    );
  }
}

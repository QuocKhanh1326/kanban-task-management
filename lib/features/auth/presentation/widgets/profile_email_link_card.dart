import 'package:flutter/material.dart';

import '../../../../core/errors/failures.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_theme.dart';
import '../validation/auth_validators.dart';
import 'auth_form_error.dart';

class ProfileEmailLinkCard extends StatelessWidget {
  const ProfileEmailLinkCard({super.key, required this.onTap});

  final VoidCallback onTap;

  static Future<bool?> showSheet(
    BuildContext context, {
    String? pendingEmail,
    required Future<void> Function(String email) onSubmit,
  }) {
    final form = GlobalKey<FormState>();
    var email = pendingEmail ?? '';
    var sending = false;
    String? error;
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (_) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          final theme = Theme.of(sheetContext);
          final colors = theme.colorScheme;
          Future<void> send() async {
            if (sending || !form.currentState!.validate()) return;
            FocusScope.of(sheetContext).unfocus();
            setSheetState(() {
              sending = true;
              error = null;
            });
            try {
              await onSubmit(email.trim().toLowerCase());
              if (sheetContext.mounted) Navigator.of(sheetContext).pop(true);
            } catch (failure) {
              if (!sheetContext.mounted) return;
              setSheetState(() {
                sending = false;
                error = failure is Failure
                    ? failure.message
                    : 'Không thể gửi thư xác nhận. Vui lòng thử lại.';
              });
            }
          }

          return PopScope(
            canPop: !sending,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                  child: Form(
                    key: form,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            DecoratedBox(
                              decoration: BoxDecoration(
                                color: colors.primary.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(8),
                                child: Icon(
                                  Icons.mail_rounded,
                                  color: colors.primary,
                                  size: 18,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Liên kết email',
                                style: theme.textTheme.titleMedium,
                              ),
                            ),
                            IconButton(
                              tooltip: 'Đóng',
                              onPressed: sending
                                  ? null
                                  : () => Navigator.of(sheetContext).pop(),
                              icon: const Icon(Icons.close_rounded),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Nhập địa chỉ email chính của bạn để nhận liên kết xác nhận.',
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          initialValue: email,
                          enabled: !sending,
                          onChanged: (value) => email = value,
                          onFieldSubmitted: (_) => send(),
                          validator: AuthValidators.validateEmail,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.done,
                          autofillHints: const [AutofillHints.email],
                          autocorrect: false,
                          decoration: const InputDecoration(
                            labelText: 'Địa chỉ email',
                          ),
                        ),
                        if (error case final message?) AuthFormError(message),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: sending
                                    ? null
                                    : () => Navigator.of(sheetContext).pop(),
                                child: const Text('Hủy'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: FilledButton(
                                onPressed: sending ? null : send,
                                child: Text(
                                  sending ? 'Đang gửi…' : 'Gửi xác nhận',
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final warning = AppTheme.warningOf(context);
    const accent = AppColors.warning;

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Color.alphaBlend(accent.withValues(alpha: 0.10), colors.surface),
            colors.surface,
          ],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent.withValues(alpha: 0.40)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(Icons.mail_outline_rounded, color: warning, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Chưa liên kết email',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Thêm email để người khác có thể mời bạn vào bảng.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: accent,
                      foregroundColor: AppTheme.onColor(accent),
                      minimumSize: const Size(0, 40),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      tapTargetSize: MaterialTapTargetSize.padded,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      textStyle: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    onPressed: onTap,
                    icon: const Icon(Icons.link_rounded, size: 18),
                    label: const Text('Liên kết email ngay'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

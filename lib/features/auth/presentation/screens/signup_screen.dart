import '../widgets/auth_password_field.dart';

import 'package:flutter/material.dart';

import '../widgets/auth_form_error.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_typography.dart';
import '../validation/auth_validators.dart';
import '../bloc/auth_bloc.dart';
import '../bloc/auth_event.dart';
import '../bloc/auth_state.dart';
import '../widgets/auth_text_field.dart';

// Màn hình Đăng ký tài khoản mới
class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _fullNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _agreedTerms = false;
  bool _showTermsError = false;
  String? _formError;

  @override
  void dispose() {
    _fullNameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  void _onSignupPressed() {
    if (!_agreedTerms) {
      setState(() => _showTermsError = true);
      return;
    }

    if (_formKey.currentState?.validate() ?? false) {
      context.read<AuthBloc>().add(
        AuthSignUpSubmitted(
          fullName: _fullNameController.text.trim(),
          email: _emailController.text.trim(),
          password: _passwordController.text,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: BlocConsumer<AuthBloc, AuthState>(
          listener: (context, state) {
            if (state is AuthFailureState) {
              if (ModalRoute.isCurrentOf(context) != false) {
                setState(() => _formError = state.message);
              }
            } else if (state is AuthAuthenticated) {
              // SDK và yêu cầu kiểm tra phiên có thể cùng xác nhận đăng nhập.
              Navigator.of(context).popUntil((route) => route.isFirst);
            }
          },
          builder: (context, state) {
            if (state is AuthEmailVerificationRequired) {
              return _buildVerificationPending(context, state);
            }
            final isLoading = state is AuthLoading;

            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
              child: Form(
                key: _formKey,
                onChanged: () {
                  if (_formError != null) setState(() => _formError = null);
                },
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Nút mũi tên quay lại (<-)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Transform.translate(
                        offset: const Offset(-12, 0),
                        child: IconButton(
                          constraints: const BoxConstraints(
                            minWidth: 48,
                            minHeight: 48,
                          ),
                          icon: Icon(
                            Icons.arrow_back_rounded,
                            color: Theme.of(context).colorScheme.onSurface,
                            size: 24,
                          ),
                          onPressed: () => Navigator.pop(context),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Tạo tài khoản',
                      style: AppTypography.h1.copyWith(
                        fontSize: 26,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Bắt đầu quản lý công việc cùng đội ngũ.',
                      style: AppTypography.bodySmall.copyWith(
                        fontSize: 14,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Ô nhập Họ và tên
                    AuthTextField(
                      controller: _fullNameController,
                      label: 'Họ và tên',
                      hintText: 'Nhập họ và tên của bạn',
                      prefixIcon: Icons.person_outline,
                      validator: AuthValidators.validateFullName,
                      fillColor: Theme.of(context).colorScheme.surface,
                      borderColor: Theme.of(context).colorScheme.outlineVariant,
                      textColor: Theme.of(context).colorScheme.onSurface,
                      labelColor: Theme.of(context)
                          .colorScheme
                          .onSurfaceVariant,
                      hintColor: Theme.of(context).colorScheme.onSurfaceVariant,
                      prefixIconColor: Theme.of(context)
                          .colorScheme
                          .onSurfaceVariant,
                    ),
                    const SizedBox(height: 18),

                    // Ô nhập Email
                    AuthTextField(
                      controller: _emailController,
                      label: 'Email',
                      hintText: 'Nhập địa chỉ email',
                      prefixIcon: Icons.email_outlined,
                      keyboardType: TextInputType.emailAddress,
                      validator: AuthValidators.validateEmail,
                      fillColor: Theme.of(context).colorScheme.surface,
                      borderColor: Theme.of(context).colorScheme.outlineVariant,
                      textColor: Theme.of(context).colorScheme.onSurface,
                      labelColor: Theme.of(context)
                          .colorScheme
                          .onSurfaceVariant,
                      hintColor: Theme.of(context).colorScheme.onSurfaceVariant,
                      prefixIconColor: Theme.of(context)
                          .colorScheme
                          .onSurfaceVariant,
                    ),
                    const SizedBox(height: 18),

                    // Ô nhập Mật khẩu
                    AuthPasswordField(
                      controller: _passwordController,
                      label: 'MẬT KHẨU',
                      hintText: 'Tối thiểu 8 ký tự, gồm hoa, thường, số, ký tự đặc biệt',
                      validator: AuthValidators.validateNewPassword,
                      prefixIcon: Icons.lock_outline,
                    ),
                    const SizedBox(height: 18),

                    // Ô nhập Nhập lại mật khẩu
                    AuthPasswordField(
                      controller: _confirmPasswordController,
                      label: 'NHẬP LẠI MẬT KHẨU',
                      hintText: 'Nhập lại mật khẩu vừa tạo',
                      validator: (val) =>
                          AuthValidators.validateConfirmNewPassword(
                            val,
                            _passwordController.text,
                          ),
                      prefixIcon: Icons.lock_outline,
                    ),
                    const SizedBox(height: 16),

                    // Đồng ý điều khoản sử dụng
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: 24,
                          height: 24,
                          child: Checkbox(
                            value: _agreedTerms,
                            activeColor: Theme.of(context).colorScheme.primary,
                            checkColor: Theme.of(context).colorScheme.onPrimary,
                            side: BorderSide(
                              color: Theme.of(context)
                                  .colorScheme
                                  .outlineVariant,
                              width: 1.2,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(4),
                            ),
                            onChanged: (val) {
                              setState(() {
                                _agreedTerms = val ?? false;
                                if (_agreedTerms) _showTermsError = false;
                              });
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Tôi đồng ý với Điều khoản dịch vụ & Chính sách bảo mật',
                            style: AppTypography.bodySmall.copyWith(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),

                    if (_showTermsError)
                      const AuthFormError(
                        'Vui lòng đồng ý với Điều khoản dịch vụ.',
                      ),
                    if (_formError case final message? when !isLoading)
                      AuthFormError(message),
                    // Nút gửi biểu mẫu đăng ký
                    Container(
                      height: 52,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF1460EF), Color(0xFF0D47A1)],
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                        ),
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [
                          BoxShadow(
                            color: Theme.of(context).colorScheme.primary
                                .withValues(alpha: 0.3),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: isLoading ? null : _onSignupPressed,
                          child: Center(
                            child: isLoading
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                        Colors.white,
                                      ),
                                    ),
                                  )
                                : Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(
                                        'Đăng ký tài khoản',
                                        style: AppTypography.button.copyWith(
                                          fontSize: 15,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      const Icon(
                                        Icons.arrow_forward,
                                        color: Colors.white,
                                        size: 18,
                                      ),
                                    ],
                                  ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 28),

                    // Chân trang chuyển sang đăng nhập
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'Đã có tài khoản? ',
                          style: AppTypography.bodySmall.copyWith(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                            fontSize: 13,
                          ),
                        ),
                        GestureDetector(
                          onTap: () => Navigator.pop(context),
                          child: Text(
                            'Đăng nhập',
                            style: AppTypography.bodySmall.copyWith(
                              color: Theme.of(context).colorScheme.secondary,
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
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

  Widget _buildVerificationPending(
    BuildContext context,
    AuthEmailVerificationRequired state,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final successColor = AppTheme.successOf(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: successColor.withValues(alpha: 0.15),
                shape: BoxShape.circle,
                border: Border.all(
                  color: successColor.withValues(alpha: 0.3),
                ),
              ),
              child: Icon(
                Icons.mark_email_unread_outlined,
                color: successColor,
                size: 32,
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Xác minh địa chỉ email',
            textAlign: TextAlign.center,
            style: AppTypography.h1.copyWith(
              fontSize: 24,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Chúng tôi đã gửi liên kết xác minh tới ${state.email}. '
            'Vui lòng mở hộp thư (kể cả thư rác) và nhấn vào liên kết để kích hoạt tài khoản.',
            textAlign: TextAlign.center,
            style: AppTypography.bodySmall.copyWith(
              color: scheme.onSurfaceVariant,
              fontSize: 14,
              height: 1.5,
            ),
          ),
          if (state.infoMessage case final info?) ...[
            const SizedBox(height: 16),
            Text(
              info,
              textAlign: TextAlign.center,
              style: AppTypography.bodySmall.copyWith(
                color: successColor,
                fontSize: 13,
              ),
            ),
          ],
          if (state.errorMessage case final error?) ...[
            const SizedBox(height: 16),
            AuthFormError(error),
          ],
          const SizedBox(height: 28),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: state.resending
                ? null
                : () => context.read<AuthBloc>().add(
                    AuthResendVerificationRequested(state.email),
                  ),
            child: state.resending
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Gửi lại email xác minh'),
          ),
          const SizedBox(height: 12),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: scheme.primary,
              foregroundColor: scheme.onPrimary,
              minimumSize: const Size.fromHeight(50),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () => Navigator.pop(context),
            child: const Text('Quay lại Đăng nhập'),
          ),
        ],
      ),
    );
  }
}

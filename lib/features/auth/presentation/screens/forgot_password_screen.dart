import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../widgets/auth_form_error.dart';

import '../../../../core/theme/app_typography.dart';
import '../validation/auth_validators.dart';
import '../bloc/auth_bloc.dart';
import '../bloc/auth_event.dart';
import '../bloc/auth_state.dart';
import '../widgets/auth_text_field.dart';
import 'reset_password_screen.dart';

// Màn hình Quên mật khẩu và xác minh mã OTP
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _otpFormKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _otpController = TextEditingController();
  bool _submitted = false;
  bool _resentNotice = false;
  String? _formError;

  @override
  void dispose() {
    _emailController.dispose();
    _otpController.dispose();
    super.dispose();
  }

  void _onSubmit() {
    if (_formKey.currentState?.validate() ?? false) {
      setState(() {
        _formError = null;
        _resentNotice = false;
      });
      context.read<AuthBloc>().add(
        AuthForgotPasswordSubmitted(_emailController.text.trim()),
      );
    }
  }

  void _onVerifyOtp() {
    if (_otpFormKey.currentState?.validate() ?? false) {
      setState(() => _formError = null);
      context.read<AuthBloc>().add(
        AuthRecoveryOtpSubmitted(
          email: _emailController.text.trim(),
          otp: _otpController.text.trim(),
        ),
      );
    }
  }

  void _onResendOtp() {
    setState(() {
      _formError = null;
      _resentNotice = true;
    });
    context.read<AuthBloc>().add(
      AuthForgotPasswordSubmitted(_emailController.text.trim()),
    );
  }

  String? _validateOtp(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return 'Vui lòng nhập mã xác nhận (OTP).';
    if (!RegExp(r'^\d{6,8}$').hasMatch(trimmed)) {
      return 'Mã xác nhận phải gồm từ 6 đến 8 chữ số.';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_rounded,
            color: Theme.of(context).colorScheme.onSurface,
            size: 22,
          ),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SafeArea(
        child: BlocConsumer<AuthBloc, AuthState>(
          listener: (context, state) {
            if (state is AuthFailureState) {
              if (ModalRoute.isCurrentOf(context) != false) {
                setState(() {
                  _formError = state.message;
                  _resentNotice = false;
                });
              }
            } else if (state is AuthForgotPasswordSuccess) {
              setState(() {
                _submitted = true;
                _formError = null;
              });
            } else if (state is AuthRecoveryOtpVerified) {
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (_) => const ResetPasswordScreen()),
              );
            }
          },
          builder: (context, state) {
            final isLoading = state is AuthLoading;

            if (_submitted) {
              return SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 20,
                ),
                child: Form(
                  key: _otpFormKey,
                  onChanged: () {
                    if (_formError != null) setState(() => _formError = null);
                  },
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(
                            color: AppTheme.successOf(context)
                                .withValues(alpha: 0.15),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: AppTheme.successOf(context)
                                  .withValues(alpha: 0.3),
                            ),
                          ),
                          child: Icon(
                            Icons.mark_email_read_outlined,
                            color: AppTheme.successOf(context),
                            size: 32,
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        'Nhập mã xác nhận (OTP)',
                        textAlign: TextAlign.center,
                        style: AppTypography.h1.copyWith(
                          fontSize: 24,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Mã xác nhận đã được gửi đến',
                        textAlign: TextAlign.center,
                        style: AppTypography.bodySmall.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontSize: 14,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _emailController.text.trim(),
                        textAlign: TextAlign.center,
                        style: AppTypography.bodySmall.copyWith(
                          color: Theme.of(context).colorScheme.onSurface,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Vui lòng kiểm tra hộp thư và nhập mã 8 chữ số bên dưới.',
                        textAlign: TextAlign.center,
                        style: AppTypography.bodySmall.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontSize: 13.5,
                          height: 1.45,
                        ),
                      ),
                      if (_resentNotice && !isLoading) ...[
                        const SizedBox(height: 12),
                        Text(
                          'Đã gửi lại mã xác nhận. Vui lòng kiểm tra hộp thư đến hoặc thư rác.',
                          textAlign: TextAlign.center,
                          style: AppTypography.bodySmall.copyWith(
                            color: AppTheme.successOf(context),
                            fontSize: 13,
                          ),
                        ),
                      ],
                      const SizedBox(height: 24),
                      AuthTextField(
                        controller: _otpController,
                        label: 'Mã xác nhận (OTP)',
                        hintText: 'Nhập mã 8 chữ số',
                        prefixIcon: Icons.pin_outlined,
                        keyboardType: TextInputType.number,
                        validator: _validateOtp,
                        fillColor: Theme.of(context).colorScheme.surface,
                        borderColor:
                            Theme.of(context).colorScheme.outlineVariant,
                        textColor: Theme.of(context).colorScheme.onSurface,
                        labelColor:
                            Theme.of(context).colorScheme.onSurfaceVariant,
                        hintColor:
                            Theme.of(context).colorScheme.onSurfaceVariant,
                        prefixIconColor:
                            Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(height: 20),
                      if (_formError case final message? when !isLoading)
                        AuthFormError(message),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor:
                              Theme.of(context).colorScheme.primary,
                          foregroundColor:
                              Theme.of(context).colorScheme.onPrimary,
                          minimumSize: const Size.fromHeight(50),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: isLoading ? null : _onVerifyOtp,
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
                            : const Text('Xác nhận mã'),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          TextButton(
                            onPressed: isLoading ? null : _onResendOtp,
                            child: const Text('Gửi lại mã'),
                          ),
                          TextButton(
                            onPressed: isLoading
                                ? null
                                : () => setState(() {
                                    _submitted = false;
                                    _formError = null;
                                    _resentNotice = false;
                                    _otpController.clear();
                                  }),
                            child: const Text('Đổi email'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }

            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              child: Form(
                key: _formKey,
                onChanged: () {
                  if (_formError != null) setState(() => _formError = null);
                },
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Đặt lại mật khẩu',
                      style: AppTypography.h1.copyWith(
                        fontSize: 26,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Nhập email đăng ký của bạn để nhận mã xác nhận (OTP) đặt lại mật khẩu.',
                      style: AppTypography.bodySmall.copyWith(
                        fontSize: 14,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 32),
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
                    const SizedBox(height: 24),
                    if (_formError case final message? when !isLoading)
                      AuthFormError(message),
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
                          onTap: isLoading ? null : _onSubmit,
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
                                : Text(
                                    'Gửi mã xác nhận',
                                    style: AppTypography.button,
                                  ),
                          ),
                        ),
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

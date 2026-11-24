import '../widgets/auth_password_field.dart';

import 'package:flutter/material.dart';

import '../../../../core/widgets/app_snack_bar.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../widgets/auth_form_error.dart';

import '../../../../core/theme/app_typography.dart';
import '../validation/auth_validators.dart';
import '../bloc/auth_bloc.dart';
import '../bloc/auth_event.dart';
import '../bloc/auth_state.dart';
import '../../../../core/widgets/kanban_logo.dart';

// Màn hình Đặt lại mật khẩu mới
class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({super.key});

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  String? _formError;
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  @override
  void dispose() {
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  void _onSubmit() {
    if (_formKey.currentState?.validate() ?? false) {
      context.read<AuthBloc>().add(
        AuthUpdatePasswordSubmitted(_newPasswordController.text),
      );
    }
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
          ),
          onPressed: () {
            if (Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            }
          },
        ),
      ),
      body: SafeArea(
        child: BlocConsumer<AuthBloc, AuthState>(
          listener: (context, state) {
            if (state is AuthUpdatePasswordSuccess) {
              showAppSnackBarOn(
                ScaffoldMessenger.of(context),
                'Đặt lại mật khẩu thành công. Vui lòng đăng nhập bằng mật khẩu mới.',
                kind: AppSnackBarKind.success,
              );
              // Đăng xuất phiên làm việc hiện tại để bắt buộc người dùng đăng nhập lại bằng mật khẩu mới
              context.read<AuthBloc>().add(const AuthLogoutRequested());
              if (Navigator.of(context).canPop()) {
                Navigator.of(context).pop();
              }
            } else if (state is AuthFailureState) {
              if (ModalRoute.isCurrentOf(context) != false) {
                setState(() => _formError = state.message);
              }
            }
          },
          builder: (context, state) {
            final isLoading = state is AuthLoading;

            return Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 16,
                ),
                child: Form(
                  key: _formKey,
                  onChanged: () {
                    if (_formError != null) setState(() => _formError = null);
                  },
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Biểu tượng Logo thương hiệu KBoard
                      const Center(child: KanbanLogo(size: 64)),
                      const SizedBox(height: 16),

                      // Tiêu đề màn hình
                      Text(
                        'Đặt lại mật khẩu mới',
                        textAlign: TextAlign.center,
                        style: AppTypography.h1.copyWith(
                          fontSize: 24,
                          letterSpacing: -0.5,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 32),

                      // Trường Mật khẩu mới
                      AuthPasswordField(
                        controller: _newPasswordController,
                        label: 'MẬT KHẨU MỚI',
                        hintText:
                            'Tối thiểu 8 ký tự, gồm hoa, thường, số, ký tự đặc biệt',
                        validator: AuthValidators.validateNewPassword,
                        prefixIcon: Icons.lock_outline_rounded,
                      ),
                      const SizedBox(height: 20),

                      // Trường Xác nhận mật khẩu
                      AuthPasswordField(
                        controller: _confirmPasswordController,
                        label: 'XÁC NHẬN MẬT KHẨU',
                        hintText: 'Nhập lại mật khẩu mới',
                        validator: (value) =>
                            AuthValidators.validateConfirmNewPassword(
                              value,
                              _newPasswordController.text,
                            ),
                        prefixIcon: Icons.lock_reset_rounded,
                      ),
                      const SizedBox(height: 32),

                      // Nút Cập nhật mật khẩu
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
                                        valueColor:
                                            AlwaysStoppedAnimation<Color>(
                                              Colors.white,
                                            ),
                                      ),
                                    )
                                  : Text(
                                      'Cập nhật mật khẩu',
                                      style: AppTypography.button.copyWith(
                                        fontSize: 15,
                                        color: Colors.white,
                                      ),
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

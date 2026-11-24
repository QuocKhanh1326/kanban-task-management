import '../widgets/auth_social_button.dart';
import '../widgets/auth_password_field.dart';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/theme/app_typography.dart';
import '../widgets/auth_form_error.dart';
import '../validation/auth_validators.dart';
import '../bloc/auth_bloc.dart';
import '../bloc/auth_event.dart';
import '../bloc/auth_state.dart';
import '../widgets/auth_text_field.dart';
import '../widgets/social_auth_icons.dart';
import '../../../../core/widgets/kanban_logo.dart';
import 'forgot_password_screen.dart';
import 'signup_screen.dart';

// Màn hình Đăng nhập
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  static const _appleLoginEnabled = bool.fromEnvironment('ENABLE_APPLE_LOGIN');

  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  String? _activeOAuth;
  String? _credentialsError;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _onLoginPressed() {
    if (_formKey.currentState?.validate() ?? false) {
      context.read<AuthBloc>().add(
        AuthLoginSubmitted(
          email: _emailController.text.trim(),
          password: _passwordController.text,
        ),
      );
    }
  }

  void _onSocialPressed(String provider, AuthEvent event) {
    setState(() {
      _activeOAuth = provider;
      _credentialsError = null;
    });
    context.read<AuthBloc>().add(event);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: BlocConsumer<AuthBloc, AuthState>(
          listener: (context, state) {
            if (state is! AuthLoading && _activeOAuth != null) {
              setState(() {
                _activeOAuth = null;
              });
            }

            if (state is AuthFailureState &&
                ModalRoute.isCurrentOf(context) != false) {
              setState(() => _credentialsError = state.message);
            }
          },
          builder: (context, state) {
            final isLoading = state is AuthLoading;

            return Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 20,
                ),
                child: Form(
                  key: _formKey,
                  onChanged: () {
                    if (_credentialsError != null) {
                      setState(() => _credentialsError = null);
                    }
                  },
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Tiêu đề Logo và Thương hiệu
                      const Center(child: KanbanLogo(size: 64)),
                      const SizedBox(height: 16),
                      Text(
                        'KBoard',
                        textAlign: TextAlign.center,
                        style: AppTypography.h1.copyWith(
                          fontSize: 26,
                          letterSpacing: -0.5,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Quản lý công việc',
                        textAlign: TextAlign.center,
                        style: AppTypography.bodySmall.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 36),

                      // Ô nhập Email
                      AuthTextField(
                        controller: _emailController,
                        label: 'Email',
                        hintText: 'Nhập địa chỉ email',
                        prefixIcon: Icons.email_outlined,
                        keyboardType: TextInputType.emailAddress,
                        validator: AuthValidators.validateEmail,
                        fillColor: Theme.of(context).colorScheme.surface,
                        borderColor: Theme.of(context)
                            .colorScheme
                            .outlineVariant,
                        textColor: Theme.of(context).colorScheme.onSurface,
                        labelColor: Theme.of(context)
                            .colorScheme
                            .onSurfaceVariant,
                        hintColor: Theme.of(context)
                            .colorScheme
                            .onSurfaceVariant,
                        prefixIconColor: Theme.of(context)
                            .colorScheme
                            .onSurfaceVariant,
                      ),
                      const SizedBox(height: 18),

                      // Ô nhập Mật khẩu
                      AuthPasswordField(
                        controller: _passwordController,
                        label: 'MẬT KHẨU',
                        hintText: 'Nhập mật khẩu của bạn',
                        validator: AuthValidators.validatePassword,
                        prefixIcon: Icons.lock_outline,
                        labelTrailing: GestureDetector(
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const ForgotPasswordScreen(),
                              ),
                            );
                          },
                          child: Text(
                            'Quên mật khẩu?',
                            style: AppTypography.bodySmall.copyWith(
                              color: Theme.of(context).colorScheme.secondary,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                      if (_credentialsError case final message? when !isLoading)
                        AuthFormError(message),
                      const SizedBox(height: 24),

                      // Nút Đăng nhập chính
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
                            onTap: isLoading ? null : _onLoginPressed,
                            child: Center(
                              child: (isLoading && _activeOAuth == null)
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
                                  : Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Text(
                                          'Đăng nhập',
                                          style: AppTypography.button.copyWith(
                                            fontSize: 15,
                                            color: Colors.white,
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

                      // Thanh ngăn cách "HOẶC TIẾP TỤC VỚI"
                      Row(
                        children: [
                          Expanded(
                            child: Divider(
                              color: Theme.of(context)
                                  .colorScheme
                                  .outlineVariant,
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Text(
                              'HOẶC TIẾP TỤC VỚI',
                              style: AppTypography.label.copyWith(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                                fontSize: 10,
                                letterSpacing: 0.8,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Divider(
                              color: Theme.of(context)
                                  .colorScheme
                                  .outlineVariant,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),

                      // Các phương thức đăng nhập đã bật.
                      Row(
                        children: [
                          Expanded(
                            child: AuthSocialButton(
                              label: 'Google',
                              icon: const GoogleLogoWidget(size: 18),
                              onPressed: isLoading
                                  ? null
                                  : () => _onSocialPressed(
                                      'google',
                                      const AuthGoogleSignInRequested(),
                                    ),
                              showProgress:
                                  isLoading && _activeOAuth == 'google',
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: AuthSocialButton(
                              label: 'Facebook',
                              icon: const Icon(
                                Icons.facebook,
                                size: 18,
                                color: Color(0xFF0866FF),
                              ),
                              onPressed: isLoading
                                  ? null
                                  : () => _onSocialPressed(
                                      'facebook',
                                      const AuthFacebookSignInRequested(),
                                    ),
                              showProgress:
                                  isLoading && _activeOAuth == 'facebook',
                            ),
                          ),
                        ],
                      ),
                      if (_appleLoginEnabled) ...[
                        const SizedBox(height: 12),
                        AuthSocialButton(
                          label: 'Apple',
                          icon: AppleLogoWidget(
                            size: 18,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                          onPressed: isLoading
                              ? null
                              : () => _onSocialPressed(
                                  'apple',
                                  const AuthAppleSignInRequested(),
                                ),
                          showProgress: isLoading && _activeOAuth == 'apple',
                        ),
                      ],
                      const SizedBox(height: 32),

                      // Liên kết chuyển sang Đăng ký
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'Chưa có tài khoản? ',
                            style: AppTypography.bodySmall.copyWith(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                              fontSize: 13,
                            ),
                          ),
                          GestureDetector(
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const SignupScreen(),
                                ),
                              );
                            },
                            child: Text(
                              'Đăng ký ngay',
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
              ),
            );
          },
        ),
      ),
    );
  }
}

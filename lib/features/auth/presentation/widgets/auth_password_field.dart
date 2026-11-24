import 'package:flutter/material.dart';

import 'auth_text_field.dart';

/// Giữ trạng thái ẩn mật khẩu tại trường nhập; biểu mẫu sở hữu controller.
class AuthPasswordField extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final String hintText;
  final FormFieldValidator<String>? validator;
  final IconData prefixIcon;
  final Widget? labelTrailing;

  const AuthPasswordField({
    super.key,
    required this.controller,
    required this.label,
    required this.hintText,
    required this.validator,
    this.prefixIcon = Icons.lock_outline,
    this.labelTrailing,
  });

  @override
  State<AuthPasswordField> createState() => _AuthPasswordFieldState();
}

class _AuthPasswordFieldState extends State<AuthPasswordField> {
  bool _obscureText = true;

  @override
  Widget build(BuildContext context) => AuthTextField(
    controller: widget.controller,
    label: widget.label,
    hintText: widget.hintText,
    validator: widget.validator,
    prefixIcon: widget.prefixIcon,
    labelTrailing: widget.labelTrailing,
    obscureText: _obscureText,
    suffixIcon: IconButton(
      icon: Icon(
        _obscureText
            ? Icons.visibility_off_outlined
            : Icons.visibility_outlined,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
        size: 20,
      ),
      onPressed: () => setState(() => _obscureText = !_obscureText),
    ),
    fillColor: Theme.of(context).colorScheme.surface,
    borderColor: Theme.of(context).colorScheme.outlineVariant,
    textColor: Theme.of(context).colorScheme.onSurface,
    labelColor: Theme.of(context).colorScheme.onSurfaceVariant,
    hintColor: Theme.of(context).colorScheme.onSurfaceVariant,
    prefixIconColor: Theme.of(context).colorScheme.onSurfaceVariant,
  );
}

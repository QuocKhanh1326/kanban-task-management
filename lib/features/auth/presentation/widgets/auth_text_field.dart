import 'package:flutter/material.dart';

import '../../../../core/theme/app_typography.dart';

// Ô nhập liệu dùng chung cho biểu mẫu xác thực
class AuthTextField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String hintText;
  final IconData prefixIcon;
  final bool obscureText;
  final Widget? suffixIcon;
  final Widget? labelTrailing;
  final TextInputType keyboardType;
  final String? Function(String?)? validator;
  final Color? fillColor;
  final Color? borderColor;
  final Color? textColor;
  final Color? labelColor;
  final Color? hintColor;
  final Color? prefixIconColor;

  const AuthTextField({
    super.key,
    required this.controller,
    required this.label,
    required this.hintText,
    required this.prefixIcon,
    this.obscureText = false,
    this.suffixIcon,
    this.labelTrailing,
    this.keyboardType = TextInputType.text,
    this.validator,
    this.fillColor,
    this.borderColor,
    this.textColor,
    this.labelColor,
    this.hintColor,
    this.prefixIconColor,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveBorderColor =
        borderColor ?? Theme.of(context).colorScheme.outlineVariant;
    final effectiveFillColor =
        fillColor ?? Theme.of(context).colorScheme.surface;

    final labelWidget = Text(
      label.toUpperCase(),
      style: AppTypography.label.copyWith(
        color: labelColor ?? Theme.of(context).colorScheme.onSurfaceVariant,
        letterSpacing: 0.8,
        fontSize: 11,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (labelTrailing == null)
          labelWidget
        else
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [labelWidget, labelTrailing!],
          ),
        const SizedBox(height: 6),
        TextFormField(
          controller: controller,
          obscureText: obscureText,
          keyboardType: keyboardType,
          validator: validator,
          style: AppTypography.bodyMedium.copyWith(
            color: textColor ?? Theme.of(context).colorScheme.onSurface,
          ),
          decoration: InputDecoration(
            hintText: hintText,
            errorMaxLines: 2,
            hintStyle: AppTypography.bodyMedium.copyWith(
              color:
                  hintColor ?? Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            prefixIcon: Icon(
              prefixIcon,
              color:
                  prefixIconColor ??
                  Theme.of(context).colorScheme.onSurfaceVariant,
              size: 20,
            ),
            suffixIcon: suffixIcon,
            filled: true,
            fillColor: effectiveFillColor,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 14,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: effectiveBorderColor, width: 1),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: effectiveBorderColor, width: 1),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color: Theme.of(context).colorScheme.primary,
                width: 1.5,
              ),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color: Theme.of(context).colorScheme.error,
                width: 1,
              ),
            ),
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color: Theme.of(context).colorScheme.error,
                width: 1.5,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

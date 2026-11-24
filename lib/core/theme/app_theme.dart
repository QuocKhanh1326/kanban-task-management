import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_colors.dart';
import 'app_typography.dart';

// Hai chủ đề dùng chung cấu trúc, chỉ thay các màu ngữ nghĩa.
class AppTheme {
  AppTheme._();

  static ThemeData get lightTheme => _build(Brightness.light);
  static ThemeData get darkTheme => _build(Brightness.dark);

  static Color onColor(Color background) =>
      background.computeLuminance() > 0.179 ? Colors.black : Colors.white;

  static Color warningOf(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? const Color(0xFFFBBF24)
      : const Color(0xFF92400E);

  static SystemUiOverlayStyle overlayOf(BuildContext context) =>
      Theme.of(context).appBarTheme.systemOverlayStyle ??
      (Theme.of(context).brightness == Brightness.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark);

  static Color successOf(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? const Color(0xFF34D399)
      : const Color(0xFF047857);

  static ThemeData _build(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final background = dark ? AppDarkColors.background : AppColors.background;
    final surface = dark ? AppDarkColors.surface : AppColors.surface;
    final elevated = dark
        ? AppDarkColors.surfaceElevated
        : AppColors.surfaceElevated;
    final input = dark
        ? AppDarkColors.inputBackground
        : AppColors.inputBackground;
    final text = dark ? AppDarkColors.textPrimary : AppColors.textPrimary;
    final secondaryText = dark
        ? AppDarkColors.textSecondary
        : AppColors.textSecondary;
    final border = dark ? AppDarkColors.border : AppColors.border;
    final action = dark ? AppDarkColors.primaryLight : AppColors.primary;
    final error = dark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C);
    final scheme =
        ColorScheme.fromSeed(
          seedColor: AppColors.primary,
          brightness: brightness,
        ).copyWith(
          primary: action,
          onPrimary: dark ? AppDarkColors.background : Colors.white,
          secondary: action,
          onSecondary: dark ? AppDarkColors.background : Colors.white,
          surface: surface,
          onSurface: text,
          onSurfaceVariant: secondaryText,
          surfaceContainerLowest: background,
          surfaceContainerLow: input,
          surfaceContainer: surface,
          surfaceContainerHigh: elevated,
          surfaceContainerHighest: elevated,
          outline: secondaryText,
          outlineVariant: border,
          error: error,
          onError: dark ? const Color(0xFF450A0A) : Colors.white,
          inverseSurface: text,
          onInverseSurface: surface,
          inversePrimary: dark ? AppColors.primary : AppColors.primaryLight,
          surfaceTint: Colors.transparent,
        );
    final base = ThemeData(useMaterial3: true, colorScheme: scheme);
    final typography = base.textTheme
        .apply(bodyColor: text, displayColor: text)
        .copyWith(
          headlineLarge: AppTypography.h1.copyWith(color: text),
          headlineMedium: AppTypography.h2.copyWith(color: text),
          titleMedium: AppTypography.h3.copyWith(color: text),
          bodyLarge: AppTypography.bodyLarge.copyWith(color: text),
          bodyMedium: AppTypography.bodyMedium.copyWith(color: text),
          bodySmall: AppTypography.bodySmall.copyWith(color: secondaryText),
          labelMedium: AppTypography.label.copyWith(color: secondaryText),
        );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );
    final overlay =
        (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
            .copyWith(
              statusBarColor: Colors.transparent,
              systemNavigationBarColor: background,
              systemNavigationBarIconBrightness: dark
                  ? Brightness.light
                  : Brightness.dark,
            );
    OutlineInputBorder inputBorder(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: color, width: width),
        );
    return base.copyWith(
      scaffoldBackgroundColor: background,
      primaryColor: AppColors.primary,
      textTheme: typography,
      iconTheme: IconThemeData(color: secondaryText),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: action,
        selectionColor: action.withValues(alpha: 0.25),
        selectionHandleColor: action,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: surface,
        foregroundColor: text,
        elevation: 0,
        centerTitle: true,
        scrolledUnderElevation: 0,
        systemOverlayStyle: overlay,
        iconTheme: IconThemeData(color: text),
        titleTextStyle: TextStyle(
          color: text,
          fontSize: 16,
          fontWeight: FontWeight.bold,
        ),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shape: shape.copyWith(side: BorderSide(color: border)),
        margin: EdgeInsets.zero,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: input,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        hintStyle: AppTypography.bodyMedium.copyWith(color: secondaryText),
        labelStyle: AppTypography.label.copyWith(color: secondaryText),
        prefixIconColor: secondaryText,
        suffixIconColor: secondaryText,
        border: inputBorder(border),
        enabledBorder: inputBorder(border),
        focusedBorder: inputBorder(action, 1.5),
        errorBorder: inputBorder(error),
        focusedErrorBorder: inputBorder(error, 1.5),
        errorStyle: AppTypography.bodySmall.copyWith(color: error),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(50),
          shape: shape,
          textStyle: AppTypography.button,
          elevation: 0,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: action),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: action,
          side: BorderSide(color: border),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        modalBackgroundColor: surface,
        surfaceTintColor: Colors.transparent,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        textStyle: typography.bodyMedium,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: text,
        contentTextStyle: typography.bodyMedium?.copyWith(color: surface),
        actionTextColor: scheme.inversePrimary,
      ),
      dividerTheme: DividerThemeData(color: border, thickness: 1, space: 1),
    );
  }
}

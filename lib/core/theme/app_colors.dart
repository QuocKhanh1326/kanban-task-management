import 'package:flutter/material.dart';

// Bảng mã màu giao diện Sáng mặc định của ứng dụng
class AppColors {
  AppColors._();

  // Màu nền chính của ứng dụng (Slate 50)
  static const Color background = Color(0xFFF8FAFC);

  // Mau be mat cho container, card, modal va bottom sheet (White)
  static const Color surface = Color(0xFFFFFFFF);

  // Mau be mat noi bat cho column Kanban, header, input field (Slate 100)
  static const Color surfaceElevated = Color(0xFFF1F5F9);

  // Mau be mat cho input field (Slate 100)
  static const Color inputBackground = Color(0xFFF1F5F9);

  // Mau duong vien ngan cach chuan (Slate 200)
  static const Color border = Color(0xFFE2E8F0);

  // Mau thuong hieu chinh (Electric Blue cong nghe dong bo Logo K)
  static const Color primary = Color(0xFF1460EF);
  static const Color primaryLight = Color(0xFF399BFF);
  static const Color primaryDark = Color(0xFF0D47A1);

  // Mau chu
  static const Color textPrimary = Color(0xFF0F172A); // Slate 900
  static const Color textSecondary = Color(0xFF475569); // Slate 600
  static const Color textMuted = Color(0xFF94A3B8); // Slate 400

  // Màu trạng thái công việc và mức độ ưu tiên
  static const Color statusUrgent = Color(0xFFEF4444);
  static const Color statusHigh = Color(0xFFF97316);
  static const Color statusMedium = Color(0xFFF59E0B);
  static const Color statusLow = Color(0xFF3B82F6);
  static const Color statusDone = Color(0xFF10B981);

  // Mau phan hoi hanh dong
  static const Color error = Color(0xFFEF4444);
  static const Color warning = Color(0xFFF59E0B);
  static const Color success = Color(0xFF10B981);
  static const Color info = Color(0xFF3B82F6);
}

// Hệ màu giao diện Tối
class AppDarkColors {
  AppDarkColors._();

  static const Color background = Color(0xFF0B0F19);
  static const Color surface = Color(0xFF161F30);
  static const Color surfaceElevated = Color(0xFF1E293B);
  static const Color inputBackground = Color(0xFF0F172A);
  static const Color border = Color(0xFF243044);
  static const Color primary = Color(0xFF1460EF);
  static const Color primaryLight = Color(0xFF399BFF);
  static const Color primaryDark = Color(0xFF0D47A1);
  static const Color textPrimary = Color(0xFFF8FAFC);
  static const Color textSecondary = Color(0xFF94A3B8);
  static const Color textMuted = Color(0xFF64748B);
}

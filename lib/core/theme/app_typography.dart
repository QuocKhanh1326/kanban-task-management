import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

// Kiểu chữ Inter kế thừa màu từ chủ đề hoặc ngữ cảnh hiển thị.
class AppTypography {
  AppTypography._();

  // Tiêu đề chính.
  static TextStyle get h1 => GoogleFonts.inter(
    fontSize: 24,
    fontWeight: FontWeight.bold,
    letterSpacing: -0.5,
  );

  static TextStyle get h2 => GoogleFonts.inter(
    fontSize: 20,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.3,
  );

  static TextStyle get h3 =>
      GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.w600);

  // Nội dung.
  static TextStyle get bodyLarge =>
      GoogleFonts.inter(fontSize: 16, fontWeight: FontWeight.normal);

  static TextStyle get bodyMedium =>
      GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.normal);

  static TextStyle get bodySmall =>
      GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.normal);

  // Nhãn thông tin và chú thích.
  static TextStyle get label => GoogleFonts.inter(
    fontSize: 12,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.5,
  );

  static TextStyle get button => GoogleFonts.inter(
    fontSize: 15,
    fontWeight: FontWeight.w600,
    color: Colors.white,
  );

  // Nạp trước các biến thể font Inter thường dùng vào bộ nhớ RAM
  static void preload() {
    try {
      GoogleFonts.inter(fontWeight: FontWeight.bold);
      GoogleFonts.inter(fontWeight: FontWeight.w600);
      GoogleFonts.inter(fontWeight: FontWeight.w500);
      GoogleFonts.inter(fontWeight: FontWeight.normal);
    } catch (_) {
      // Bỏ qua nếu có lỗi
    }
  }
}

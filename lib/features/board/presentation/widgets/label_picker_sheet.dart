import 'package:flutter/material.dart';

// Hàm tiện ích chuyển mã HEX sang Flutter Color
Color parseHexColor(String hex) {
  try {
    final buffer = StringBuffer();
    if (hex.length == 6 || hex.length == 7) buffer.write('ff');
    buffer.write(hex.replaceFirst('#', ''));
    return Color(int.parse(buffer.toString(), radix: 16));
  } catch (_) {
    return const Color(0xFF1460EF);
  }
}

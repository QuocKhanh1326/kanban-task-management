import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/errors/failures.dart';

/// Ngữ cảnh xác thực để chuẩn hóa thông báo lỗi, tránh tiết lộ email có tồn tại hay không.
enum AuthErrorContext { general, login, register, forgotPassword }

/// Ánh xạ ngoại lệ từ Supabase GoTrue sang AuthFailure thân thiện với người dùng.
AuthFailure mapAuthException(
  AuthException e, {
  AuthErrorContext context = AuthErrorContext.general,
}) {
  if (e is AuthRetryableFetchException) {
    return const AuthFailure(
      'Không thể kết nối mạng. Vui lòng kiểm tra kết nối và thử lại.',
    );
  }
  final msg = e.message.toLowerCase();
  final status = e.statusCode;

  if (e.code == 'identity_already_exists' ||
      status == 'identity_already_exists' ||
      msg.contains('identity is already linked') ||
      msg.contains('identity already exists')) {
    return const AuthFailure(
      'Facebook này đã được liên kết với một tài khoản.',
    );
  }
  if (e.code == 'manual_linking_disabled') {
    return const AuthFailure('Tính năng liên kết tài khoản chưa được bật.');
  }

  if (msg.contains('database error saving new user')) {
    return const AuthFailure(
      'Không thể tạo hồ sơ. Nếu dùng Facebook, hãy kiểm tra email đã được '
      'xác minh và cho phép KBoard đọc email, rồi thử lại.',
    );
  }

  // 1. Sai thông tin đăng nhập
  if (status == '400' && msg.contains('invalid login credentials') ||
      msg.contains('invalid login credentials') ||
      msg.contains('invalid credentials') ||
      msg.contains('invalid grant')) {
    return const AuthFailure('Email hoặc mật khẩu không chính xác.');
  }

  // 2. Email chưa xác thực
  if (msg.contains('email not confirmed')) {
    return const AuthFailure(
      'Email chưa được xác thực. Vui lòng kiểm tra hộp thư.',
    );
  }

  // 3. Mật khẩu mới trùng mật khẩu cũ
  if (msg.contains('should be different') ||
      msg.contains('same as old') ||
      msg.contains('same_password')) {
    return const AuthFailure('Mật khẩu mới không được trùng với mật khẩu cũ.');
  }

  // 4. Mật khẩu không đủ độ dài tối thiểu
  if (msg.contains('at least 8 characters')) {
    return const AuthFailure(
      'Mật khẩu mới phải có ít nhất 8 ký tự, gồm chữ hoa, chữ thường, chữ số và ký tự đặc biệt.',
    );
  }
  if (msg.contains('at least 6 characters') ||
      msg.contains('password should be at least')) {
    return const AuthFailure('Mật khẩu phải có ít nhất 6 ký tự.');
  }

  // 5. Mật khẩu quá yếu hoặc bị rò rỉ
  if (msg.contains('pwned')) {
    return const AuthFailure(
      'Mật khẩu này từng bị rò rỉ dữ liệu. Vui lòng chọn mật khẩu khác an toàn hơn.',
    );
  }
  if (msg.contains('weak') || msg.contains('digit')) {
    return const AuthFailure(
      'Mật khẩu quá yếu. Vui lòng dùng ít nhất 8 ký tự gồm chữ hoa, chữ thường, chữ số và ký tự đặc biệt.',
    );
  }

  // 6. Email đã tồn tại trên hệ thống — tránh tiết lộ trực tiếp trong luồng đăng ký công khai
  if (msg.contains('already registered') ||
      msg.contains('already in use') ||
      msg.contains('email_exists') ||
      msg.contains('user already exists')) {
    if (context == AuthErrorContext.register) {
      return const AuthFailure(
        'Không thể hoàn tất đăng ký với email này. Vui lòng kiểm tra hộp thư hoặc thử đăng nhập.',
      );
    }
    return const AuthFailure(
      'Email này không khả dụng. Vui lòng chọn địa chỉ email khác.',
    );
  }

  // 7. Không tìm thấy người dùng — không để lộ sự tồn tại của email
  if (msg.contains('user not found')) {
    return switch (context) {
      AuthErrorContext.login => const AuthFailure(
        'Email hoặc mật khẩu không chính xác.',
      ),
      AuthErrorContext.forgotPassword => const AuthFailure(
        'Không thể gửi yêu cầu lúc này. Vui lòng thử lại sau.',
      ),
      _ => const AuthFailure(
        'Không thể xác thực thông tin tài khoản. Vui lòng kiểm tra lại.',
      ),
    };
  }

  // 8. Phiên làm việc hoặc liên kết phục hồi hết hạn
  if (msg.contains('session missing') ||
      msg.contains('token expired') ||
      msg.contains('invalid token') ||
      msg.contains('link is invalid') ||
      msg.contains('token has expired') ||
      msg.contains('otp expired')) {
    return const AuthFailure(
      'Phiên làm việc hoặc liên kết đã hết hạn. Vui lòng thử lại.',
    );
  }

  // 9. Lỗi hoặc hủy liên kết OAuth (Google, Apple, Facebook)
  if (msg.contains('oauth') ||
      msg.contains('provider not enabled') ||
      msg.contains('cancelled') ||
      msg.contains('canceled') ||
      msg.contains('access_denied')) {
    return const AuthFailure(
      'Không thể đăng nhập bằng tài khoản liên kết. Vui lòng thử lại.',
    );
  }

  // 10. Quá giới hạn tần suất yêu cầu (Rate limit)
  if (msg.contains('rate limit') ||
      msg.contains('too many requests') ||
      status == '429') {
    return const AuthFailure(
      'Quá nhiều yêu cầu. Vui lòng thử lại sau ít phút.',
    );
  }

  // Lỗi mặc định: chuyển đổi an toàn sang tiếng Việt, không để lộ chuỗi tiếng Anh thô ra UI
  return const AuthFailure('Lỗi xác thực tài khoản. Vui lòng thử lại.');
}

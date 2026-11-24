// Lớp tiện ích kiểm tra tính hợp lệ của dữ liệu đầu vào
class AuthValidators {
  AuthValidators._();

  static final _upperRegex = RegExp(r'[A-Z]');
  static final _lowerRegex = RegExp(r'[a-z]');
  static final _digitRegex = RegExp(r'[0-9]');
  static final _specialRegex = RegExp(r'[^a-zA-Z0-9\s]');

  // Kiểm tra định dạng email hợp lệ
  static String? validateEmail(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Vui lòng nhập email.';
    }
    final emailRegex = RegExp(
      r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$',
    );
    if (!emailRegex.hasMatch(value.trim())) {
      return 'Email không đúng định dạng.';
    }
    return null;
  }

  // Kiểm tra mật khẩu đăng nhập (giữ tối thiểu 6 ký tự để tương thích tài khoản cũ)
  static String? validatePassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Vui lòng nhập mật khẩu.';
    }
    if (value.length < 6) {
      return 'Mật khẩu phải có ít nhất 6 ký tự.';
    }
    return null;
  }

  // Kiểm tra mật khẩu mới (Đăng ký, Đổi mật khẩu, Đặt lại mật khẩu) theo SRS FR-01.3:
  // tối thiểu 8 ký tự, gồm chữ hoa, chữ thường, chữ số và ký tự đặc biệt.
  static String? validateNewPassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Vui lòng nhập mật khẩu.';
    }
    if (value.length < 8) {
      return 'Mật khẩu phải có ít nhất 8 ký tự.';
    }
    if (!_upperRegex.hasMatch(value) ||
        !_lowerRegex.hasMatch(value) ||
        !_digitRegex.hasMatch(value) ||
        !_specialRegex.hasMatch(value)) {
      return 'Mật khẩu cần gồm chữ hoa, chữ thường, chữ số và ký tự đặc biệt.';
    }
    return null;
  }

  // Kiểm tra họ tên không được để trống
  static String? validateFullName(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Vui lòng nhập họ và tên.';
    }
    return null;
  }

  // Kiểm tra mật khẩu xác nhận trùng khớp (tương thích các lời gọi cũ)
  static String? validateConfirmPassword(
    String? value,
    String originalPassword,
  ) {
    if (value == null || value.isEmpty) {
      return 'Vui lòng xác nhận mật khẩu.';
    }
    if (value.length < 6) {
      return 'Mật khẩu phải có ít nhất 6 ký tự.';
    }
    if (value != originalPassword) {
      return 'Mật khẩu xác nhận không khớp.';
    }
    return null;
  }

  // Kiểm tra xác nhận mật khẩu mới trùng khớp và đạt chuẩn bảo mật mới
  static String? validateConfirmNewPassword(
    String? value,
    String originalPassword,
  ) {
    if (value == null || value.isEmpty) {
      return 'Vui lòng xác nhận mật khẩu.';
    }
    if (value != originalPassword) {
      return 'Mật khẩu xác nhận không khớp.';
    }
    return validateNewPassword(value);
  }
}

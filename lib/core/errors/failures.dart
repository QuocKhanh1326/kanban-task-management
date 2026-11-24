// Lỗi nghiệp vụ dùng chung, có thể truyền qua Future và Stream.
abstract class Failure implements Exception {
  final String message;
  const Failure(this.message);

  @override
  String toString() => message;
}

// Lỗi xác thực và phiên làm việc.
class AuthFailure extends Failure {
  const AuthFailure(super.message);
}

// Lỗi kết nối máy chủ và mạng.
class ServerFailure extends Failure {
  const ServerFailure([
    super.message = 'Lỗi kết nối tới máy chủ. Vui lòng thử lại.',
  ]);
}

// Lỗi quyền truy cập.
class PermissionFailure extends Failure {
  const PermissionFailure([
    super.message = 'Bạn không có quyền thực hiện thao tác này.',
  ]);
}

// Lỗi dữ liệu không hợp lệ.
class ValidationFailure extends Failure {
  const ValidationFailure(super.message);
}

// Lỗi không tìm thấy bản ghi.
class NotFoundFailure extends Failure {
  const NotFoundFailure([super.message = 'Không tìm thấy dữ liệu yêu cầu.']);
}

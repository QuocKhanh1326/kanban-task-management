abstract class Failure implements Exception {
  final String message;
  const Failure(this.message);

  @override
  String toString() => message;
}

class AuthFailure extends Failure {
  const AuthFailure(super.message);
}

class ServerFailure extends Failure {
  const ServerFailure([
    super.message = 'Lỗi kết nối tới máy chủ. Vui lòng thử lại.',
  ]);
}

class PermissionFailure extends Failure {
  const PermissionFailure([
    super.message = 'Bạn không có quyền thực hiện thao tác này.',
  ]);
}

class ValidationFailure extends Failure {
  const ValidationFailure(super.message);
}

class NotFoundFailure extends Failure {
  const NotFoundFailure([super.message = 'Không tìm thấy dữ liệu yêu cầu.']);
}

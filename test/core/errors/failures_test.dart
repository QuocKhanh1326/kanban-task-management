import 'package:flutter_test/flutter_test.dart';
import 'package:taks_management_kanban/core/errors/failures.dart';

void main() {
  const failures = <Failure>[
    AuthFailure('Phiên đăng nhập đã hết hạn.'),
    ServerFailure('Không thể kết nối máy chủ.'),
    PermissionFailure('Bạn không có quyền truy cập bảng.'),
    ValidationFailure('Tên bảng không được để trống.'),
    NotFoundFailure('Bảng không còn tồn tại.'),
  ];

  test(
    'Lỗi qua Future được bắt như Exception và giữ nguyên thông tin',
    () async {
      for (final failure in failures) {
        Exception? received;
        try {
          await Future<void>.error(failure);
        } on Exception catch (error) {
          received = error;
        }

        expect(received, same(failure));
        expect(received.toString(), failure.message);
      }
    },
  );

  test(
    'Lỗi qua Stream được bắt như Exception và giữ nguyên loại lỗi',
    () async {
      for (final failure in failures) {
        Exception? received;
        try {
          await for (final _ in Stream<void>.error(failure)) {}
        } on Exception catch (error) {
          received = error;
        }

        expect(received, same(failure));
        expect(received, isA<Failure>());
      }
    },
  );
}

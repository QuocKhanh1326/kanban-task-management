import 'package:flutter_test/flutter_test.dart';
import 'package:taks_management_kanban/core/services/uuid_service.dart';

void main() {
  group('Kiểm thử UuidService Client-Side UUID v4', () {
    final uuidV4Regex = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    );

    test('generate sinh chuỗi UUID v4 chuẩn RFC 4122', () {
      final id = UuidService.generate();

      // Kiểm tra độ dài chuẩn 36 ký tự
      expect(id.length, equals(36));

      // Kiểm tra vị trí 4 dấu gạch nối
      expect(id[8], equals('-'));
      expect(id[13], equals('-'));
      expect(id[18], equals('-'));
      expect(id[23], equals('-'));

      // Kiểm tra ký tự định danh phiên bản (version 4)
      expect(id[14], equals('4'));

      // Kiểm tra ký tự biến thể (variant: 8, 9, a, b)
      expect(['8', '9', 'a', 'b'].contains(id[19]), isTrue);

      // Khớp hoàn toàn biểu thức chính quy RFC 4122 v4
      expect(uuidV4Regex.hasMatch(id), isTrue);
    });

    test('isValid xác thực chuẩn xác chuỗi UUID hợp lệ và không hợp lệ', () {
      // Hợp lệ
      final validUuid = UuidService.generate();
      expect(UuidService.isValid(validUuid), isTrue);
      expect(
        UuidService.isValid('c8b8a531-1e9a-4c91-9e73-b3c690226b8d'),
        isTrue,
      );

      // Không hợp lệ: chuỗi rỗng hoặc khoảng trắng
      expect(UuidService.isValid(''), isFalse);
      expect(UuidService.isValid('   '), isFalse);

      // Không hợp lệ: độ dài sai hoặc thiếu gạch nối
      expect(UuidService.isValid('not-a-uuid'), isFalse);
      expect(UuidService.isValid('c8b8a5311e9a4c919e73b3c690226b8d'), isFalse);
      expect(
        UuidService.isValid('c8b8a531-1e9a-4c91-9e73-b3c690226b8d-extra'),
        isFalse,
      );

      // Không hợp lệ: chứa ký tự ngoài hệ cơ số 16
      expect(
        UuidService.isValid('g8b8a531-1e9a-4c91-9e73-b3c690226b8z'),
        isFalse,
      );
    });

    test('Kiểm thử tính duy nhất khi sinh 10.000 mã UUID v4 liên tiếp', () {
      const totalCount = 10000;
      final set = <String>{};

      for (var i = 0; i < totalCount; i++) {
        final id = UuidService.generate();
        set.add(id);
      }

      // Xác nhận 10.000 mã hoàn toàn phân biệt, không trùng lặp
      expect(set.length, equals(totalCount));
    });

    test(
      'Đo lường hiệu năng sinh 10.000 UUID v4 hoàn tất trong thời gian tối ưu',
      () {
        const iterations = 10000;
        final stopwatch = Stopwatch()..start();

        for (var i = 0; i < iterations; i++) {
          UuidService.generate();
        }

        stopwatch.stop();
        // Hiệu năng sinh 10.000 UUID v4 phải dưới 500ms (thực tế thường dưới 50ms)
        expect(stopwatch.elapsedMilliseconds, lessThan(500));
      },
    );
  });
}

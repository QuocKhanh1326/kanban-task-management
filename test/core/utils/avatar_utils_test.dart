import 'package:flutter_test/flutter_test.dart';
import 'package:taks_management_kanban/core/utils/avatar_utils.dart';

void main() {
  group('avatar_utils: extractInitials (Lựa chọn A: Họ + Tên chính)', () {
    test('Họ tên 3 từ trích xuất chữ đầu họ và chữ đầu tên chính', () {
      expect(extractInitials('Nguyễn Quốc Khanh'), equals('NK'));
      expect(extractInitials('Nguyễn Văn A'), equals('NA'));
    });

    test('Họ tên 2 từ trích xuất chữ đầu từ thứ nhất và từ thứ hai', () {
      expect(extractInitials('Quốc Khanh'), equals('QK'));
      expect(extractInitials('John Doe'), equals('JD'));
    });

    test('Tên 1 từ trích xuất chữ cái đầu tiên', () {
      expect(extractInitials('Khanh'), equals('K'));
      expect(extractInitials('An'), equals('A'));
    });

    test('Chuỗi có nhiều khoảng trắng thừa vẫn xử lý chính xác', () {
      expect(extractInitials('   Nguyễn    Quốc    Khanh   '), equals('NK'));
    });

    test('Chuỗi rỗng hoặc null trả về fallback mặc định hoặc tùy biến', () {
      expect(extractInitials(''), equals('U'));
      expect(extractInitials('   '), equals('U'));
      expect(extractInitials(null), equals('U'));
      expect(extractInitials(null, fallback: 'KB'), equals('KB'));
      expect(extractInitials('', fallback: '?'), equals('?'));
    });
  });
}

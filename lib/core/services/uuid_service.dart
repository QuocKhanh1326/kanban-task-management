import 'package:uuid/uuid.dart';

/// Dịch vụ tiện ích sinh và kiểm tra định danh duy nhất (UUID v4) phía máy khách (Client-side).
/// Hỗ trợ gán khóa chính ngoại tuyến trước khi đồng bộ lên máy chủ Supabase.
class UuidService {
  UuidService._();

  static const Uuid _uuid = Uuid();

  /// Sinh chuỗi UUID v4 ngẫu nhiên định dạng chuẩn RFC 4122 (chữ thường, có gạch nối)
  static String generate() => _uuid.v4();

  /// Kiểm tra tính hợp lệ của chuỗi UUID theo chuẩn RFC 4122
  static bool isValid(String uuid) => Uuid.isValidUUID(fromString: uuid);
}

// Hằng số cấu hình kết nối dịch vụ Supabase Backend.
// Bắt buộc truyền qua --dart-define-from-file=.env.json theo từng môi trường (dev/staging/prod).
class SupabaseConstants {
  SupabaseConstants._();

  // URL dự án Supabase theo môi trường biên dịch
  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: '',
  );

  // Khóa truy cập công khai (Anon Key) được phép dùng tại Client theo môi trường biên dịch
  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: '',
  );

  /// Kiểm tra biến môi trường Supabase trước khi khởi tạo SDK.
  static void ensureConfigured({String? url, String? anonKey}) {
    final resolvedUrl = (url ?? supabaseUrl).trim();
    final resolvedKey = (anonKey ?? supabaseAnonKey).trim();
    if (resolvedUrl.isEmpty || resolvedKey.isEmpty) {
      throw StateError(
        'Thiếu cấu hình SUPABASE_URL hoặc SUPABASE_ANON_KEY. '
        'Hãy tạo tệp .env.json từ .env.example.json và chạy với '
        '--dart-define-from-file=.env.json.',
      );
    }
  }

  // Tên các Storage Bucket lưu trữ tệp tin
  static const String coversBucket = 'covers';
  static const String attachmentsBucket = 'attachments';
}

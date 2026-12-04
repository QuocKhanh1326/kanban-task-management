class SupabaseConstants {
  SupabaseConstants._();

  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: '',
  );

  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: '',
  );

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

  static const String coversBucket = 'covers';
  static const String attachmentsBucket = 'attachments';
}

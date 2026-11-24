import 'package:flutter_test/flutter_test.dart';
import 'package:taks_management_kanban/core/constants/supabase_constants.dart';

void main() {
  test('Mặc định không gắn cứng SUPABASE_URL và SUPABASE_ANON_KEY trong mã nguồn', () {
    expect(SupabaseConstants.supabaseUrl, isEmpty);
    expect(SupabaseConstants.supabaseAnonKey, isEmpty);
    expect(() => SupabaseConstants.ensureConfigured(), throwsStateError);
  });

  test('ensureConfigured chấp nhận cấu hình đầy đủ và từ chối chuỗi rỗng', () {
    expect(
      () => SupabaseConstants.ensureConfigured(
        url: 'https://demo.supabase.co',
        anonKey: 'anon-key',
      ),
      returnsNormally,
    );
    expect(
      () => SupabaseConstants.ensureConfigured(url: '   ', anonKey: 'anon-key'),
      throwsStateError,
    );
    expect(
      () => SupabaseConstants.ensureConfigured(
        url: 'https://demo.supabase.co',
        anonKey: '',
      ),
      throwsStateError,
    );
  });
}

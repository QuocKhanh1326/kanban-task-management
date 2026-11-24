import 'package:supabase_flutter/supabase_flutter.dart';

// Liên kết token thiết bị theo chính sách user_device_tokens hiện có.
class DeviceTokenRepository {
  final SupabaseClient client;
  DeviceTokenRepository(this.client);
  String? get currentAccountId => client.auth.currentUser?.id;
  Future<void> save(String userId, String token, String deviceType) async {
    if (currentAccountId != userId) return;
    await client.from('user_device_tokens').upsert({
      'user_id': userId,
      'token': token,
      'device_type': deviceType,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, onConflict: 'user_id,token');
  }

  Future<void> remove(String userId, String token) async {
    if (currentAccountId != userId) return;
    await client
        .from('user_device_tokens')
        .delete()
        .eq('user_id', userId)
        .eq('token', token);
  }

  // Giữ quyền của phiên cũ cho đúng yêu cầu xóa khi hàng đợi chạy sau đăng xuất.
  Future<void> Function()? prepareRemoval(String userId, String token) {
    if (currentAccountId != userId) return null;
    final accessToken = client.auth.currentSession?.accessToken;
    if (accessToken == null) return null;
    final request = client
        .from('user_device_tokens')
        .delete()
        .eq('user_id', userId)
        .eq('token', token)
        .setHeader('Authorization', 'Bearer $accessToken');
    return () async {
      await request;
    };
  }
}

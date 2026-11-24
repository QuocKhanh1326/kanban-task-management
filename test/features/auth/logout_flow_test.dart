// ignore_for_file: deprecated_member_use
// Kiểm tra đúng hợp đồng token FCM hiện hành của ứng dụng.
import 'dart:async';
import 'dart:convert';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
// ignore: depend_on_referenced_packages
import 'package:http/testing.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:taks_management_kanban/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:taks_management_kanban/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:taks_management_kanban/features/notification/data/repositories/device_token_repository.dart';
import 'package:taks_management_kanban/features/notification/data/services/push_notification_service.dart';

class _Messaging extends Mock implements FirebaseMessaging {}

String _token(String account) {
  String encode(Map<String, dynamic> value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  return '${encode({'alg': 'HS256', 'typ': 'JWT'})}.${encode({'sub': account, 'exp': 4102444800})}.test';
}

String _session(String account) => jsonEncode({
  'access_token': _token(account),
  'refresh_token': 'refresh-$account',
  'token_type': 'bearer',
  'user': {
    'id': account,
    'app_metadata': <String, dynamic>{},
    'user_metadata': <String, dynamic>{},
    'aud': 'authenticated',
    'created_at': '2026-11-08T00:00:00Z',
  },
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Đăng xuất cục bộ không chờ mạng; dọn phiên cũ không ảnh hưởng tài khoản mới', () async {
    final removing = Completer<http.Response>();
    final signingOut = Completer<http.Response>();
    final requests = <http.Request>[];
    final client = SupabaseClient(
      'https://example.supabase.co',
      'public',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        requests.add(request);
        final response = request.url.path.endsWith('/logout')
            ? await signingOut.future
            : request.method == 'DELETE'
            ? await removing.future
            : http.Response('', 204);
        return http.Response(
          response.body,
          response.statusCode,
          request: request,
        );
      }),
    );
    final messaging = _Messaging();
    final refresh = StreamController<String>.broadcast();
    var resets = 0;
    when(() => messaging.getToken()).thenAnswer((_) async => 'device-$resets');
    when(() => messaging.deleteToken()).thenAnswer((_) async {
      resets++;
    });
    when(() => messaging.onTokenRefresh).thenAnswer((_) => refresh.stream);
    final push = PushNotificationService(
      messaging: messaging,
      tokens: DeviceTokenRepository(client),
    );
    final authEvents = <AuthChangeEvent>[];
    final subscription = client.auth.onAuthStateChange.listen((event) {
      authEvents.add(event.event);
    });
    addTearDown(() async {
      if (!removing.isCompleted) removing.complete(http.Response('', 204));
      if (!signingOut.isCompleted) signingOut.complete(http.Response('', 204));
      await push.dispose();
      await subscription.cancel();
      await refresh.close();
      await client.dispose();
    });
    await client.auth.setInitialSession(_session('a'));
    await push.registerDeviceToken('a');
    expect(requests.where((r) => r.method == 'POST'), hasLength(1));
    final repository = AuthRepositoryImpl(
      remoteDataSource: AuthRemoteDataSourceImpl(client: client),
      beforeLogout: push.unregisterDeviceToken,
    );
    final logout = repository.logout();
    await pumpEventQueue();
    expect(
      client.auth.currentSession,
      isNull,
      reason: 'Không chờ gỡ push hoặc phản hồi máy chủ mới xóa phiên',
    );
    expect(authEvents, contains(AuthChangeEvent.signedOut));
    expect(removing.isCompleted, isFalse);
    expect(signingOut.isCompleted, isFalse);

    await client.auth.setInitialSession(_session('b'));
    final registration = push.registerDeviceToken('b');
    removing.complete(http.Response('', 204));
    await registration;
    final deletion = requests.singleWhere((r) => r.method == 'DELETE');
    expect(deletion.headers['authorization'], 'Bearer ${_token('a')}');
    expect(deletion.url.queryParameters['user_id'], 'eq.a');
    expect(deletion.url.queryParameters['token'], 'eq.device-0');
    final newToken = requests.lastWhere(
      (r) => r.url.path.endsWith('user_device_tokens'),
    );
    expect(jsonDecode(newToken.body)['user_id'], 'b');
    expect(jsonDecode(newToken.body)['token'], 'device-1');
    expect(newToken.headers['authorization'], 'Bearer ${_token('b')}');

    signingOut.complete(http.Response('', 204));
    await logout;
    expect(client.auth.currentUser?.id, 'b');
    final oldLogout = requests.singleWhere(
      (r) => r.url.path.endsWith('/logout'),
    );
    expect(oldLogout.headers['authorization'], 'Bearer ${_token('a')}');
    expect(resets, 1);
  });
}

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
// ignore: depend_on_referenced_packages
import 'package:http/testing.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:taks_management_kanban/core/errors/failures.dart';
import 'package:taks_management_kanban/core/services/network_info_service.dart';
import 'package:taks_management_kanban/features/board/data/repositories/board_invite_link_repository_impl.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board_invite_link.dart';

class _Network extends Mock implements NetworkInfoService {}

String _session(String account) {
  String encode(Map<String, dynamic> data) =>
      base64Url.encode(utf8.encode(jsonEncode(data))).replaceAll('=', '');
  final token =
      '${encode({'alg': 'HS256'})}.${encode({'sub': account, 'exp': 4102444800})}.test';
  return jsonEncode({
    'access_token': token,
    'refresh_token': 'refresh-$account',
    'token_type': 'bearer',
    'user': {
      'id': account,
      'app_metadata': <String, dynamic>{},
      'user_metadata': <String, dynamic>{},
      'aud': 'authenticated',
      'created_at': '2026-11-19T00:00:00Z',
    },
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final token = List.filled(64, 'a').join();
  test('Chỉ nhận đúng liên kết mời HTTPS, từ chối scheme cũ và callback xác thực', () {
    expect(
      BoardInviteLink.parse('https://kboard-links.pages.dev/invite/$token'),
      token,
    );
    for (final value in [
      'https://evil.example/invite/$token',
      'io.supabase.kanbanflow://invite/$token',
      'https://kboard-links.pages.dev/login-callback?code=$token',
      'https://kboard-links.pages.dev/invite/short',
      'https://kboard-links.pages.dev/invite/$token/extra',
      'https://kboard-links.pages.dev/invite/$token?extra=1',
    ]) {
      expect(BoardInviteLink.parse(value), isNull);
    }
  });

  late _Network network;
  late SupabaseClient client;
  late BoardInviteLinkRepositoryImpl repository;
  late List<http.Request> requests;
  String? account;
  setUp(() {
    account = 'a';
    network = _Network();
    when(() => network.isConnected).thenAnswer((_) async => true);
    requests = [];
    client = SupabaseClient(
      'https://example.supabase.co',
      'anon',
      httpClient: MockClient((request) async {
        requests.add(request);
        final result = request.url.path.endsWith('preview_board_invite_link')
            ? {
                'id': token,
                'board_id': 'b',
                'board_title': 'Bảng thử',
                'role': 'OBSERVER',
                'status': 'PENDING',
              }
            : request.url.path.endsWith('create_board_invite_link')
            ? {
                'token': token,
                'expires_at': '2026-11-26T00:00:00Z',
                'role': 'OBSERVER',
              }
            : 'b';
        return http.Response(
          jsonEncode(result),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    repository = BoardInviteLinkRepositoryImpl(
      client: client,
      network: network,
      currentAccountId: () => account,
    );
  });
  tearDown(() => client.dispose());

  test(
    'Tạo liên kết có vai trò, không ghi trực tiếp bảng thành viên',
    () async {
      final link = await repository.create('b', 'OBSERVER');
      expect(link.uri.toString(), 'https://kboard-links.pages.dev/invite/$token');
      expect(requests.single.url.path, '/rest/v1/rpc/create_board_invite_link');
      expect(jsonDecode(requests.single.body), {
        'target_board': 'b',
        'member_role': 'OBSERVER',
      });
    },
  );
  test(
    'Xem lời mời không cấp quyền; chỉ chấp nhận mới gọi RPC tham gia',
    () async {
      final preview = await repository.preview(token);
      expect(preview.role, 'OBSERVER');
      expect(
        requests.single.url.path,
        '/rest/v1/rpc/preview_board_invite_link',
      );
      expect(await repository.accept(token), 'b');
      expect(requests.last.url.path, '/rest/v1/rpc/accept_board_invite_link');
      expect(jsonDecode(requests.last.body), {'link_token': token});
    },
  );
  test('Thu hồi chỉ gửi mã bảng, không xóa thành viên', () async {
    await repository.revoke('b');
    expect(requests.single.url.path, '/rest/v1/rpc/revoke_board_invite_links');
    expect(jsonDecode(requests.single.body), {'target_board': 'b'});
  });
  test('Ngoại tuyến và chưa đăng nhập không gửi yêu cầu', () async {
    when(() => network.isConnected).thenAnswer((_) async => false);
    await expectLater(repository.accept(token), throwsA(isA<Failure>()));
    expect(requests, isEmpty);
    account = null;
    await expectLater(repository.preview(token), throwsA(isA<Failure>()));
    expect(requests, isEmpty);
  });
  test('Không nhận kết quả đến muộn sau khi đổi tài khoản', () async {
    when(() => network.isConnected).thenAnswer((_) async {
      account = 'b';
      return true;
    });
    await expectLater(repository.accept(token), throwsA(isA<Failure>()));
    expect(requests, isEmpty);
  });

  test(
    'Yêu cầu giữ token của phiên bấm xác nhận dù SDK đã nhận phiên khác',
    () async {
      // ignore: deprecated_member_use
      await client.auth.setInitialSession(_session('a'));
      final original = client.auth.currentSession!.accessToken;
      when(() => network.isConnected).thenAnswer((_) async {
        // ignore: deprecated_member_use
        await client.auth.setInitialSession(_session('b'));
        return true;
      });
      await repository.accept(token);
      expect(requests.single.headers['authorization'], 'Bearer $original');
    },
  );
}

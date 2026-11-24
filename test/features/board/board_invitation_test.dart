import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
// ignore: depend_on_referenced_packages
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:taks_management_kanban/features/board/data/datasources/board_remote_data_source.dart';

void main() {
  for (final accept in [true, false]) {
    test(
      'Phản hồi lời mời gửi quyết định $accept qua RPC, không ghi thành viên từ app',
      () async {
        final requests = <http.Request>[];
        final client = SupabaseClient(
          'https://example.supabase.co',
          'anon',
          httpClient: MockClient((request) async {
            requests.add(request);
            return http.Response(
              jsonEncode(accept ? 'ACCEPTED' : 'DECLINED'),
              200,
              request: request,
              headers: {'content-type': 'application/json'},
            );
          }),
        );
        addTearDown(client.dispose);
        await BoardRemoteDataSourceImpl(client: client)
            .respondToBoardInvitation('invite', accept: accept);
        expect(
          requests.single.url.path,
          '/rest/v1/rpc/respond_board_invitation',
        );
        expect(jsonDecode(requests.single.body), {
          'invitation_id': 'invite',
          'accept_invitation': accept,
        });
      },
    );
  }

  test('Đọc lời mời chờ giữ vai trò và trạng thái, không cần đọc bảng chưa được cấp quyền', () async {
    final requests = <http.Request>[];
    final client = SupabaseClient(
      'https://example.supabase.co',
      'anon',
      httpClient: MockClient((request) async {
        requests.add(request);
        return http.Response(
          jsonEncode([
            {
              'id': 'i',
              'board_id': 'b',
              'board_title': 'Bảng riêng tư',
              'invitee_email': 'recipient@example.com',
              'role': 'OBSERVER',
              'status': 'PENDING',
            },
          ]),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(client.dispose);
    final invitations = await BoardRemoteDataSourceImpl(client: client)
        .getPendingBoardInvitations('b');
    expect(requests.single.url.path, '/rest/v1/board_invitations');
    expect(requests.single.url.queryParameters['status'], 'eq.PENDING');
    expect(invitations.single.role, 'OBSERVER');
    expect(invitations.single.status, 'PENDING');
    expect(invitations.single.boardTitle, 'Bảng riêng tư');
  });

  test('Mời bằng email gọi RPC, không thêm thẳng thành viên', () async {
    final requests = <http.Request>[];
    final client = SupabaseClient(
      'https://example.supabase.co',
      'anon',
      httpClient: MockClient((request) async {
        requests.add(request);
        final data = request.url.path.endsWith('profiles')
            ? {'id': 'recipient', 'email': 'test@example.com'}
            : request.method == 'GET'
            ? []
            : 'invite-1';
        return http.Response(
          jsonEncode(data),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(client.dispose);
    await BoardRemoteDataSourceImpl(client: client).inviteMemberByEmail(
      boardId: 'board',
      email: ' TEST@EXAMPLE.COM ',
      role: 'OBSERVER',
    );
    expect(requests, hasLength(1));
    expect(requests.single.url.path, '/rest/v1/rpc/send_board_invitation');
    expect(jsonDecode(requests.single.body), {
      'target_board': 'board',
      'recipient_email': 'test@example.com',
      'member_role': 'OBSERVER',
    });
  });
}

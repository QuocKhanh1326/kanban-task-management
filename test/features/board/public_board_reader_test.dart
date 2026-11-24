import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
// ignore: depend_on_referenced_packages
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:taks_management_kanban/core/errors/failures.dart';
import 'package:taks_management_kanban/features/board/data/repositories/public_board_reader.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SupabaseClient client;
  late PublicBoardReader reader;
  late List<http.Request> requests;
  String? account;
  bool online = true;
  Future<void> Function()? beforeReply;
  setUp(() {
    account = 'a';
    online = true;
    beforeReply = null;
    requests = [];
    client = SupabaseClient(
      'https://example.supabase.co',
      'anon',
      httpClient: MockClient((request) async {
        requests.add(request);
        await beforeReply?.call();
        final data = request.url.path.endsWith('can_view_public_board')
            ? true
            : {
                'board': {'id': 'b', 'title': 'Công khai', 'owner_id': 'owner'},
                'joined': false,
                'columns': [],
                'cards': [],
                'members': [],
                'labels': [],
                'comments': [],
                'activity_logs': [],
                'attachments': [],
              };
        return http.Response(
          jsonEncode(data),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    reader = PublicBoardReader(
      client: client,
      boardId: 'b',
      accountId: 'a',
      currentAccountId: () => account,
      isConnected: () async => online,
    );
  });
  tearDown(() async {
    await reader.dispose();
    await client.dispose();
  });
  test(
    'Chỉ dùng RPC đọc, không nạp bảng lạ vào kho dữ liệu thành viên',
    () async {
      await reader.load();
      expect(reader.board.title, 'Công khai');
      expect(reader.joined, isFalse);
      expect(await reader.fetchCards('b'), isEmpty);
      expect(requests.map((r) => r.url.path), [
        '/rest/v1/rpc/read_public_board',
      ]);
      await expectLater(
        reader.createColumn(boardId: 'b', title: 'Cấm'),
        throwsA(isA<PermissionFailure>()),
      );
      await expectLater(
        reader.deleteCard('c'),
        throwsA(isA<PermissionFailure>()),
      );
      expect(requests, hasLength(1));
    },
  );
  test('Mất mạng không dùng lại ảnh chụp dữ liệu khách', () async {
    await reader.load();
    online = false;
    await expectLater(reader.verifyAccess(), throwsA(isA<Failure>()));
    expect(requests, hasLength(1));
  });
  test(
    'Đổi tài khoản trong khi chờ mạng không nhận kết quả phiên cũ',
    () async {
      beforeReply = () async {
        account = 'b';
      };
      await expectLater(reader.load(), throwsA(isA<PermissionFailure>()));
    },
  );
  test('Đóng màn trong khi tải không hồi sinh dữ liệu RAM', () async {
    final pending = Completer<void>();
    beforeReply = () => pending.future;
    final load = reader.load();
    await Future<void>.delayed(Duration.zero);
    await reader.dispose();
    pending.complete();
    await expectLater(load, throwsA(isA<PermissionFailure>()));
  });
}

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
// ignore: depend_on_referenced_packages
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:taks_management_kanban/core/database/app_database.dart';
import 'package:taks_management_kanban/features/board/data/datasources/my_tasks_remote_data_source.dart';

void main() {
  test(
    'Phân trang đủ thẻ của tôi, giữ đồng phụ trách, chỉ đọc bảng liên quan',
    () async {
      AppDatabase.instance.accountIdProvider = () => 'me';
      addTearDown(() => AppDatabase.instance.accountIdProvider = null);
      final requests = <http.Request>[];
      final client = SupabaseClient(
        'https://example.supabase.co',
        'public',
        accessToken: () async => 'fake',
        httpClient: MockClient((request) async {
          requests.add(request);
          final table = request.url.pathSegments.last;
          final data = switch (table) {
            'boards' => [
              {'id': 'b', 'title': 'Bảng có việc', 'owner_id': 'owner'},
              {'id': 'empty', 'title': 'Bảng không có việc', 'owner_id': 'me'},
            ],
            'cards' => [
              for (final id in ['one', 'two'])
                {
                  'id': id,
                  'board_id': 'b',
                  'column_id': 'c',
                  'title': 'Việc $id',
                  'card_assignees': [
                    {
                      'id': 'a-$id',
                      'user_id': 'me',
                      'profiles': {'id': 'me', 'full_name': 'An'},
                    },
                    {
                      'id': 'b-$id',
                      'user_id': 'other',
                      'profiles': {'id': 'other', 'full_name': 'Bình'},
                    },
                  ],
                },
            ],
            'columns' => [
              {'id': 'c', 'board_id': 'b', 'title': 'Cần làm', 'position': 1},
            ],
            'board_members' => [
              {'id': 'm', 'board_id': 'b', 'user_id': 'me'},
            ],
            _ => throw StateError(
              'Không được tải dữ liệu ngoài phạm vi: $table',
            ),
          };
          final after = request.url.queryParameters['id']?.replaceFirst(
            'gt.',
            '',
          );
          // Mô phỏng giới hạn máy chủ chỉ một dòng, nhỏ hơn kích thước trang yêu cầu.
          final page = data
              .where(
                (row) =>
                    after == null || (row['id'] as String).compareTo(after) > 0,
              )
              .take(1)
              .toList();
          return http.Response(
            jsonEncode(page),
            200,
            request: request,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );
      addTearDown(client.dispose);
      final remote = MyTasksRemoteDataSource(client);
      final boards = await remote.getBoards();
      final cards = await remote.getAssignedCards('me');
      expect(boards.map((b) => b.id), ['b', 'empty']);
      expect(cards.map((c) => c.id), ['one', 'two']);
      expect(cards.first.assignees.map((a) => a['id']), ['me', 'other']);
      await remote.getColumns(['b']);
      await remote.getMembers(['b']);
      for (final request in requests) {
        expect(request.method, 'GET');
        if (request.url.path.endsWith('/cards')) {
          expect(
            request.url.queryParameters['assigned_to_me.user_id'],
            'eq.me',
          );
          expect(
            request.url.queryParameters['select'],
            contains('assigned_to_me:card_assignees!inner(user_id)'),
          );
        }
        if ([
          'columns',
          'board_members',
        ].contains(request.url.pathSegments.last)) {
          expect(request.url.queryParameters['board_id'], 'in.("b")');
        }
      }
      final count = requests.length;
      expect(await remote.getColumns([]), isEmpty);
      expect(await remote.getMembers([]), isEmpty);
      expect(requests.length, count);
    },
  );
}

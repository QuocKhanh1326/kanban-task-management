import 'dart:convert';
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
// ignore: depend_on_referenced_packages
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:taks_management_kanban/features/notification/data/datasources/notification_remote_data_source.dart';

class _Client extends Mock implements SupabaseClient {}

class _Channel extends Mock implements RealtimeChannel {}

void main() {
  for (final missing in [false, true]) {
    test(
      'Đọc thông báo theo ID qua phiên hiện hành, giữ đích bình luận (thiếu=$missing)',
      () async {
        late Uri requested;
        final transport = SupabaseClient(
          'https://example.supabase.co',
          'public',
          accessToken: () async => 'fake',
          httpClient: MockClient((request) async {
            requested = request.url;
            return http.Response(
              jsonEncode(
                missing
                    ? []
                    : [
                        {
                          'id': 'n',
                          'user_id': 'b',
                          'board_id': 'shared-board',
                          'card_id': 'card',
                          'comment_id': 'stored-comment',
                          'created_at': '2026-11-02T00:00:00Z',
                        },
                      ],
              ),
              200,
              headers: {'content-type': 'application/json'},
              request: request,
            );
          }),
        );
        addTearDown(transport.dispose);
        final row = await NotificationRemoteDataSourceImpl(client: transport)
            .getNotificationById('n');
        expect(requested.queryParameters['id'], 'eq.n');
        expect(
          requested.queryParameters['select'],
          contains('notifications_actor_id_fkey'),
        );
        if (missing) {
          expect(row, isNull);
        } else {
          expect(row!.userId, 'b');
          expect(row.commentId, 'stored-comment');
        }
      },
    );
  }
  test(
    'Đã đọc không báo thành công khi không có bản ghi được cập nhật',
    () async {
      final transport = SupabaseClient(
        'https://example.supabase.co',
        'public',
        accessToken: () async => 'fake',
        httpClient: MockClient((request) async {
          if (request.url.queryParameters['select'] == 'id') {
            return http.Response(
              jsonEncode({'code': 'PGRST116', 'message': 'No rows'}),
              406,
              headers: {'content-type': 'application/json'},
              request: request,
            );
          }
          return http.Response('', 204, request: request);
        }),
      );
      addTearDown(transport.dispose);
      await expectLater(
        NotificationRemoteDataSourceImpl(client: transport).markAsRead('n'),
        throwsA(
          isA<PostgrestException>().having(
            (error) => error.code,
            'mã lỗi',
            'PGRST116',
          ),
        ),
      );
    },
  );

  setUpAll(() {
    registerFallbackValue(PostgresChangeEvent.all);
    registerFallbackValue(
      PostgresChangeFilter(
        type: PostgresChangeFilterType.eq,
        column: 'user_id',
        value: 'u',
      ),
    );
  });
  for (final scenario in ['existing', 'missing', 'deleted-during-read']) {
    final missing = scenario == 'missing';
    test(
      'RA09: danh sách/Realtime dùng quan hệ tác giả và bỏ bản ghi đã mất ($scenario)',
      () async {
        final requests = <Uri>[];
        final pending = Completer<void>();
        final row = {
          'id': 'n',
          'user_id': 'u',
          'actor_id': 'actor',
          'board_id': 'b',
          'comment_id': 'comment',
          'type': 'MENTION',
          'title': 'Nhắc tên',
          'message': 'Chào',
          'is_read': false,
          'created_at': '2026-10-29T00:00:00Z',
          'profiles': {
            'full_name': 'Nguyễn Khánh',
            'avatar_url': 'https://example.test/a.png',
          },
        };
        final transport = SupabaseClient(
          'https://example.supabase.co',
          'public',
          accessToken: () async => 'fake',
          httpClient: MockClient((request) async {
            requests.add(request.url);
            if (scenario == 'deleted-during-read' &&
                request.url.queryParameters.containsKey('id')) {
              await pending.future;
            }
            return http.Response(
              jsonEncode(
                missing && request.url.queryParameters.containsKey('id')
                    ? []
                    : [row],
              ),
              200,
              request: request,
              headers: {'content-type': 'application/json'},
            );
          }),
        );
        addTearDown(transport.dispose);
        final client = _Client();
        final channel = _Channel();
        final callbacks = <PostgresChangeEvent, Function>{};
        when(() => client.from(any())).thenAnswer(
          (call) => transport.from(call.positionalArguments.single as String),
        );
        when(() => client.channel(any())).thenReturn(channel);
        when(
          () => channel.onPostgresChanges(
            event: any(named: 'event'),
            schema: 'public',
            table: 'notifications',
            filter: any(named: 'filter'),
            callback: any(named: 'callback'),
          ),
        ).thenAnswer((call) {
          callbacks[call.namedArguments[#event] as PostgresChangeEvent] =
              call.namedArguments[#callback] as Function;
          return channel;
        });
        when(() => channel.subscribe()).thenReturn(channel);
        final source = NotificationRemoteDataSourceImpl(client: client);
        final list = await source.getNotifications('u');
        expect(list.single.commentId, 'comment');
        var inserted = 0;
        source.subscribeToNotifications(
          userId: 'u',
          onInserted: (_) => inserted++,
          onUpdated: (_) {},
          onDeleted: (_) {},
        );
        final insertion = Function.apply(
          callbacks[PostgresChangeEvent.insert]!,
          [
            PostgresChangePayload(
              schema: 'public',
              table: 'notifications',
              commitTimestamp: DateTime.utc(2026),
              eventType: PostgresChangeEvent.insert,
              newRecord: row,
              oldRecord: const {},
              errors: null,
            ),
          ],
        );
        if (scenario == 'deleted-during-read') {
          await pumpEventQueue();
          Function.apply(callbacks[PostgresChangeEvent.delete]!, [
            PostgresChangePayload(
              schema: 'public',
              table: 'notifications',
              commitTimestamp: DateTime.utc(2026),
              eventType: PostgresChangeEvent.delete,
              newRecord: const {},
              oldRecord: const {'id': 'n'},
              errors: null,
            ),
          ]);
          pending.complete();
        }
        await insertion;
        expect(inserted, scenario == 'existing' ? 1 : 0);
        for (final uri in requests) {
          expect(
            uri.queryParameters['select'],
            contains('notifications_actor_id_fkey'),
          );
          expect(uri.queryParameters['select'], contains('comment_id'));
        }
      },
    );
  }
}

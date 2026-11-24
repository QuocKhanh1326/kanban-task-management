import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
// ignore: depend_on_referenced_packages
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:taks_management_kanban/core/database/app_database.dart';
import 'package:taks_management_kanban/features/board/data/sync/pending_mutation_model.dart';
import 'package:taks_management_kanban/features/board/data/datasources/offline_mutation_remote_data_source.dart';

void main() {
  late SupabaseClient client;
  setUp(() {
    AppDatabase.instance.accountIdProvider = () => 'user-1';
  });
  tearDown(() async {
    await client.dispose();
    AppDatabase.instance.accountIdProvider = null;
  });
  PendingMutationModel mutation(
    String type,
    Map<String, dynamic> payload, {
    int retry = 0,
  }) => PendingMutationModel.withPayloadMap(
    id: 'mutation-1',
    entityId: 'entity-1',
    mutationType: type,
    payloadMap: payload,
  ).copyWith(retryCount: retry);

  for (final action in ['updateChecklist', 'deleteChecklist']) {
    test(
      'Gửi $action tới đúng danh sách, không gửi trường liên kết khi đổi tên',
      () async {
        final requests = <http.Request>[];
        client = SupabaseClient(
          'https://example.supabase.co',
          'anon',
          httpClient: MockClient((request) async {
            requests.add(request);
            return http.Response(
              request.method == 'GET'
                  ? '{"title":"Cũ"}'
                  : request.method == 'DELETE'
                  ? '[{"id":"entity-1"}]'
                  : '{"id":"entity-1"}',
              200,
              request: request,
              headers: {'content-type': 'application/json'},
            );
          }),
        );
        await OfflineMutationRemoteDataSource(client).send(
          mutation(action, {
            'card_id': 'card-1',
            'title': 'Mới',
            'checklists_json': 'không gửi',
          }),
        );
        expect(
          requests.every(
            (request) => request.url.path == '/rest/v1/card_checklists',
          ),
          isTrue,
        );
        expect(requests.last.url.queryParameters['id'], 'eq.entity-1');
        expect(
          requests.last.method,
          action == 'updateChecklist' ? 'PATCH' : 'DELETE',
        );
        if (action == 'updateChecklist') {
          expect(jsonDecode(requests.last.body), {'title': 'Mới'});
        }
      },
    );
  }

  test('Nhãn offline: mất ACK tạo nhãn màu trống không tạo lại UUID', () async {
    Map<String, dynamic>? stored;
    var posts = 0;
    client = SupabaseClient(
      'https://example.supabase.co',
      'anon',
      httpClient: MockClient((request) async {
        expect(request.url.pathSegments.last, 'labels');
        if (request.method == 'POST') {
          posts++;
          stored = jsonDecode(request.body) as Map<String, dynamic>;
          expect(stored!.keys.toSet(), {'id', 'board_id', 'name', 'color_hex'});
          expect(stored!['name'], '');
          throw const SocketException('Mất phản hồi sau khi đã ghi');
        }
        return http.Response(
          jsonEncode(stored),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    final source = OfflineMutationRemoteDataSource(client);
    final payload = {
      'board_id': 'board',
      'name': '',
      'color_hex': '#10B981',
      'created_at': '2026-10-30T00:00:00Z',
    };
    await expectLater(
      source.send(mutation('createLabel', payload)),
      throwsA(isA<SocketException>()),
    );
    await source.send(mutation('createLabel', payload, retry: 1));
    expect(posts, 1);
  });

  test('Nhãn offline: UUID có sẵn ở bảng khác không được ACK nhầm', () async {
    var posts = 0;
    client = SupabaseClient(
      'https://example.supabase.co',
      'anon',
      httpClient: MockClient((request) async {
        if (request.method == 'POST') posts++;
        return http.Response(
          jsonEncode({
            'id': 'entity-1',
            'board_id': 'other-board',
            'name': 'Nhãn',
            'color_hex': '#10B981',
          }),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    await expectLater(
      OfflineMutationRemoteDataSource(client).send(
        mutation('createLabel', {
          'board_id': 'board',
          'name': 'Nhãn',
          'color_hex': '#10B981',
        }, retry: 1),
      ),
      throwsA(isA<FormatException>()),
    );
    expect(posts, 0);
  });

  test(
    'OFF-BOARD: Mất phản hồi quyền OWNER không tạo lại bảng khi phát lại',
    () async {
      var boardCreated = false;
      var memberCreated = false;
      var boardPosts = 0;
      var memberPosts = 0;
      client = SupabaseClient(
        'https://example.supabase.co',
        'anon',
        httpClient: MockClient((request) async {
          final table = request.url.pathSegments.last;
          dynamic body;
          if (table == 'boards') {
            if (request.method == 'POST') {
              boardPosts++;
              boardCreated = true;
              final values = jsonDecode(request.body) as Map<String, dynamic>;
              expect(values['id'], 'entity-1');
              expect(values['owner_id'], 'user-1');
              expect(values['is_private'], true);
              body = {'id': 'entity-1'};
            } else {
              body = boardCreated
                  ? {'id': 'entity-1', 'owner_id': 'user-1'}
                  : null;
            }
          } else if (table == 'board_members') {
            if (request.method == 'POST') {
              memberPosts++;
              memberCreated = true;
              throw const SocketException('Mất phản hồi sau khi đã ghi');
            }
            body = memberCreated
                ? {'id': 'membership', 'user_id': 'user-1', 'role': 'OWNER'}
                : null;
          } else {
            throw StateError('Truy vấn ngoài phạm vi thử');
          }
          return http.Response(
            jsonEncode(body),
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      final first = mutation('createBoard', {
        'title': 'Bảng offline',
        'is_private': 1,
        'owner_id': 'user-1',
      });
      final sender = OfflineMutationRemoteDataSource(client);
      await expectLater(sender.send(first), throwsA(isA<SocketException>()));
      await sender.send(first.copyWith(retryCount: 1));
      expect(boardPosts, 1);
      expect(memberPosts, 1);
    },
  );

  test(
    'OFF-05: Trùng UUID của người khác không được xác nhận như tạo thành công',
    () async {
      var reads = 0;
      client = SupabaseClient(
        'https://example.supabase.co',
        'anon',
        httpClient: MockClient((request) async {
          if (request.method == 'GET') {
            reads++;
            return http.Response(
              reads == 1 ? 'null' : '{"id":"entity-1","board_id":"board-1","created_by":"other-user"}',
              200,
              request: request,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response(
            '{"code":"23505","message":"Trùng định danh"}',
            409,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      await expectLater(
        OfflineMutationRemoteDataSource(client).send(
          mutation('createCard', {
            'board_id': 'board-1',
            'column_id': 'column-1',
            'title': 'Thẻ',
            'position': 1,
          }, retry: 1),
        ),
        throwsFormatException,
      );
    },
  );

  test(
    'OFF-05: Quan hệ vẫn vắng mặt sau upsert không được xác nhận hoàn tất',
    () async {
      client = SupabaseClient(
        'https://example.supabase.co',
        'anon',
        httpClient: MockClient(
          (request) async => http.Response(
            '[]',
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          ),
        ),
      );
      await expectLater(
        OfflineMutationRemoteDataSource(client).send(
          mutation('assignUser', {'card_id': 'card-1', 'user_id': 'member-1'}),
        ),
        throwsFormatException,
      );
    },
  );

  test('OFF-05: Tạo đã commit giữa GET và POST được đối soát lại sau lỗi trùng UUID', () async {
    var reads = 0;
    var writes = 0;
    client = SupabaseClient(
      'https://example.supabase.co',
      'anon',
      httpClient: MockClient((request) async {
        if (request.method == 'GET') {
          reads++;
          return http.Response(
            reads == 1 ? 'null' : '{"id":"entity-1","board_id":"board-1","created_by":"user-1"}',
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }
        writes++;
        return http.Response(
          '{"code":"23505","message":"Trùng định danh"}',
          409,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    await OfflineMutationRemoteDataSource(client).send(
      mutation('createCard', {
        'board_id': 'board-1',
        'column_id': 'column-1',
        'title': 'Thẻ',
        'position': 1,
      }, retry: 1),
    );
    expect(reads, 2);
    expect(writes, 1);
  });

  test(
    'OFF-05: Gán nhãn đồng thời không chuyển thành lỗi khi quan hệ đã tồn tại',
    () async {
      var reads = 0;
      client = SupabaseClient(
        'https://example.supabase.co',
        'anon',
        httpClient: MockClient((request) async {
          if (request.method == 'GET') {
            reads++;
            return http.Response(
              reads == 1 ? '[]' : '[{"id":"relation-1"}]',
              200,
              request: request,
              headers: {'content-type': 'application/json'},
            );
          }
          final single =
              request.headers['accept']?.contains('vnd.pgrst.object') == true;
          return http.Response(
            single
                ? '{"code":"PGRST116","message":"Không có dòng trả về"}'
                : '[]',
            single ? 406 : 200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      await OfflineMutationRemoteDataSource(client).send(
        mutation('addLabel', {'card_id': 'card-1', 'label_id': 'label-1'}),
      );
      expect(reads, 2);
    },
  );

  test(
    'OFF-04: Đổi tài khoản sau đối soát UUID không được gửi lệnh tạo kế tiếp',
    () async {
      var account = 'user-1';
      AppDatabase.instance.accountIdProvider = () => account;
      var writes = 0;
      client = SupabaseClient(
        'https://example.supabase.co',
        'anon',
        httpClient: MockClient((request) async {
          if (request.method == 'GET') {
            account = 'user-2';
            return http.Response('null', 200, request: request);
          }
          writes++;
          return http.Response('{"id":"entity-1"}', 200, request: request);
        }),
      );
      await expectLater(
        AppDatabase.inAccount(
          () => OfflineMutationRemoteDataSource(client).send(
            mutation('createColumn', {
              'board_id': 'board-1',
              'title': 'Cột',
              'position': 1,
            }, retry: 1),
          ),
        ),
        throwsStateError,
      );
      expect(writes, 0);
    },
  );

  test(
    'OFF-04: Bản vá chỉ gửi trường hợp lệ và đổi số SQLite sang bool',
    () async {
      Map<String, dynamic>? body;
      client = SupabaseClient(
        'https://example.supabase.co',
        'anon',
        httpClient: MockClient((request) async {
          if (request.method == 'GET') {
            return http.Response(
              '{"id":"entity-1","is_completed":false}',
              200,
              headers: {'content-type': 'application/json'},
              request: request,
            );
          }
          body = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            '{"id":"entity-1"}',
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }),
      );
      await OfflineMutationRemoteDataSource(client).send(
        mutation('updateCard', {
          'is_completed': 1,
          'priority': 'HIGH',
          'comments_count': 9,
          'source_column_id': 'old',
          'updated_at': '2099-01-01',
        }),
      );
      expect(body, {'is_completed': true});
    },
  );

  test(
    'OFF-04: Mất ACK tạo không tạo lại UUID đã tồn tại đúng chủ và cha',
    () async {
      var writes = 0;
      client = SupabaseClient(
        'https://example.supabase.co',
        'anon',
        httpClient: MockClient((request) async {
          if (request.method != 'GET') writes++;
          return http.Response(
            '{"id":"entity-1","board_id":"board-1","created_by":"user-1","column_id":"column-1"}',
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }),
      );
      await OfflineMutationRemoteDataSource(client).send(
        mutation('createCard', {
          'board_id': 'board-1',
          'column_id': 'column-1',
          'title': 'Thẻ',
          'position': 1000,
        }, retry: 1),
      );
      expect(writes, 0);
    },
  );

  test('OFF-04: Không nhận UUID có sẵn thuộc cha khác', () async {
    client = SupabaseClient(
      'https://example.supabase.co',
      'anon',
      httpClient: MockClient(
        (request) async => http.Response(
          '{"id":"entity-1","board_id":"other","created_by":"user-1"}',
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        ),
      ),
    );
    await expectLater(
      OfflineMutationRemoteDataSource(client).send(
        mutation('createCard', {
          'board_id': 'board-1',
          'column_id': 'column-1',
          'title': 'Thẻ',
          'position': 1,
        }, retry: 1),
      ),
      throwsFormatException,
    );
  });

  test(
    'OFF-04: Không xác nhận xóa 0 dòng khi không chứng minh được quyền đọc cha',
    () async {
      client = SupabaseClient(
        'https://example.supabase.co',
        'anon',
        httpClient: MockClient(
          (request) async => http.Response(
            '[]',
            200,
            headers: {'content-type': 'application/json'},
            request: request,
          ),
        ),
      );
      await expectLater(
        OfflineMutationRemoteDataSource(client)
            .send(mutation('deleteCard', {'board_id': 'board-1'})),
        throwsFormatException,
      );
    },
  );
}

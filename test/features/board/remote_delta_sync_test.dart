import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
// Dùng bộ vận chuyển HTTP đã có của SDK để kiểm tra truy vấn, không gọi mạng.
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:taks_management_kanban/features/board/data/datasources/card_remote_data_source.dart';
import 'package:taks_management_kanban/features/board/data/datasources/board_remote_data_source.dart';
import 'package:taks_management_kanban/features/board/data/datasources/label_remote_data_source.dart';
import 'package:taks_management_kanban/features/comment/data/datasources/comment_remote_data_source.dart';
import 'package:taks_management_kanban/features/board/data/models/card_model.dart';
import 'package:taks_management_kanban/features/board/data/models/board_model.dart';

class RecordingTransport extends http.BaseClient {
  final requests = <Uri>[];
  final bodies = <String>[];
  final List<List<Map<String, dynamic>>> pages;
  RecordingTransport([this.pages = const []]);
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests.add(request.url);
    bodies.add(await request.finalize().bytesToString());
    final page = requests.length <= pages.length
        ? pages[requests.length - 1]
        : [];
    final single =
        request.headers['accept']?.contains('vnd.pgrst.object') == true;
    if (single && page.length != 1) {
      return http.StreamedResponse(
        Stream.value(
          utf8.encode(
            jsonEncode({
              'code': 'PGRST116',
              'message': 'Không có đúng một dòng xác nhận.',
              'details': 'Số dòng trả về: ${page.length}',
            }),
          ),
        ),
        406,
        request: request,
        headers: {'content-type': 'application/json'},
      );
    }
    return http.StreamedResponse(
      Stream.value(utf8.encode(jsonEncode(single ? page.single : page))),
      200,
      request: request,
      headers: {'content-type': 'application/json'},
    );
  }
}

void main() {
  test(
    'OFF-05: Danh mục nhãn phải tải hết trang trước khi đối soát xóa',
    () async {
      final transport = RecordingTransport([
        [
          {
            'id': 'a',
            'board_id': 'board-a',
            'name': 'Mới',
            'color_hex': '#EF4444',
            'created_at': '2026-10-26T00:00:00Z',
          },
        ],
        [
          {
            'id': 'b',
            'board_id': 'board-a',
            'name': 'Cũ',
            'color_hex': '#10B981',
            'created_at': '2026-10-25T00:00:00Z',
          },
        ],
        [],
      ]);
      final client = SupabaseClient(
        'https://example.supabase.co',
        'public-key',
        httpClient: transport,
      );
      addTearDown(client.dispose);
      final labels = await LabelRemoteDataSourceImpl(client: client)
          .getBoardLabels('board-a');
      expect(labels.map((l) => l.id), ['b', 'a']);
      expect(transport.requests.last.queryParameters['id'], 'gt.b');
    },
  );
  test(
    'OFF-04: Trang ngắn do giới hạn máy chủ vẫn phải tải tiếp đến hết',
    () async {
      Map<String, dynamic> row(String id) => {
        'id': id,
        'board_id': 'board-a',
        'column_id': 'column-a',
        'title': id,
        'position': 1,
        'updated_at': '2026-10-25T01:00:00.000Z',
      };
      final transport = RecordingTransport([
        [row('a'), row('b')],
        [row('c')],
        [],
      ]);
      final client = SupabaseClient(
        'https://example.supabase.co',
        'public-key',
        httpClient: transport,
      );
      addTearDown(client.dispose);
      final cards = await CardRemoteDataSourceImpl(client: client)
          .getCards('board-a');
      expect(cards.map((card) => card.id), ['a', 'b', 'c']);
    },
  );

  test('Delta: Đổi tên cột để máy chủ quản lý mốc cập nhật', () async {
    final transport = RecordingTransport([
      [
        {'id': 'column-a'},
      ],
    ]);
    final client = SupabaseClient(
      'https://example.supabase.co',
      'public-key',
      httpClient: transport,
    );
    addTearDown(client.dispose);
    await BoardRemoteDataSourceImpl(client: client)
        .updateColumnTitle('column-a', 'Tên mới');
    final body = jsonDecode(transport.bodies.single) as Map;
    expect(body['title'], 'Tên mới');
    expect(body, isNot(contains('updated_at')));
  });

  final writes = <String, Future<void> Function(SupabaseClient)>{
    'sửa bảng': (c) => BoardRemoteDataSourceImpl(client: c).updateBoard(
      const BoardModel(id: 'board-a', title: 'Bảng', ownerId: 'owner-a'),
    ),
    'lưu trữ bảng': (c) =>
        BoardRemoteDataSourceImpl(client: c).archiveBoard('board-a', true),
    'xóa bảng': (c) =>
        BoardRemoteDataSourceImpl(client: c).deleteBoard('board-a'),
    'xóa thành viên': (c) =>
        BoardRemoteDataSourceImpl(client: c).removeBoardMember('member-a'),
    'xóa thẻ': (c) => CardRemoteDataSourceImpl(client: c).deleteCard('card-a'),
    'sửa thẻ': (c) => CardRemoteDataSourceImpl(client: c).updateCard(
      const CardModel(
        id: 'card-a',
        boardId: 'board-a',
        columnId: 'column-a',
        title: 'Thẻ',
        position: 1,
      ),
    ),
    'di chuyển thẻ': (c) => CardRemoteDataSourceImpl(client: c)
        .updateCardPosition(
          cardId: 'card-a',
          targetColumnId: 'column-a',
          newPosition: 2,
        ),
    'xóa cột': (c) =>
        BoardRemoteDataSourceImpl(client: c).deleteColumn('column-a'),
    'đổi tên cột': (c) =>
        BoardRemoteDataSourceImpl(client: c)
            .updateColumnTitle('column-a', 'Tên mới'),
    'di chuyển cột': (c) =>
        BoardRemoteDataSourceImpl(client: c)
            .updateColumnPosition(columnId: 'column-a', newPosition: 2),
    'xóa bình luận': (c) =>
        CommentRemoteDataSourceImpl(client: c).deleteComment('comment-a'),
  };
  for (final entry in writes.entries) {
    test(
      'Xác nhận ghi: ${entry.key} không được coi 0 dòng là thành công',
      () async {
        final transport = RecordingTransport();
        final client = SupabaseClient(
          'https://example.supabase.co',
          'public-key',
          httpClient: transport,
        );
        addTearDown(client.dispose);
        await expectLater(
          entry.value(client),
          throwsA(isA<PostgrestException>()),
        );
      },
    );
    test(
      'Xác nhận ghi: ${entry.key} chấp nhận dòng được máy chủ xác nhận',
      () async {
        final transport = RecordingTransport([
          [
            {'id': 'confirmed'},
          ],
        ]);
        final client = SupabaseClient(
          'https://example.supabase.co',
          'public-key',
          httpClient: transport,
        );
        addTearDown(client.dispose);
        await entry.value(client);
        expect(transport.requests.single.queryParameters['select'], 'id');
        if (transport.bodies.single.isNotEmpty) {
          expect(
            jsonDecode(transport.bodies.single) as Map,
            isNot(contains('updated_at')),
          );
        }
      },
    );
  }

  test(
    'Sửa lỗi 5: Quan hệ được tải theo bảng, độc lập mốc cập nhật thẻ',
    () async {
      final transport = RecordingTransport();
      final client = SupabaseClient(
        'https://example.supabase.co',
        'public-key',
        httpClient: transport,
      );
      addTearDown(client.dispose);
      await CardRemoteDataSourceImpl(client: client)
          .getCardRelations('board-a');
      final request = transport.requests.single;
      expect(request.queryParameters['board_id'], 'eq.board-a');
      expect(request.queryParameters['updated_at'], isNull);
      expect(request.queryParameters['select'], contains('subtasks('));
      expect(request.queryParameters['select'], contains('card_labels('));
      expect(request.queryParameters['select'], contains('card_assignees('));
    },
  );

  test(
    'Sửa lỗi 3: Remote không yêu cầu trường ưu tiên chưa xác minh',
    () async {
      final transport = RecordingTransport([
        [],
        [
          {'id': 'card-a'},
        ],
      ]);
      final client = SupabaseClient(
        'https://example.supabase.co',
        'public-key',
        httpClient: transport,
      );
      addTearDown(client.dispose);
      final source = CardRemoteDataSourceImpl(client: client);
      await source.getCards('board-a');
      expect(
        transport.requests.first.queryParameters['select'],
        isNot(contains('priority')),
      );
      await source.updateCard(
        const CardModel(
          id: 'card-a',
          boardId: 'board-a',
          columnId: 'column-a',
          title: 'Công việc',
          position: 1,
          priority: 'HIGH',
        ),
      );
      expect(
        jsonDecode(transport.bodies.last) as Map,
        isNot(contains('priority')),
      );
    },
  );

  test(
    'Sửa lỗi 4: Danh sách quyền bảng không bị lọc bởi thời gian bảng',
    () async {
      final transport = RecordingTransport();
      final client = SupabaseClient(
        'https://example.supabase.co',
        'public-key',
        httpClient: transport,
      );
      addTearDown(client.dispose);
      await BoardRemoteDataSourceImpl(client: client)
          .getBoards(lastSyncedAt: DateTime.utc(2026));
      expect(transport.requests.single.queryParameters['updated_at'], isNull);
    },
  );

  for (final table in ['boards', 'columns', 'comments']) {
    test(
      'OFF-03-H: Truy vấn $table giữ mốc đồng bộ và phạm vi dữ liệu',
      () async {
        final transport = RecordingTransport();
        final client = SupabaseClient(
          'https://example.supabase.co',
          'public-key',
          httpClient: transport,
        );
        addTearDown(client.dispose);
        final stamp = DateTime.utc(2026, 10, 25, 1);
        switch (table) {
          case 'boards':
            await BoardRemoteDataSourceImpl(client: client)
                .getBoards(lastSyncedAt: stamp);
          case 'columns':
            await BoardRemoteDataSourceImpl(client: client)
                .getColumns('board-a', lastSyncedAt: stamp);
          case 'comments':
            await CommentRemoteDataSourceImpl(client: client)
                .getComments('card-a', lastSyncedAt: stamp);
        }
        final request = transport.requests.single;
        expect(request.path, endsWith('/$table'));
        expect(
          request.queryParameters['updated_at'],
          table == 'boards' ? null : 'gt.2026-10-25T01:00:00.000Z',
        );
        if (table == 'columns') {
          expect(request.queryParameters['board_id'], 'eq.board-a');
        }
        if (table == 'comments') {
          expect(request.queryParameters['card_id'], 'eq.card-a');
        }
      },
    );
  }

  test(
    'OFF-03-H: Phân trang giữ đủ các thẻ có cùng thời gian cập nhật',
    () async {
      Map<String, dynamic> row(int index) => {
        'id': index.toString().padLeft(6, '0'),
        'board_id': 'board-a',
        'column_id': 'column-a',
        'title': 'Công việc $index',
        'position': index,
        'updated_at': '2026-10-25T01:00:00.000Z',
      };
      final transport = RecordingTransport([
        List.generate(500, row),
        [row(500)],
      ]);
      final client = SupabaseClient(
        'https://example.supabase.co',
        'public-key',
        httpClient: transport,
      );
      addTearDown(client.dispose);
      final cards = await CardRemoteDataSourceImpl(client: client)
          .getCards('board-a');
      expect(cards.length, 501);
      expect(cards.last.id, '000500');
      expect(transport.requests.length, 3);
      expect(
        transport.requests[1].queryParameters['or'],
        contains('id.gt.000499'),
      );
    },
  );

  test(
    'OFF-03-H: Nguồn thẻ truyền mốc cập nhật vào truy vấn máy chủ',
    () async {
      final transport = RecordingTransport();
      final client = SupabaseClient(
        'https://example.supabase.co',
        'public-key',
        httpClient: transport,
      );
      addTearDown(client.dispose);
      final source = CardRemoteDataSourceImpl(client: client);
      final stamp = DateTime.utc(2026, 10, 25, 1);
      Future<void> load() async {
        await source.getCards('board-a', lastSyncedAt: stamp);
      }

      await expectLater(load(), completes);
      expect(
        transport.requests.single.queryParameters['updated_at'],
        'gt.2026-10-25T01:00:00.000Z',
      );
    },
  );
}

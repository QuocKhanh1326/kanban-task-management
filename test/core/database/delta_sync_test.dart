import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
// Dùng bộ vận chuyển giả lập với SDK thật để kiểm tra thứ tự truy vấn.
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
// ignore: depend_on_referenced_packages
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:taks_management_kanban/core/database/delta_sync.dart';
import 'package:taks_management_kanban/core/database/app_database.dart';
import 'package:taks_management_kanban/features/board/data/datasources/label_remote_data_source.dart';

void main() {
  test(
    'RA08: Snapshot từ chối kết quả của tài khoản đã đổi giữa yêu cầu',
    () async {
      var account = 'A';
      AppDatabase.instance.accountIdProvider = () => account;
      final sdk = SupabaseClient(
        'https://example.supabase.co',
        'anon-test',
        httpClient: MockClient((request) async {
          account = 'B';
          return http.Response(
            '[]',
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      addTearDown(() async {
        AppDatabase.instance.accountIdProvider = null;
        await sdk.dispose();
      });
      await expectLater(
        fetchSnapshotRows(() => sdk.from('labels').select()),
        throwsA(isA<StateError>()),
      );
    },
  );
  final source = [
    for (var i = 0; i < 8; i++)
      {
        'id': String.fromCharCode(97 + i),
        'board_id': 'board',
        'name': 'Nhãn $i',
        'color_hex': '#123456',
        'updated_at': DateTime.utc(
          2026,
          10,
          28,
          0,
          0,
          i ~/ 2,
        ).toIso8601String(),
      },
  ];

  SupabaseClient client({required int cap, required List<Uri> requests}) =>
      SupabaseClient(
        'https://example.supabase.co',
        'anon-test',
        httpClient: MockClient((request) async {
          requests.add(request.url);
          final params = request.url.queryParameters;
          var rows = source
              .map((row) => Map<String, dynamic>.from(row))
              .toList();
          if (params['id'] case final String filter) {
            rows.removeWhere(
              (row) =>
                  (row['id'] as String).compareTo(filter.substring(3)) <= 0,
            );
          }
          if (params['updated_at'] case final String filter) {
            final time = DateTime.parse(filter.substring(3));
            rows.removeWhere(
              (row) =>
                  !DateTime.parse(row['updated_at'] as String).isAfter(time),
            );
          }
          if (params['or'] case final String filter) {
            final match = RegExp(
              r'updated_at\.gt\.([^,]+),and\(updated_at\.eq\.([^,]+),id\.gt\.([^)]+)',
            ).firstMatch(filter)!;
            final time = DateTime.parse(match.group(1)!);
            rows.removeWhere((row) {
              final stamp = DateTime.parse(row['updated_at'] as String);
              return !(stamp.isAfter(time) ||
                  (stamp == time &&
                      (row['id'] as String).compareTo(match.group(3)!) > 0));
            });
          }
          final order = params['order']!
              .split(',')
              .map((part) => part.split('.'))
              .toList();
          rows.sort((a, b) {
            for (final rule in order) {
              final compared = (a[rule[0]] as String).compareTo(
                b[rule[0]] as String,
              );
              if (compared != 0) return rule[1] == 'asc' ? compared : -compared;
            }
            return 0;
          });
          final limit = int.parse(params['limit']!);
          return http.Response(
            jsonEncode(rows.take(limit < cap ? limit : cap).toList()),
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }),
      );

  test(
    'Phân trang nhãn: 8 ID không biến thành 36 dòng khi SDK mặc định giảm dần',
    () async {
      final requests = <Uri>[];
      final api = client(cap: 500, requests: requests);
      try {
        final rows = await LabelRemoteDataSourceImpl(client: api)
            .getBoardLabels('board');
        expect(rows.map((row) => row.id), [
          'a',
          'b',
          'c',
          'd',
          'e',
          'f',
          'g',
          'h',
        ]);
        expect(requests, hasLength(2));
      } finally {
        await api.dispose();
      }
    },
  );

  test('Ảnh chụp: không mất ID khi máy chủ cắt trang thấp hơn 500', () async {
    final requests = <Uri>[];
    final api = client(cap: 3, requests: requests);
    try {
      final rows = await fetchSnapshotRows(() => api.from('labels').select());
      expect(rows.map((row) => row['id']), [
        'a',
        'b',
        'c',
        'd',
        'e',
        'f',
        'g',
        'h',
      ]);
      expect(requests, hasLength(4));
    } finally {
      await api.dispose();
    }
  });

  test(
    'Delta: trang thời gian và ID tăng không trùng hoặc bỏ dòng cùng mốc',
    () async {
      final requests = <Uri>[];
      final api = client(cap: 2, requests: requests);
      try {
        final rows = await fetchDeltaRows(
          () => api.from('cards').select(),
          lastSyncedAt: DateTime.utc(2026, 10, 27),
          pageSize: 3,
        );
        expect(rows.map((row) => row['id']), [
          'a',
          'b',
          'c',
          'd',
          'e',
          'f',
          'g',
          'h',
        ]);
        expect(requests, hasLength(5));
      } finally {
        await api.dispose();
      }
    },
  );
}

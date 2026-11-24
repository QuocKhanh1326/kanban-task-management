import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
// ignore: depend_on_referenced_packages
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:taks_management_kanban/app/public_board_route.dart';
import 'package:taks_management_kanban/core/services/network_info_service.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/card_comment_bar.dart';

class _Network extends Mock implements NetworkInfoService {}

void main() {
  for (final offline in [false, true]) {
    testWidgets(
      'Khách chỉ xem: ${offline ? 'mất mạng' : 'chuyển riêng tư'} khóa cả chi tiết đang mở',
      (tester) async {
        final network = _Network();
        final connection = StreamController<bool>.broadcast();
        var allowed = true;
        when(() => network.isConnected).thenAnswer((_) async => true);
        when(() => network.onConnectivityChanged)
            .thenAnswer((_) => connection.stream);
        final client = (await tester.runAsync(
          () async => SupabaseClient(
            'https://example.supabase.co',
            'anon',
            httpClient: MockClient(
              (r) async => http.Response(
                jsonEncode(
                  r.url.path.endsWith('can_view_public_board')
                      ? allowed
                      : r.url.path.endsWith('read_public_card')
                      ? {'comments': [], 'activity_logs': [], 'attachments': []}
                      : {
                          'board': {
                            'id': 'b',
                            'owner_id': 'owner',
                            'title': 'Bảng công khai',
                          },
                          'joined': false,
                          'members': [],
                          'labels': [],
                          'columns': [
                            {
                              'id': 'col',
                              'board_id': 'b',
                              'title': 'Cần làm',
                              'position': 1,
                            },
                          ],
                          'cards': [
                            {
                              'id': 'card',
                              'board_id': 'b',
                              'column_id': 'col',
                              'title': 'Thẻ công khai',
                              'position': 1,
                            },
                          ],
                        },
                ),
                200,
                request: r,
                headers: {'content-type': 'application/json'},
              ),
            ),
          ),
        ))!;
        await tester.runAsync(() async {
          await client.rpc('can_view_public_board');
        });
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => PublicBoardRoute(
                        boardId: 'b',
                        accountId: 'guest',
                        client: client,
                        currentAccountId: () => 'guest',
                        network: network,
                      ),
                    ),
                  ),
                  child: const Text('Mở bảng'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Mở bảng'));
        await tester.pumpAndSettle();
        expect(find.text('Thẻ công khai'), findsOneWidget);
        expect(find.text('Thêm thẻ'), findsNothing);
        await tester.tap(find.text('Thẻ công khai'));
        await tester.pumpAndSettle();
        expect(find.byType(CardCommentBar), findsNothing);
        expect(
          tester
              .widgetList<TextField>(find.byType(TextField))
              .every((field) => field.enabled == false || field.readOnly),
          isTrue,
        );
        if (offline) {
          connection.add(false);
        } else {
          allowed = false;
        }
        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();
        expect(
          find.text(
            offline
                ? 'Cần kết nối mạng để xem bảng công khai.'
                : 'Bảng đã chuyển riêng tư hoặc không còn khả dụng.',
          ),
          findsOneWidget,
        );
        expect(find.text('Thẻ công khai'), findsNothing);
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.text('Mở bảng'), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.runAsync(() async {
          await connection.close();
          await client.dispose();
        });
      },
    );
  }
}

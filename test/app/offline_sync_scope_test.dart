import 'package:taks_management_kanban/app/navigation/app_navigation.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:taks_management_kanban/core/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:taks_management_kanban/app/offline_sync_scope.dart';
import 'package:taks_management_kanban/features/board/data/sync/offline_sync_worker.dart';

class _Client extends Mock implements SupabaseClient {}

class _Auth extends Mock implements GoTrueClient {}

class _Channel extends Mock implements RealtimeChannel {}

class _Worker extends Mock implements OfflineSyncWorker {}

void main() {
  testWidgets('Thanh lỗi đồng bộ đọc được và không chặn lỗi mới vô hạn', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        scaffoldMessengerKey: appScaffoldMessengerKey,
        theme: AppTheme.lightTheme,
        home: const Scaffold(body: Text('Bảng thử')),
      ),
    );
    showSyncFailure('Chưa đồng bộ được.', () {});
    await tester.pumpAndSettle();
    final bar = tester.widget<SnackBar>(find.byType(SnackBar));
    expect(bar.persist, isFalse);
    expect(bar.behavior, SnackBarBehavior.floating);
    expect(bar.duration, const Duration(seconds: 6));
    expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
    final background = tester
        .widget<Material>(
          find
              .descendant(
                of: find.byType(SnackBar),
                matching: find.byType(Material),
              )
              .first,
        )
        .color!;
    final actionText = find.text('Thử lại');
    final action = DefaultTextStyle.of(tester.element(actionText)).style
        .merge(tester.widget<Text>(actionText).style)
        .color!;
    final light = action.computeLuminance();
    final dark = background.computeLuminance();
    expect((light + .05) / (dark + .05), greaterThanOrEqualTo(4.5));
    appScaffoldMessengerKey.currentState!.showSnackBar(
      const SnackBar(content: Text('Lỗi mới.')),
    );
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
    expect(find.text('Lỗi mới.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'RA08: Kênh cũ cùng tài khoản không đánh thức worker sau nối lại',
    (tester) async {
      final client = _Client();
      final auth = _Auth();
      final worker = _Worker();
      final channels = <_Channel>[];
      final callbacks = <void Function(PostgresChangePayload)>[];
      final systems = <void Function(dynamic)>[];
      final statuses = <void Function(RealtimeSubscribeStatus, Object?)>[];
      final tables = <String>[];
      final retired = Completer<void>();
      when(() => client.auth).thenReturn(auth);
      when(() => auth.currentUser).thenReturn(
        User(
          id: 'A',
          appMetadata: {},
          userMetadata: {},
          aud: 'authenticated',
          createdAt: '2026-10-29',
        ),
      );
      when(() => auth.onAuthStateChange)
          .thenAnswer((_) => const Stream.empty());
      when(() => worker.errors).thenAnswer((_) => const Stream.empty());
      when(() => worker.sync()).thenAnswer((_) async {});
      when(() => worker.dispose()).thenAnswer((_) async {});
      when(() => client.channel(any())).thenAnswer((_) {
        final channel = _Channel();
        channels.add(channel);
        when(() => client.removeChannel(channel)).thenAnswer((_) async {
          if (identical(channel, channels.first)) await retired.future;
          return 'ok';
        });
        when(
          () => channel.onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: any(named: 'table'),
            callback: any(named: 'callback'),
          ),
        ).thenAnswer((i) {
          tables.add(i.namedArguments[#table] as String? ?? '*');
          callbacks.add(
            i.namedArguments[#callback] as void Function(PostgresChangePayload),
          );
          return channel;
        });
        when(() => channel.onSystemEvents(any())).thenAnswer((i) {
          systems.add(i.positionalArguments.first as void Function(dynamic));
          return channel;
        });
        when(() => channel.subscribe(any())).thenAnswer((i) {
          statuses.add(
            i.positionalArguments.first
                as void Function(RealtimeSubscribeStatus, Object?),
          );
          return channel;
        });
        return channel;
      });
      await tester.pumpWidget(
        OfflineSyncScope(
          worker: worker,
          client: client,
          onError: (_, _) {},
          child: const SizedBox(),
        ),
      );
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(channels, hasLength(1));
      retired.complete();
      await tester.pump();
      expect(channels, hasLength(2));
      clearInteractions(worker);
      callbacks.first(
        PostgresChangePayload(
          schema: 'public',
          table: 'cards',
          commitTimestamp: DateTime.utc(2026),
          eventType: PostgresChangeEvent.update,
          newRecord: {},
          oldRecord: {},
          errors: null,
        ),
      );
      systems.first({'status': 'ok'});
      statuses.first(RealtimeSubscribeStatus.subscribed, null);
      verifyNever(() => worker.sync());
      systems.last({'status': 'ok'});
      verify(() => worker.sync()).called(1);
      expect(
        tables,
        everyElement('*'),
        reason: 'Không gắn kênh vào bảng chưa bật publication.',
      );
      await tester.pumpWidget(const SizedBox());
      clearInteractions(worker);
      systems.last({'status': 'ok'});
      verifyNever(() => worker.sync());
    },
  );
}

import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taks_management_kanban/core/errors/failures.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;
import 'package:taks_management_kanban/app/kanban_app.dart';
import 'package:taks_management_kanban/features/auth/domain/entities/user_profile.dart';
import 'package:taks_management_kanban/features/auth/domain/repositories/auth_repository.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_event.dart';
import 'package:taks_management_kanban/features/board/domain/repositories/board_repository.dart';
import 'package:taks_management_kanban/features/notification/domain/entities/app_notification.dart';
import 'package:taks_management_kanban/features/notification/domain/repositories/notification_repository.dart';
import 'package:taks_management_kanban/features/notification/data/services/push_notification_service.dart';
import 'package:taks_management_kanban/features/notification/data/repositories/device_token_repository.dart';

class _Auth extends Mock implements AuthRepository {}

class _Boards extends Mock implements BoardRepository {}

class _Notifications extends Mock implements NotificationRepository {}

class _Push extends PushNotificationService {
  Future<void> Function()? onInitialize;
  bool disposed = false;
  final registered = <String>[];
  final unregistered = <String>[];
  @override
  Future<void> initialize({
    FirebaseMessaging? messagingInstance,
    FlutterLocalNotificationsPlugin? localNotificationsPlugin,
    DeviceTokenRepository? tokens,
    Stream<RemoteMessage>? foregroundMessages,
    Stream<RemoteMessage>? openedMessages,
  }) async {
    await onInitialize?.call();
  }

  @override
  Future<void> registerDeviceToken(String id, {SupabaseClient? client}) async {
    registered.add(id);
  }

  @override
  Future<void> unregisterDeviceToken(
    String id, {
    SupabaseClient? client,
  }) async {
    unregistered.add(id);
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    await super.dispose();
  }
}

void main() {
  for (final scenario in [
    'legacy-other',
    'legacy-valid',
    'wrong-hint',
    'mark-fails',
    'session-changes',
  ]) {
    testWidgets('Push xác minh thông báo máy chủ trước mở thẻ ($scenario)', (
      tester,
    ) async {
      final auth = _Auth();
      final notifications = _Notifications();
      final push = _Push();
      final lookup = Completer<Either<Failure, AppNotification>>();
      late BuildContext home;
      when(() => auth.currentAccountId).thenReturn('b');
      when(() => auth.sessionChanges).thenAnswer((_) => const Stream.empty());
      when(() => auth.checkCurrentSession()).thenAnswer(
        (_) async => const UserProfile(id: 'b', email: 'b@example.test'),
      );
      when(() => notifications.getNotifications(any()))
          .thenAnswer((_) async => const Right([]));
      final stored = AppNotification(
        id: 'n',
        userId: scenario == 'wrong-hint' ? 'a' : 'b',
        actorId: 'actor',
        boardId: 'shared-board',
        cardId: 'card',
        commentId: 'stored-comment',
        title: 'Thông báo thử',
        type: 'MENTION',
        message: 'Chào',
        createdAt: DateTime.utc(2026),
      );
      when(() => notifications.getNotificationById('n')).thenAnswer((_) async {
        if (scenario == 'session-changes') return lookup.future;
        return scenario == 'legacy-other'
            ? const Left(
                PermissionFailure('Thông báo không thuộc tài khoản hiện tại.'),
              )
            : Right(stored);
      });
      when(() => notifications.markAsRead('n')).thenAnswer(
        (_) async => scenario == 'mark-fails'
            ? const Left(ServerFailure('Không thể lưu đã đọc.'))
            : const Right(null),
      );
      final opened = <AppNotification>[];
      await tester.pumpWidget(
        KanbanApp(
          authRepository: auth,
          boardRepository: _Boards(),
          notificationRepository: notifications,
          pushService: push,
          notificationOpener: (_, item, {bool isReply = false}) async {
            opened.add(item);
          },
          home: Builder(
            builder: (context) {
              home = context;
              return const Scaffold(body: Text('Bảng dùng chung A và B'));
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      push.handleNotificationTap({
        'notification_id': 'n',
        'board_id': 'shared-board',
        'card_id': 'card',
        if (scenario == 'wrong-hint') 'user_id': 'b',
      }, isReplyAction: true);
      await tester.pumpAndSettle();
      if (scenario == 'session-changes') {
        for (final account in ['a', 'b']) {
          when(() => auth.checkCurrentSession()).thenAnswer(
            (_) async =>
                UserProfile(id: account, email: '$account@example.test'),
          );
          home.read<AuthBloc>().add(const AuthCheckRequested());
          await tester.pumpAndSettle();
        }
        lookup.complete(Right(stored));
        await tester.pumpAndSettle();
      }
      if (scenario == 'legacy-valid') {
        expect(opened, hasLength(1));
        expect(opened.single.userId, 'b');
        expect(opened.single.commentId, 'stored-comment');
      } else {
        expect(opened, isEmpty);
        if (scenario != 'mark-fails') {
          verifyNever(() => notifications.markAsRead('n'));
        }
      }
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets(
    'RA09: bấm lạnh chờ phiên, giữ đích bình luận/trả lời và chặn người nhận khác',
    (tester) async {
      final auth = _Auth();
      final notifications = _Notifications();
      final push = _Push();
      final initial = Completer<UserProfile?>();
      final transport = Completer<void>();
      var initializationStarted = false;
      push.onInitialize = () {
        initializationStarted = true;
        return transport.future;
      };
      String? account = 'a';
      when(() => auth.currentAccountId).thenAnswer((_) => account);
      when(() => auth.sessionChanges).thenAnswer((_) => const Stream.empty());
      when(() => auth.checkCurrentSession()).thenAnswer((_) => initial.future);
      when(() => notifications.getNotifications(any()))
          .thenAnswer((_) async => const Right([]));
      when(() => notifications.getNotificationById(any())).thenAnswer(
        (call) async => Right(
          AppNotification(
            id: call.positionalArguments.single as String,
            userId: account!,
            actorId: 'actor',
            boardId: 'board',
            cardId: 'card',
            commentId: 'comment',
            title: 'Thông báo thử',
            type: 'MENTION',
            message: 'Chào',
            createdAt: DateTime.utc(2026),
          ),
        ),
      );
      when(() => notifications.markAsRead(any()))
          .thenAnswer((_) async => const Right(null));
      final opened = <(AppNotification, bool)>[];
      final routeClosed = Completer<void>();
      late BuildContext home;
      push.handleNotificationTap({
        'notification_id': 'n',
        'user_id': 'a',
        'board_id': 'board',
        'card_id': 'card',
        'comment_id': 'comment',
      }, isReplyAction: true);
      await tester.pumpWidget(
        KanbanApp(
          authRepository: auth,
          boardRepository: _Boards(),
          notificationRepository: notifications,
          pushService: push,
          notificationOpener: (_, item, {bool isReply = false}) async {
            opened.add((item, isReply));
            await routeClosed.future;
          },
          home: Builder(
            builder: (context) {
              home = context;
              return const Scaffold(body: Text('Thử thông báo'));
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Thử thông báo'), findsOneWidget);
      expect(initializationStarted, isTrue);
      expect(opened, isEmpty);
      initial.complete(const UserProfile(id: 'a', email: 'a@example.test'));
      await tester.pumpAndSettle();
      expect(opened, hasLength(1));
      expect(opened.single.$1.commentId, 'comment');
      expect(opened.single.$2, isTrue);
      verify(() => notifications.markAsRead('n')).called(1);
      expect(push.registered, isEmpty);
      transport.complete();
      await tester.pumpAndSettle();
      expect(push.registered, ['a']);

      push.handleNotificationTap({
        'notification_id': 'read-while-open',
        'user_id': 'a',
        'board_id': 'board',
        'mark_read_only': true,
      });
      await tester.pumpAndSettle();
      verify(() => notifications.markAsRead('read-while-open')).called(1);
      expect(opened, hasLength(1));
      routeClosed.complete();
      await tester.pumpAndSettle();

      account = 'b';
      when(() => auth.checkCurrentSession()).thenAnswer(
        (_) async => const UserProfile(id: 'b', email: 'b@example.test'),
      );
      home.read<AuthBloc>().add(const AuthCheckRequested());
      await tester.pumpAndSettle();
      push.handleNotificationTap({
        'notification_id': 'old',
        'user_id': 'a',
        'board_id': 'board',
      });
      await tester.pumpAndSettle();
      expect(opened, hasLength(1));
      verifyNever(() => notifications.markAsRead('old'));
      account = null;
      when(() => auth.checkCurrentSession()).thenAnswer((_) async => null);
      home.read<AuthBloc>().add(const AuthCheckRequested());
      await tester.pumpAndSettle();
      expect(push.unregistered, ['b']);
      expect(push.disposed, isFalse);
      push.handleNotificationTap({
        'notification_id': 'pending-b',
        'user_id': 'b',
        'mark_read_only': true,
      });
      await tester.pumpAndSettle();
      verifyNever(() => notifications.markAsRead('pending-b'));
      account = 'b';
      when(() => auth.checkCurrentSession()).thenAnswer(
        (_) async => const UserProfile(id: 'b', email: 'b@example.test'),
      );
      home.read<AuthBloc>().add(const AuthCheckRequested());
      await tester.pumpAndSettle();
      verify(() => notifications.markAsRead('pending-b')).called(1);
      await tester.pumpWidget(const SizedBox.shrink());
      expect(push.disposed, isTrue);
      expect(push.onNotificationTapCallback, isNull);
      await push.dispose();
    },
  );
}

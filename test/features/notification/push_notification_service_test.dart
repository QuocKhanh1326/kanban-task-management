// ignore_for_file: deprecated_member_use
// Kiểm thử hợp đồng token FCM đang được phía gửi sử dụng.
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:taks_management_kanban/features/notification/data/services/push_notification_service.dart';
import 'package:taks_management_kanban/features/notification/data/repositories/device_token_repository.dart';

import 'dart:async';

import 'package:taks_management_kanban/features/notification/data/services/notification_content.dart';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
// ignore: depend_on_referenced_packages
import 'package:firebase_messaging_platform_interface/firebase_messaging_platform_interface.dart';

class MockSupabaseClient extends Mock implements SupabaseClient {}

class _Messaging extends Mock implements FirebaseMessaging {}

class _Tokens extends Mock implements DeviceTokenRepository {}

void _prepareRemoval(_Tokens tokens) {
  when(() => tokens.prepareRemoval(any(), any())).thenAnswer((call) {
    final userId = call.positionalArguments[0] as String;
    final token = call.positionalArguments[1] as String;
    return () => tokens.remove(userId, token);
  });
}

class _Local extends Mock implements FlutterLocalNotificationsPlugin {}

class _Settings extends Mock implements NotificationSettings {}

class _MessagingPlatform extends FirebaseMessagingPlatform {
  @override
  Future<void> registerBackgroundMessageHandler(
    BackgroundMessageHandler handler,
  ) async {}
}

void main() {
  test('RA09: đổi tài khoản khi gỡ liên kết chậm phải thay token cũ trước đăng ký mới', () async {
    final messaging = _Messaging();
    final tokens = _Tokens();
    _prepareRemoval(tokens);
    final removing = Completer<void>();
    final refresh = StreamController<String>.broadcast();
    String account = 'a';
    var reset = false;
    when(() => tokens.currentAccountId).thenAnswer((_) => account);
    when(() => messaging.getToken())
        .thenAnswer((_) async => reset ? 'new-token' : 'old-token');
    when(() => messaging.onTokenRefresh).thenAnswer((_) => refresh.stream);
    when(() => messaging.deleteToken()).thenAnswer((_) async {
      reset = true;
    });
    when(() => tokens.save(any(), any(), any())).thenAnswer((_) async {});
    when(() => tokens.remove('a', 'old-token'))
        .thenAnswer((_) => removing.future);
    final service = PushNotificationService(
      messaging: messaging,
      tokens: tokens,
    );
    addTearDown(() async {
      await service.dispose();
      await refresh.close();
    });
    await service.registerDeviceToken('a');
    final logout = service.unregisterDeviceToken('a');
    await pumpEventQueue();
    account = 'b';
    final login = service.registerDeviceToken('b');
    removing.completeError(StateError('Mất mạng khi gỡ liên kết'));
    await Future.wait([logout, login]);
    verify(() => messaging.deleteToken()).called(1);
    verify(() => tokens.save('b', 'new-token', any())).called(1);
    verifyNever(() => tokens.save('b', 'old-token', any()));
  });

  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(
    () => registerFallbackValue(
      const InitializationSettings(
        android: AndroidInitializationSettings('ic_notifications'),
      ),
    ),
  );
  test(
    'RA09: khởi tạo gộp và callback transport cũ hết hiệu lực sau dispose',
    () async {
      final previous = FirebaseMessagingPlatform.instance;
      FirebaseMessagingPlatform.instance = _MessagingPlatform();
      addTearDown(() => FirebaseMessagingPlatform.instance = previous);
      final messaging = _Messaging();
      final local = _Local();
      final tokens = _Tokens();
      var shown = 0;
      registerFallbackValue(const NotificationDetails());
      when(() => tokens.currentAccountId).thenReturn('b');
      when(() => tokens.save(any(), any(), any())).thenAnswer((_) async {});
      when(() => messaging.getToken()).thenAnswer((_) async => 'token-b');
      when(() => messaging.onTokenRefresh)
          .thenAnswer((_) => const Stream.empty());
      when(
        () => local.show(
          id: any(named: 'id'),
          title: any(named: 'title'),
          body: any(named: 'body'),
          notificationDetails: any(named: 'notificationDetails'),
          payload: any(named: 'payload'),
        ),
      ).thenAnswer((_) async {
        shown++;
      });

      final foreground = StreamController<RemoteMessage>.broadcast();
      final opened = StreamController<RemoteMessage>.broadcast();
      void Function(NotificationResponse)? response;
      when(
        () => messaging.requestPermission(
          alert: true,
          badge: true,
          sound: true,
          provisional: false,
        ),
      ).thenAnswer((_) async => _Settings());
      when(
        () => messaging.setForegroundNotificationPresentationOptions(
          alert: false,
          badge: false,
          sound: false,
        ),
      ).thenAnswer((_) async {});
      when(() => messaging.getInitialMessage())
          .thenAnswer((_) async => const RemoteMessage(data: {'id': 'cold'}));
      when(
        () => local.initialize(
          settings: any(named: 'settings'),
          onDidReceiveNotificationResponse: any(
            named: 'onDidReceiveNotificationResponse',
          ),
        ),
      ).thenAnswer((call) async {
        response =
            call.namedArguments[#onDidReceiveNotificationResponse]
                as void Function(NotificationResponse)?;
        return true;
      });
      when(() => local.getNotificationAppLaunchDetails())
          .thenAnswer((_) async => null);
      final service = PushNotificationService(
        messaging: messaging,
        tokens: tokens,
      );
      final received = <Map<String, dynamic>>[];
      service.onNotificationTapCallback = received.add;
      addTearDown(() async {
        await service.dispose();
        await foreground.close();
        await opened.close();
      });
      await Future.wait([
        service.initialize(
          localNotificationsPlugin: local,
          foregroundMessages: foreground.stream,
          openedMessages: opened.stream,
        ),
        service.initialize(
          localNotificationsPlugin: local,
          foregroundMessages: foreground.stream,
          openedMessages: opened.stream,
        ),
      ]);
      expect(service.isInitialized, isTrue);
      expect(received.single['id'], 'cold');
      await service.registerDeviceToken('b');
      foreground.add(
        const RemoteMessage(
          data: {'id': 'legacy', 'body': 'Nội dung chưa rõ người nhận'},
        ),
      );
      foreground.add(
        const RemoteMessage(
          data: {'id': 'other', 'user_id': 'a', 'body': 'Nội dung A'},
        ),
      );
      await pumpEventQueue();
      expect(
        shown,
        0,
        reason:
            'Không hiển thị nội dung của người nhận khác hoặc chưa xác minh.',
      );
      foreground.add(
        const RemoteMessage(
          data: {'id': 'current', 'user_id': 'b', 'body': 'Nội dung B'},
        ),
      );
      await pumpEventQueue();
      expect(shown, 1);

      verify(() => messaging.getInitialMessage()).called(1);
      opened.add(const RemoteMessage(data: {'id': 'opened'}));
      await pumpEventQueue();
      expect(received.last['id'], 'opened');
      await service.dispose();
      expect(foreground.hasListener, isFalse);
      expect(opened.hasListener, isFalse);
      service.onNotificationTapCallback = received.add;
      response!(
        const NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotification,
          payload: '{"id":"retired"}',
        ),
      );
      expect(received, hasLength(2));
    },
  );

  test('RA09: đăng ký gộp, xoay token và hủy listener khi đăng xuất', () async {
    final messaging = _Messaging();
    final tokens = _Tokens();
    _prepareRemoval(tokens);
    final refresh = StreamController<String>.broadcast();
    final token = Completer<String?>();
    when(() => tokens.currentAccountId).thenReturn('a');
    when(() => messaging.getToken()).thenAnswer((_) => token.future);
    when(() => messaging.onTokenRefresh).thenAnswer((_) => refresh.stream);
    when(() => messaging.deleteToken()).thenAnswer((_) async {});
    when(() => tokens.save(any(), any(), any())).thenAnswer((_) async {});
    when(() => tokens.remove(any(), any())).thenAnswer((_) async {});
    final service = PushNotificationService(
      messaging: messaging,
      tokens: tokens,
    );
    addTearDown(() async {
      await service.dispose();
      await refresh.close();
    });
    final first = service.registerDeviceToken('a');
    final second = service.registerDeviceToken('a');
    await pumpEventQueue();
    verify(() => messaging.getToken()).called(1);
    token.complete('token-1');
    await Future.wait([first, second]);
    await service.registerDeviceToken('a');
    verify(() => tokens.save('a', 'token-1', any())).called(1);
    refresh.add('token-1');
    refresh.add('token-2');
    await pumpEventQueue();
    verifyNever(() => tokens.save('a', 'token-1', any()));
    verify(() => tokens.save('a', 'token-2', any())).called(1);
    verify(() => tokens.remove('a', 'token-1')).called(1);
    await service.unregisterDeviceToken('a');
    expect(refresh.hasListener, isFalse);
    verify(() => tokens.remove('a', 'token-2')).called(1);
    verify(() => messaging.deleteToken()).called(1);
    refresh.add('late');
    await pumpEventQueue();
    verifyNever(() => tokens.save('a', 'late', any()));
  });

  test('RA09: getToken của phiên cũ không ghi dưới phiên mới', () async {
    final messaging = _Messaging();
    final tokens = _Tokens();
    final old = Completer<String?>();
    final refresh = StreamController<String>.broadcast();
    String account = 'a';
    var reads = 0;
    when(() => tokens.currentAccountId).thenAnswer((_) => account);
    when(() => messaging.getToken())
        .thenAnswer((_) => ++reads == 1 ? old.future : Future.value('token-b'));
    when(() => messaging.onTokenRefresh).thenAnswer((_) => refresh.stream);
    when(() => messaging.deleteToken()).thenAnswer((_) async {});
    when(() => tokens.save(any(), any(), any())).thenAnswer((_) async {});
    final service = PushNotificationService(
      messaging: messaging,
      tokens: tokens,
    );
    addTearDown(() async {
      await service.dispose();
      await refresh.close();
    });
    final first = service.registerDeviceToken('a');
    await pumpEventQueue();
    account = 'b';
    final second = service.registerDeviceToken('b');
    old.complete('token-a');
    await Future.wait([first, second]);
    verifyNever(() => tokens.save('a', any(), any()));
    verify(() => tokens.save('b', 'token-b', any())).called(1);
    verify(() => messaging.deleteToken()).called(1);
  });

  test('RA09: giữ lượt bấm khởi động lạnh đến khi app nối bộ điều hướng', () {
    final service = PushNotificationService.instance;
    service.onNotificationTapCallback = null;
    service.handleNotificationTap({'notification_id': 'cold', 'board_id': 'b'});
    final received = <Map<String, dynamic>>[];
    service.onNotificationTapCallback = received.add;
    expect(received.single['notification_id'], 'cold');
    service.onNotificationTapCallback = null;
    service.onNotificationTapCallback = received.add;
    expect(received, hasLength(1));
    service.onNotificationTapCallback = null;
  });

  test('RA09: nút trả lời giữ ý định mở ô nhập', () {
    Map<String, dynamic>? received;
    final service = PushNotificationService.instance;
    service.onNotificationTapCallback = (data) => received = data;
    service.handleNotificationTap({'card_id': 'c'}, isReplyAction: true);
    expect(received?['is_reply_action'], true);
    service.onNotificationTapCallback = null;
  });

  group('TC_PUSH_001: PushNotificationService Unit Tests', () {
    test('1. Kiểm tra hằng số kênh thông báo Android kanban_notifications', () {
      expect(PushNotificationService.channelId, equals('kanban_notifications'));
      expect(
        PushNotificationService.channelName,
        equals('Thông báo KBoard'),
      );
      expect(
        PushNotificationService.channelDescription,
        contains('Kênh nhận thông báo'),
      );
    });

    test('2. Xử lý an toàn khi registerDeviceToken với userId rỗng', () async {
      final mockClient = MockSupabaseClient();
      await PushNotificationService.instance.registerDeviceToken(
        '',
        client: mockClient,
      );
      verifyNever(() => mockClient.from(any()));
    });

    test(
      '3. Xử lý an toàn khi unregisterDeviceToken với userId rỗng',
      () async {
        final mockClient = MockSupabaseClient();
        await PushNotificationService.instance.unregisterDeviceToken(
          '',
          client: mockClient,
        );
        verifyNever(() => mockClient.from(any()));
      },
    );

    test(
      '4. handleNotificationTap gọi onNotificationTapCallback khi được đăng ký',
      () {
        Map<String, dynamic>? receivedData;
        PushNotificationService.instance.onNotificationTapCallback = (data) {
          receivedData = data;
        };

        PushNotificationService.instance.handleNotificationTap({
          'card_id': 'test-card-123',
          'board_id': 'test-board-456',
          'type': 'ASSIGNMENT',
        });

        expect(receivedData, isNotNull);
        expect(receivedData?['card_id'], equals('test-card-123'));
        expect(receivedData?['board_id'], equals('test-board-456'));
        expect(receivedData?['type'], equals('ASSIGNMENT'));

        PushNotificationService.instance.onNotificationTapCallback = null;
      },
    );

    testWidgets(
      '5. handleNotificationTap không làm crash khi navigatorKey null',
      (tester) async {
        PushNotificationService.instance.onNotificationTapCallback = null;
        expect(
          () => PushNotificationService.instance.handleNotificationTap({
            'test': '123',
          }),
          returnsNormally,
        );
      },
    );

    test('6. formatMentionMarkup giữ nguyên văn bản khi không có ký tự @', () {
      const input = 'Công việc đã được hoàn thành đúng tiến độ.';
      final output = formatMentionMarkup(input);
      expect(output, equals(input));
    });

    test('7. formatMentionMarkup bọc mã màu xanh thương hiệu cho thẻ nhắc tên @mention', () {
      const input = '@Hoàng Nam bạn xem giúp mình phần này nhé!';
      final output = formatMentionMarkup(input);
      expect(
        output,
        contains('<font color="#38BDF8"><b>@Hoàng Nam</b></font>'),
      );
      expect(output, contains('bạn xem giúp mình phần này nhé!'));
    });

    test('8. buildNotificationActions thêm nút reply khi type là MENTIONED hoặc COMMENT', () {
      final mentionActions = buildNotificationActions('MENTIONED');
      expect(mentionActions.length, equals(2));
      expect(mentionActions.any((a) => a.id == 'mark_read'), isTrue);
      expect(mentionActions.any((a) => a.id == 'reply'), isTrue);

      final commentActions = buildNotificationActions('COMMENT_ADDED');
      expect(commentActions.length, equals(2));
      expect(commentActions.any((a) => a.id == 'reply'), isTrue);
    });

    test('Nút đã đọc chuyển về luồng ứng dụng để xử lý phiên khi đang nền hoặc đã tắt', () {
      for (final type in ['COMMENT_ADDED', 'CARD_ASSIGNED']) {
        final action = buildNotificationActions(type)
            .singleWhere((action) => action.id == 'mark_read');
        expect(action.showsUserInterface, isTrue);
      }
    });

    test('9. buildNotificationActions chỉ có nút mark_read cho các thông báo không phải đàm thoại', () {
      final assignedActions = buildNotificationActions('CARD_ASSIGNED');
      expect(assignedActions.length, equals(1));
      expect(assignedActions.first.id, equals('mark_read'));

      final completedActions = buildNotificationActions('CARD_COMPLETED');
      expect(completedActions.length, equals(1));
      expect(completedActions.first.id, equals('mark_read'));

      final boardActions = buildNotificationActions('BOARD_INVITATION');
      expect(boardActions.length, equals(1));
      expect(boardActions.first.id, equals('mark_read'));

      final reminderActions = buildNotificationActions('REMINDER');
      expect(reminderActions.length, equals(1));
      expect(reminderActions.first.id, equals('mark_read'));
    });
  });
}

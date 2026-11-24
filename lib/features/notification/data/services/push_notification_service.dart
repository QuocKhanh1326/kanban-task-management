import 'push_notification_background.dart';
import 'notification_content.dart';
import 'device_token_registration.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/services/supabase_service.dart';
import '../repositories/device_token_repository.dart';

// Dịch vụ quản lý vòng đời Thông báo đẩy (Push Notification) qua Firebase Cloud Messaging (FCM)
class PushNotificationService {
  PushNotificationService({
    FirebaseMessaging? messaging,
    DeviceTokenRepository? tokens,
  }) : // Giữ tên tham số công khai, trường phụ thuộc vẫn riêng tư.
       // ignore: prefer_initializing_formals
       _messaging = messaging,
       // ignore: prefer_initializing_formals
       _tokens = tokens;

  static final PushNotificationService instance = PushNotificationService();

  static const String channelId = 'kanban_notifications';
  static const String channelName = 'Thông báo KBoard';
  static const String channelDescription =
      'Kênh nhận thông báo giao việc, nhắc tên và cập nhật trạng thái';

  FirebaseMessaging? _messaging;
  FlutterLocalNotificationsPlugin? _localNotifications;
  DeviceTokenRepository? _tokens;
  StreamSubscription<RemoteMessage>? _foregroundSub, _openedSub;
  Future<void>? _initializing;
  int _transportGeneration = 0;
  Map<String, dynamic>? _pendingTap;
  void Function(Map<String, dynamic>)? _tapCallback;
  void Function(Map<String, dynamic>)? get onNotificationTapCallback =>
      _tapCallback;
  set onNotificationTapCallback(void Function(Map<String, dynamic>)? callback) {
    _tapCallback = callback;
    final pending = _pendingTap;
    if (callback != null && pending != null) {
      _pendingTap = null;
      callback(pending);
    }
  }

  void Function(String id)? onMarkRead;

  bool _isInitialized = false;

  bool get isInitialized => _isInitialized;

  // Khởi tạo Firebase SDK, kênh thông báo cục bộ và các bộ lắng nghe sự kiện
  Future<void> initialize({
    FirebaseMessaging? messagingInstance,
    FlutterLocalNotificationsPlugin? localNotificationsPlugin,
    DeviceTokenRepository? tokens,
    Stream<RemoteMessage>? foregroundMessages,
    Stream<RemoteMessage>? openedMessages,
  }) {
    if (_isInitialized) return Future<void>.value();
    return _initializing ??= _initialize(
      messagingInstance,
      localNotificationsPlugin,
      tokens,
      foregroundMessages,
      openedMessages,
    ).whenComplete(() => _initializing = null);
  }

  Future<void> _initialize(
    FirebaseMessaging? messaging,
    FlutterLocalNotificationsPlugin? local,
    DeviceTokenRepository? tokens,
    Stream<RemoteMessage>? foreground,
    Stream<RemoteMessage>? opened,
  ) async {
    final generation = ++_transportGeneration;
    bool current() => generation == _transportGeneration;
    try {
      if (messaging == null && _messaging == null && Firebase.apps.isEmpty) {
        await Firebase.initializeApp();
      }
      _messaging = messaging ?? _messaging ?? FirebaseMessaging.instance;
      _tokens = tokens ?? _tokens;
      _localNotifications = local ?? FlutterLocalNotificationsPlugin();
      await _requestPermissions();
      if (!current()) return;
      await _setupLocalNotificationChannel(generation);
      if (!current()) return;
      if (!kIsWeb) {
        FirebaseMessaging.onBackgroundMessage(
          firebaseMessagingBackgroundHandler,
        );
      }
      _foregroundSub = (foreground ?? FirebaseMessaging.onMessage).listen((
        message,
      ) {
        if (current()) unawaited(_handleForegroundMessage(message));
      }, onError: (Object _) {});
      _openedSub = (opened ?? FirebaseMessaging.onMessageOpenedApp).listen((
        message,
      ) {
        if (current()) handleNotificationTap(message.data);
      }, onError: (Object _) {});
      final initial = await _messaging!.getInitialMessage();
      if (!current()) return;
      if (initial != null) handleNotificationTap(initial.data);
      final launch = await _localNotifications!
          .getNotificationAppLaunchDetails();
      if (!current()) return;
      final response = launch?.notificationResponse;
      if (launch?.didNotificationLaunchApp == true && response != null) {
        _handleLocalResponse(response);
      }
      _isInitialized = true;
    } catch (_) {
      await _foregroundSub?.cancel();
      await _openedSub?.cancel();
      _foregroundSub = null;
      _openedSub = null;
      _isInitialized = false;
    }
  }

  // Yêu cầu cấp quyền nhận thông báo và cấu hình hiển thị Heads-up alert
  Future<void> _requestPermissions() async {
    if (_messaging == null) return;
    try {
      await _messaging!.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      );
      await _messaging!.setForegroundNotificationPresentationOptions(
        alert: false,
        badge: false,
        sound: false,
      );
    } catch (_) {}
  }

  // Thiết lập kênh thông báo Android và cài đặt cho Local Notifications
  Future<void> _setupLocalNotificationChannel(int generation) async {
    if (_localNotifications == null) return;

    try {
      const androidSettings = AndroidInitializationSettings('ic_notifications');
      const iosSettings = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );

      const initSettings = InitializationSettings(
        android: androidSettings,
        iOS: iosSettings,
      );

      await _localNotifications!.initialize(
        settings: initSettings,
        onDidReceiveNotificationResponse: (response) {
          if (generation == _transportGeneration) {
            _handleLocalResponse(response);
          }
        },
      );

      if (!kIsWeb && Platform.isAndroid) {
        final androidPlugin = _localNotifications!
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();

        const channel = AndroidNotificationChannel(
          channelId,
          channelName,
          description: channelDescription,
          importance: Importance.max,
          enableVibration: true,
          playSound: true,
        );

        await androidPlugin?.createNotificationChannel(channel);
      }
    } catch (_) {}
  }

  void _handleLocalResponse(NotificationResponse response) {
    Map<String, dynamic> data;
    try {
      final decoded = jsonDecode(response.payload ?? '{}');
      if (decoded is! Map<String, dynamic>) return;
      data = decoded;
    } catch (_) {
      return;
    }
    if (response.actionId == 'mark_read') {
      final id = data['notification_id']?.toString() ?? data['id']?.toString();
      if (id != null && id.isNotEmpty) {
        final callback = onMarkRead;
        if (callback != null) {
          callback(id);
        } else {
          handleNotificationTap({...data, 'mark_read_only': true});
        }
      }
      return;
    }
    handleNotificationTap(data, isReplyAction: response.actionId == 'reply');
  }

  // Xử lý hiển thị thông báo chuẩn Android Heads-up khi có tin nhắn gửi tới lúc app đang mở (Foreground)
  Future<void> _handleForegroundMessage(RemoteMessage message) async {
    final recipient =
        message.data['user_id']?.toString() ??
        message.data['userId']?.toString();
    if (_deviceRegistration.currentAccountId == null ||
        recipient == null ||
        recipient.isEmpty ||
        recipient != _deviceRegistration.currentAccountId) {
      return;
    }
    final notification = message.notification;
    final data = message.data;

    final title =
        notification?.title ?? data['title']?.toString() ?? 'KBoard';
    final rawBody =
        notification?.body ??
        data['body']?.toString() ??
        data['message']?.toString() ??
        '';
    final type = data['type']?.toString() ?? 'SYSTEM';
    final actorName =
        data['actor_name']?.toString() ?? data['actorName']?.toString();

    final String displayBody;
    if (type.toUpperCase().contains('MENTION') &&
        actorName != null &&
        actorName.isNotEmpty &&
        !rawBody.trim().startsWith('@')) {
      displayBody = '@$actorName $rawBody';
    } else {
      displayBody = rawBody;
    }

    final formattedBody = formatMentionMarkup(displayBody);

    if (_localNotifications != null) {
      final notificationActions = buildNotificationActions(type);

      final androidDetails = AndroidNotificationDetails(
        channelId,
        channelName,
        channelDescription: channelDescription,
        importance: Importance.max,
        priority: Priority.high,
        icon: 'ic_notifications',
        color: const Color(0xFF6366F1),
        playSound: true,
        enableVibration: true,
        styleInformation: BigTextStyleInformation(
          formattedBody,
          htmlFormatBigText: true,
          contentTitle: title,
          htmlFormatContentTitle: true,
          htmlFormatContent: true,
          htmlFormatTitle: true,
        ),
        actions: notificationActions,
      );

      try {
        await _localNotifications!.show(
          id: message.hashCode,
          title: title,
          body: formattedBody,
          notificationDetails: NotificationDetails(
            android: androidDetails,
            iOS: const DarwinNotificationDetails(
              presentAlert: true,
              presentBadge: true,
              presentSound: true,
            ),
          ),
          payload: jsonEncode(data),
        );
      } catch (_) {}
    }
  }

  DeviceTokenRepository _tokenRepository(SupabaseClient? client) =>
      client != null
      ? DeviceTokenRepository(client)
      : (_tokens ??= DeviceTokenRepository(SupabaseService.instance.client));

  late final DeviceTokenRegistration _deviceRegistration =
      DeviceTokenRegistration(
        messaging: () {
          if (_messaging == null && Firebase.apps.isNotEmpty) {
            _messaging = FirebaseMessaging.instance;
          }
          return _messaging;
        },
        repository: _tokenRepository,
      );

  Future<void> registerDeviceToken(String userId, {SupabaseClient? client}) =>
      _deviceRegistration.registerDeviceToken(userId, client: client);
  Future<void> unregisterDeviceToken(String userId, {SupabaseClient? client}) =>
      _deviceRegistration.unregisterDeviceToken(userId, client: client);

  void handleNotificationTap(
    Map<String, dynamic> data, {
    bool isReplyAction = false,
  }) {
    final payload = Map<String, dynamic>.from(data);
    if (isReplyAction) payload['is_reply_action'] = true;
    final callback = _tapCallback;
    if (callback == null) {
      _pendingTap = payload;
    } else {
      callback(payload);
    }
  }

  Future<void> dispose() async {
    ++_transportGeneration;
    await _deviceRegistration.dispose();
    _tapCallback = null;
    onMarkRead = null;
    _pendingTap = null;
    await _foregroundSub?.cancel();
    await _openedSub?.cancel();
    _foregroundSub = null;
    _openedSub = null;
    _isInitialized = false;
  }
}

import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'notification_content.dart';

// Hàm xử lý thông báo nhận được khi ứng dụng đang chạy nền hoặc bị tắt hoàn toàn
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }

    // FCM đã hiển thị thông báo có notification khi app ở nền.
    if (message.notification != null) return;
    final data = message.data;
    final title =
        data['title']?.toString() ??
        message.notification?.title ??
        'KBoard';
    final rawBody =
        data['body']?.toString() ??
        data['message']?.toString() ??
        message.notification?.body ??
        '';
    final type = data['type']?.toString() ?? '';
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

    if (title.isNotEmpty || displayBody.isNotEmpty) {
      final localNotifications = FlutterLocalNotificationsPlugin();
      const androidSettings = AndroidInitializationSettings('ic_notifications');
      const iosSettings = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );
      await localNotifications.initialize(
        settings: const InitializationSettings(
          android: androidSettings,
          iOS: iosSettings,
        ),
      );

      final notificationActions = buildNotificationActions(type);

      final androidDetails = AndroidNotificationDetails(
        'kanban_notifications',
        'Thông báo KBoard',
        channelDescription:
            'Kênh nhận thông báo giao việc, nhắc tên và cập nhật trạng thái',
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
        await localNotifications.show(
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
  } catch (_) {
    // Dự phòng lỗi khi khởi tạo trong môi trường nền
  }
}

// ignore_for_file: deprecated_member_use
// Giữ hợp đồng token FCM hiện có; API register mới trả FID, chưa đổi phía gửi.
import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../repositories/device_token_repository.dart';

// Tuần tự hóa liên kết token; không giữ callback phiên cũ sau đổi tài khoản.
class DeviceTokenRegistration {
  final FirebaseMessaging? Function() messaging;
  final DeviceTokenRepository Function(SupabaseClient?) repository;
  DeviceTokenRegistration({required this.messaging, required this.repository});
  StreamSubscription<String>? _tokenRefreshSub;
  Future<void>? _registration;
  Future<void> _tokenWrites = Future<void>.value();
  Future<void> _tokenLifecycle = Future<void>.value();
  String? _account, _registeredAccount, _registeredToken;
  int _tokenGeneration = 0;
  bool _needsTokenReset = false;
  String? get currentAccountId => _account;
  String get _deviceType => kIsWeb
      ? 'web'
      : Platform.isIOS
      ? 'ios'
      : 'android';

  Future<void> registerDeviceToken(String userId, {SupabaseClient? client}) {
    if (userId.isEmpty) return Future<void>.value();
    if (_account == userId && _registration != null) return _registration!;
    if (_account == userId &&
        _registeredAccount == userId &&
        _registeredToken != null) {
      return Future<void>.value();
    }
    final oldAccount = _account;
    if (oldAccount != null && oldAccount != userId) {
      _needsTokenReset = true;
    }
    _account = userId;
    final generation = ++_tokenGeneration;
    final oldSub = _tokenRefreshSub;
    _tokenRefreshSub = null;
    final operation = _tokenLifecycle.then((_) async {
      try {
        await oldSub?.cancel();
        final messaging = this.messaging();
        if (messaging == null) return;
        final store = repository(client);
        bool current() =>
            generation == _tokenGeneration &&
            _account == userId &&
            store.currentAccountId == userId;
        if (!current()) return;
        if (_needsTokenReset) {
          await messaging.deleteToken();
          if (!current()) return;
          _needsTokenReset = false;
        }
        final token = await messaging.getToken();
        if (!current()) return;
        _tokenRefreshSub = messaging.onTokenRefresh.listen((newToken) {
          if (current()) {
            unawaited(_saveToken(store, userId, newToken, generation));
          }
        }, onError: (Object _) {});
        if (token != null && token.isNotEmpty) {
          await _saveToken(store, userId, token, generation);
        }
      } catch (_) {
        // Giữ đăng nhập khi FCM hoặc mạng chưa sẵn sàng; lần kích hoạt sau thử lại.
      }
    });
    _tokenLifecycle = operation.catchError((Object _) {});
    _registration = operation;
    return operation.whenComplete(() {
      if (identical(_registration, operation)) _registration = null;
    });
  }

  Future<void> _saveToken(
    DeviceTokenRepository store,
    String userId,
    String token,
    int generation,
  ) {
    final task = _tokenWrites.then((_) async {
      bool current() =>
          generation == _tokenGeneration &&
          _account == userId &&
          store.currentAccountId == userId;
      if (!current() ||
          token.isEmpty ||
          (_registeredAccount == userId && _registeredToken == token)) {
        return;
      }
      final previous = _registeredAccount == userId ? _registeredToken : null;
      await store.save(userId, token, _deviceType);
      if (!current()) return;
      _registeredAccount = userId;
      _registeredToken = token;
      if (previous != null && previous != token) {
        await store.remove(userId, previous);
      }
    });
    _tokenWrites = task.catchError((Object _) {});
    return _tokenWrites;
  }

  Future<void> unregisterDeviceToken(String userId, {SupabaseClient? client}) {
    if (userId.isEmpty || (_account != null && _account != userId)) {
      return Future<void>.value();
    }
    if (_account == null &&
        _registeredAccount == null &&
        !_needsTokenReset &&
        _registration == null) {
      return Future<void>.value();
    }
    final generation = ++_tokenGeneration;
    _account = null;
    _needsTokenReset = true;
    final oldSub = _tokenRefreshSub;
    _tokenRefreshSub = null;
    final token = _registeredAccount == userId ? _registeredToken : null;
    final remove = token == null
        ? null
        : repository(client).prepareRemoval(userId, token);
    _registeredAccount = null;
    _registeredToken = null;
    final operation = _tokenLifecycle.then((_) async {
      await oldSub?.cancel();
      try {
        await _tokenWrites;
        await remove?.call();
      } catch (_) {
        // RLS hoặc mất mạng có thể khiến liên kết máy chủ chưa được gỡ.
      } finally {
        if (generation == _tokenGeneration && _account == null) {
          try {
            final transport = messaging();
            if (transport != null) {
              await transport.deleteToken();
              if (generation == _tokenGeneration && _account == null) {
                _needsTokenReset = false;
              }
            }
          } catch (_) {}
        }
      }
    });
    _tokenLifecycle = operation.catchError((Object _) {});
    return _tokenLifecycle;
  }

  Future<void> dispose() async {
    ++_tokenGeneration;
    _account = null;
    _registeredAccount = null;
    _registeredToken = null;
    await _tokenRefreshSub?.cancel();
    _tokenRefreshSub = null;
  }
}

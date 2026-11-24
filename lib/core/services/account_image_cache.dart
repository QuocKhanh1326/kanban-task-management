import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:path/path.dart' as p;
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../database/app_database.dart';

/// Lưu ảnh đã xem trên đĩa theo tài khoản, độc lập cache ảnh trong RAM của Flutter.
class AccountImageCache {
  final String accountId;
  final Directory? rootDirectory;
  final String? Function() currentAccountId;
  final Future<Uint8List> Function(String) download;
  final Future<Uint8List> Function(String)? downloadPrivateAvatar;
  final _pending = <String, Future<File?>>{};
  final _pendingPrivateAvatars = <String, Future<Uint8List>>{};
  static const _maxBytes = 20 * 1024 * 1024;

  AccountImageCache(
    this.accountId, {
    this.rootDirectory,
    String? Function()? currentAccountId,
    Future<Uint8List> Function(String)? download,
    this.downloadPrivateAvatar,
  }) : currentAccountId =
           currentAccountId ?? (() => AppDatabase.instance.accountId),
       download = download ?? _download;

  static const privateAvatarPrefix = 'avatars/';

  bool isOwnAvatar(String reference) =>
      currentAccountId() == accountId &&
      reference.startsWith('avatars/$accountId/');

  Future<Uint8List?> privateAvatarBytes(String reference) async {
    if (currentAccountId() != accountId ||
        !reference.startsWith(privateAvatarPrefix)) {
      return null;
    }
    final path = reference.substring(privateAvatarPrefix.length);
    final segments = path.split('/');
    if (segments.length != 2 ||
        segments.any((segment) => !RegExp(r'^[\w.-]+$').hasMatch(segment))) {
      return null;
    }
    final loader = downloadPrivateAvatar;
    if (!kIsWeb) {
      final key = const Uuid().v5(Namespace.url.value, reference);
      final pending = _pending.putIfAbsent(
        key,
        () => _load(
          reference,
          key,
          null,
          loadBytes: () async {
            if (loader == null) throw StateError('Chưa có bộ tải ảnh.');
            final bytes = await loader(path)
                .timeout(const Duration(seconds: 20));
            if (bytes.length > 2 * 1024 * 1024) {
              throw const FormatException('Ảnh quá lớn.');
            }
            return bytes;
          },
        ),
      );
      try {
        final file = await pending;
        if (file == null || currentAccountId() != accountId) return null;
        final bytes = await file.readAsBytes();
        return currentAccountId() == accountId ? bytes : null;
      } finally {
        if (identical(_pending[key], pending)) _pending.remove(key);
      }
    }
    if (loader == null) return null;
    final pending = _pendingPrivateAvatars.putIfAbsent(
      path,
      () =>
          Future.sync(() => loader(path)).timeout(const Duration(seconds: 20)),
    );
    try {
      final bytes = await pending;
      return currentAccountId() == accountId &&
              bytes.isNotEmpty &&
              bytes.length <= 2 * 1024 * 1024
          ? bytes
          : null;
    } catch (_) {
      return null;
    } finally {
      if (identical(_pendingPrivateAvatars[path], pending)) {
        _pendingPrivateAvatars.remove(path);
      }
    }
  }

  Future<File?> fileFor(String url, {File? localFile}) async {
    if (currentAccountId() != accountId) return null;
    final uri = Uri.tryParse(url);
    if (uri == null ||
        !['https', 'http'].contains(uri.scheme) ||
        uri.host.isEmpty) {
      return null;
    }
    // Token ký thay đổi không làm đổi danh tính object Storage đã xem.
    final identity = uri.path.contains('/storage/v1/object/')
        ? uri.replace(query: '', fragment: '').toString()
        : url;
    final key = const Uuid().v5(Namespace.url.value, identity);
    final future = _pending.putIfAbsent(key, () => _load(url, key, localFile));
    try {
      return await future;
    } finally {
      if (identical(_pending[key], future)) _pending.remove(key);
    }
  }

  Future<File?> _load(
    String url,
    String key,
    File? localFile, {
    Future<Uint8List> Function()? loadBytes,
  }) async {
    try {
      final root =
          rootDirectory ??
          Directory(p.join(await getDatabasesPath(), 'kanban_images'));
      final file = File(
        p.join(root.path, base64Url.encode(utf8.encode(accountId)), key),
      );
      if (currentAccountId() != accountId) return null;
      if (await file.exists() && await file.length() > 0) {
        return currentAccountId() == accountId ? file : null;
      }
      final bytes = localFile != null && await localFile.exists()
          ? await localFile.readAsBytes()
          : await (loadBytes?.call() ?? download(url)).timeout(
              const Duration(seconds: 20),
            );
      if (currentAccountId() != accountId ||
          bytes.isEmpty ||
          bytes.length > _maxBytes) {
        return null;
      }
      final codec = await ui.instantiateImageCodec(bytes);
      try {
        final frame = await codec.getNextFrame();
        frame.image.dispose();
      } finally {
        codec.dispose();
      }
      if (currentAccountId() != accountId) return null;
      await file.parent.create(recursive: true);
      final temporary = File('${file.path}.${const Uuid().v4()}.part');
      await temporary.writeAsBytes(bytes, flush: true);
      await temporary.rename(file.path);
      return currentAccountId() == accountId ? file : null;
    } catch (_) {
      return null;
    }
  }

  static Future<Uint8List> _download(String url) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final request = await client
          .getUrl(Uri.parse(url))
          .timeout(const Duration(seconds: 10));
      final response = await request.close().timeout(
        const Duration(seconds: 10),
      );
      if (response.statusCode != HttpStatus.ok) {
        throw const HttpException('Không thể tải ảnh.');
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(const Duration(seconds: 20))) {
        bytes.add(chunk);
        if (bytes.length > _maxBytes) {
          throw const FormatException('Ảnh quá lớn để lưu cục bộ.');
        }
      }
      return bytes.takeBytes();
    } finally {
      client.close(force: true);
    }
  }
}

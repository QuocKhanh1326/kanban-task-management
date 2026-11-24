import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../services/account_image_cache.dart';

/// Cùng đường hiển thị cho ảnh bìa/avatar, dùng tệp của đúng tài khoản sau mở lại app.
class AccountImageProvider extends ImageProvider<AccountImageProvider> {
  final String url;
  final AccountImageCache cache;
  final File? localFile;
  static final _unavailableCache = AccountImageCache(
    '_signed_out',
    currentAccountId: () => null,
  );
  const AccountImageProvider(this.url, this.cache, {this.localFile});

  static ImageProvider<Object> of(
    BuildContext context,
    String url, {
    File? localFile,
  }) {
    final privateAvatar = url.startsWith(AccountImageCache.privateAvatarPrefix);
    if (kIsWeb && !privateAvatar) return NetworkImage(url);
    AccountImageCache? cache;
    try {
      cache = context.watch<AccountImageCache>();
    } catch (_) {}
    if (privateAvatar) {
      return AccountImageProvider(url, cache ?? _unavailableCache);
    }
    return cache == null
        ? (localFile == null ? NetworkImage(url) : FileImage(localFile))
        : AccountImageProvider(url, cache, localFile: localFile);
  }

  @override
  Future<AccountImageProvider> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    AccountImageProvider key,
    ImageDecoderCallback decode,
  ) => MultiFrameImageStreamCompleter(codec: _load(decode), scale: 1);

  Future<ui.Codec> _load(ImageDecoderCallback decode) async {
    try {
      final bytes = url.startsWith(AccountImageCache.privateAvatarPrefix)
          ? await cache.privateAvatarBytes(url)
          : await (await cache.fileFor(
              url,
              localFile: localFile,
            ))?.readAsBytes();
      if (bytes == null || cache.currentAccountId() != cache.accountId) {
        throw StateError(
          'Ảnh chưa được lưu trên thiết bị và không tải được từ mạng.',
        );
      }
      return await decode(await ui.ImmutableBuffer.fromUint8List(bytes));
    } catch (_) {
      // Cùng quy tắc của NetworkImage: không để yêu cầu lỗi kẹt trong cache RAM.
      scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(this));
      rethrow;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is AccountImageProvider &&
      other.url == url &&
      other.localFile?.path == localFile?.path &&
      identical(other.cache, cache);
  @override
  int get hashCode =>
      Object.hash(url, identityHashCode(cache), localFile?.path);
}

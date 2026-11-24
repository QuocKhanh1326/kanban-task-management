import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// Cache hiển thị ngắn hạn; ứng dụng tạo một đối tượng cho mỗi phạm vi tài khoản.
class AttachmentMediaCache {
  final _files = <String, File>{};
  final _urls = <String, String>{};
  static AttachmentMediaCache? maybeOf(BuildContext context) {
    try {
      return context.read<AttachmentMediaCache>();
    } catch (_) {
      return null;
    }
  }

  File? localFile(String? path, {int? size}) {
    final file = _files[path];
    if (file == null ||
        !file.existsSync() ||
        (size != null && file.lengthSync() != size)) {
      return null;
    }
    return file;
  }

  String displayUrl(String path) => _urls[path] ?? path;
  void rememberFile(String path, File file) {
    _files[path] = file;
  }

  void rememberUrl(String path, String url) {
    _urls[path] = url;
  }
}

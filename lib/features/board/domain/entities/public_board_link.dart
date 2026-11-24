import '../../../../core/constants/app_link_config.dart';

/// Liên kết chỉ xem không cấp tư cách thành viên (chỉ dùng HTTPS App Links).
class PublicBoardLink {
  static final _uuidRegex = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  );

  static Uri uri(String boardId, {String? httpsHost}) {
    final host = (httpsHost ?? AppLinkConfig.normalizedHost)
        .trim()
        .toLowerCase();
    final resolvedHost = host.isEmpty ? AppLinkConfig.normalizedHost : host;
    return Uri(scheme: 'https', host: resolvedHost, path: '/board/$boardId');
  }

  static String? parse(String value, {String? httpsHost}) {
    final link = Uri.tryParse(value.trim());
    if (link == null ||
        link.scheme != 'https' ||
        link.userInfo.isNotEmpty ||
        link.hasPort ||
        link.hasQuery ||
        link.hasFragment ||
        link.pathSegments.length != 2 ||
        link.pathSegments.first != 'board') {
      return null;
    }

    final expectedHost = (httpsHost ?? AppLinkConfig.normalizedHost)
        .trim()
        .toLowerCase();
    if (expectedHost.isEmpty || link.host.toLowerCase() != expectedHost) {
      return null;
    }

    final id = link.pathSegments[1];
    return _uuidRegex.hasMatch(id) ? id : null;
  }

  static String? inboxKey(String value, {String? httpsHost}) {
    final id = parse(value, httpsHost: httpsHost);
    return id == null ? null : 'board:$id';
  }

  static String? boardId(String key) =>
      key.startsWith('board:') ? parse(uri(key.substring(6)).toString()) : null;
}

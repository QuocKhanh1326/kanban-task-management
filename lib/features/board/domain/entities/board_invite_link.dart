import '../../../../core/constants/app_link_config.dart';

class BoardInviteLink {
  const BoardInviteLink({
    required this.token,
    required this.role,
    required this.expiresAt,
  });

  final String token, role;
  final DateTime expiresAt;

  static final _tokenRegex = RegExp(r'^[0-9a-f]{64}$');

  Uri get uri => uriForHost(AppLinkConfig.normalizedHost);

  Uri uriForHost(String httpsHost) {
    final host = httpsHost.trim().toLowerCase();
    final resolvedHost = host.isEmpty ? AppLinkConfig.normalizedHost : host;
    return Uri(scheme: 'https', host: resolvedHost, path: '/invite/$token');
  }

  static String? parse(String value, {String? httpsHost}) {
    final uri = Uri.tryParse(value.trim());
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.userInfo.isNotEmpty ||
        uri.hasPort ||
        uri.hasQuery ||
        uri.hasFragment ||
        uri.pathSegments.length != 2 ||
        uri.pathSegments.first != 'invite') {
      return null;
    }

    final expectedHost = (httpsHost ?? AppLinkConfig.normalizedHost)
        .trim()
        .toLowerCase();
    if (expectedHost.isEmpty || uri.host.toLowerCase() != expectedHost) {
      return null;
    }

    final token = uri.pathSegments[1];
    return _tokenRegex.hasMatch(token) ? token : null;
  }
}

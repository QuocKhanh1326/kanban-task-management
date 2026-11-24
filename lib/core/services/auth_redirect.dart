import '../constants/app_link_config.dart';

class AuthRedirect {
  static const _httpsCallbackPath = '/login-callback';
  static const _emailLinkFragment = 'email-link';
  static const _facebookLinkFragment = 'facebook-link';

  /// Callback xác thực di động chỉ dùng HTTPS App Links.
  static String get mobileCallback =>
      'https://${AppLinkConfig.normalizedHost}$_httpsCallbackPath';

  static String get mobileEmailLink => '$mobileCallback#$_emailLinkFragment';
  static String get mobileFacebookLink =>
      '$mobileCallback#$_facebookLinkFragment';

  (String, String)? _expectedEmailLink;
  String? _facebookLinkAccount;
  String? _returnedFacebookLinkAccount;

  void expectFacebookLinkFor(String accountId) {
    _facebookLinkAccount = accountId;
    _returnedFacebookLinkAccount = null;
  }

  bool shouldHandle(
    Uri uri, {
    required String? accountId,
    required String? pendingEmail,
    String? allowedWebOrigin,
    String? httpsHost,
  }) {
    final query = uri.queryParameters;
    final fragment = Uri.splitQueryString(uri.fragment);
    final hasAuthParameters = const [
      'code',
      'access_token',
      'error',
      'error_code',
      'error_description',
    ].any((key) => query.containsKey(key) || fragment.containsKey(key));
    if (!hasAuthParameters) return false;

    final configuredHost = (httpsHost ?? AppLinkConfig.normalizedHost)
        .trim()
        .toLowerCase();
    final isMobileCallback =
        configuredHost.isNotEmpty &&
        uri.userInfo.isEmpty &&
        !uri.hasPort &&
        uri.scheme == 'https' &&
        uri.host.toLowerCase() == configuredHost &&
        (uri.path == _httpsCallbackPath || uri.path == '$_httpsCallbackPath/');

    final isAllowedWebCallback =
        allowedWebOrigin != null &&
        uri.userInfo.isEmpty &&
        (uri.scheme == 'https' ||
            (uri.scheme == 'http' &&
                (uri.host == 'localhost' || uri.host == '127.0.0.1'))) &&
        uri.origin == allowedWebOrigin;
    if (!isMobileCallback && !isAllowedWebCallback) {
      return false;
    }

    if (uri.fragment == _facebookLinkFragment) {
      final expected = _facebookLinkAccount;
      _facebookLinkAccount = null;
      final matches =
          expected != null &&
          accountId == expected &&
          isMobileCallback &&
          query['code']?.isNotEmpty == true;
      if (matches) _returnedFacebookLinkAccount = expected;
      return matches;
    }
    _returnedFacebookLinkAccount = null;
    _expectedEmailLink =
        isMobileCallback &&
            uri.fragment == _emailLinkFragment &&
            query['code']?.isNotEmpty == true &&
            accountId != null &&
            pendingEmail?.trim().isNotEmpty == true
        ? (accountId, pendingEmail!.trim().toLowerCase())
        : null;
    return true;
  }

  bool takeVerifiedEmail(String accountId, String? email) {
    final expected = _expectedEmailLink;
    if (expected == null ||
        expected != (accountId, email?.trim().toLowerCase())) {
      return false;
    }
    _expectedEmailLink = null;
    return true;
  }

  bool takeFacebookLinkReturn(String accountId) {
    if (_returnedFacebookLinkAccount != accountId) return false;
    _returnedFacebookLinkAccount = null;
    return true;
  }
}

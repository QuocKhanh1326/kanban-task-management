enum AuthSessionChangeType {
  signedIn,
  signedOut,
  passwordRecovery,
  emailLinked,
  facebookLinked,
}

/// Sự kiện cần cho điều hướng, không mang token hoặc session của SDK.
class AuthSessionChange {
  final AuthSessionChangeType type;
  final String? accountId;

  const AuthSessionChange(this.type, {this.accountId});
}

enum AuthSessionChangeType {
  signedIn,
  signedOut,
  passwordRecovery,
  emailLinked,
  facebookLinked,
}

class AuthSessionChange {
  final AuthSessionChangeType type;
  final String? accountId;

  const AuthSessionChange(this.type, {this.accountId});
}

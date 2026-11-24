import 'package:flutter_test/flutter_test.dart';
import 'package:taks_management_kanban/core/services/auth_redirect.dart';

void main() {
  test('Callback liên kết Facebook chỉ quay về đúng phiên khởi tạo', () {
    final redirect = AuthRedirect();
    final callback = Uri.parse(AuthRedirect.mobileFacebookLink)
        .replace(queryParameters: {'code': 'test'});

    redirect.expectFacebookLinkFor('account-a');
    expect(
      redirect.shouldHandle(
        callback,
        accountId: 'account-b',
        pendingEmail: null,
      ),
      isFalse,
    );
    redirect.expectFacebookLinkFor('account-a');
    expect(
      redirect.shouldHandle(
        callback,
        accountId: 'account-a',
        pendingEmail: null,
      ),
      isTrue,
    );
    expect(
      redirect.shouldHandle(
        callback,
        accountId: 'account-a',
        pendingEmail: null,
      ),
      isFalse,
    );
  });

  test('Callback email yêu cầu đúng tài khoản và chỉ điều hướng một lần', () {
    final redirect = AuthRedirect();
    final callback = Uri.parse(AuthRedirect.mobileEmailLink)
        .replace(queryParameters: {'code': 'test'});
    expect(
      redirect.shouldHandle(
        callback,
        accountId: 'account-a',
        pendingEmail: 'AN@example.test',
      ),
      isTrue,
    );
    expect(redirect.takeVerifiedEmail('account-b', 'an@example.test'), isFalse);
    expect(
      redirect.takeVerifiedEmail('account-a', 'other@example.test'),
      isFalse,
    );
    expect(redirect.takeVerifiedEmail('account-a', 'an@example.test'), isTrue);
    expect(redirect.takeVerifiedEmail('account-a', 'an@example.test'), isFalse);
  });

  test('Callback OAuth thông thường vẫn xử lý với URL đang dùng', () {
    final redirect = AuthRedirect();
    final callback = Uri.parse(AuthRedirect.mobileCallback)
        .replace(queryParameters: {'code': 'test'});
    expect(
      redirect.shouldHandle(
        callback,
        accountId: 'account-a',
        pendingEmail: 'an@example.test',
      ),
      isTrue,
    );
    expect(redirect.takeVerifiedEmail('account-a', 'an@example.test'), isFalse);
  });
}

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:taks_management_kanban/app/board_invite_link_inbox.dart';

void main() {
  final a = 'https://kboard-links.pages.dev/invite/${'a' * 64}';
  final b = 'https://kboard-links.pages.dev/invite/${'b' * 64}';
  test('Giữ lời mời trước đăng nhập, không mở lặp, giữ lời mời kế tiếp', () {
    final inbox = BoardInviteLinkInbox();
    addTearDown(inbox.dispose);
    expect(inbox.receive(a), true);
    expect(inbox.pendingToken, 'a' * 64);
    expect(inbox.take(), 'a' * 64);
    inbox.receive(a);
    expect(inbox.pendingToken, isNull);
    inbox.receive(b);
    expect(inbox.take(), isNull);
    inbox.finish();
    expect(inbox.take(), 'b' * 64);
    expect(
      inbox.receive('https://kboard-links.pages.dev/login-callback?code=auth'),
      false,
    );
  });
  test('Liên kết mới không bị kết quả khởi động tới muộn ghi đè', () async {
    final initial = Completer<Uri?>();
    final inbox = BoardInviteLinkInbox(initialLink: () => initial.future);
    addTearDown(inbox.dispose);
    inbox.receive(b);
    initial.complete(Uri.parse(a));
    await Future<void>.delayed(Duration.zero);
    expect(inbox.take(), 'b' * 64);
  });
}

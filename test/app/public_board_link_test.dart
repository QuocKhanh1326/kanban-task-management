import 'package:flutter_test/flutter_test.dart';
import 'package:taks_management_kanban/app/board_invite_link_inbox.dart';

void main() {
  test('Liên kết xem bảng được giữ qua đăng nhập và không nhầm lời mời', () {
    final inbox = BoardInviteLinkInbox();
    addTearDown(inbox.dispose);
    expect(
      inbox.receive(
        'https://kboard-links.pages.dev/board/00865467-fc52-4daa-ac9e-c57707971bab',
      ),
      isTrue,
    );
    final pending = inbox.take();
    expect(pending, 'board:00865467-fc52-4daa-ac9e-c57707971bab');
    expect(inbox.take(), isNull);
    inbox.finish();
    expect(inbox.pendingToken, isNull);
  });

  test('Không nhận UUID sai, liên kết có truy vấn, scheme cũ hoặc giả tên miền', () {
    final inbox = BoardInviteLinkInbox();
    addTearDown(inbox.dispose);
    for (final value in [
      'https://kboard-links.pages.dev/board/not-a-uuid',
      'https://kboard-links.pages.dev/board/00865467-fc52-4daa-ac9e-c57707971bab?admin=1',
      'io.supabase.kanbanflow://board/00865467-fc52-4daa-ac9e-c57707971bab',
      'https://board/00865467-fc52-4daa-ac9e-c57707971bab',
    ]) {
      expect(inbox.receive(value), isFalse);
    }
  });
}

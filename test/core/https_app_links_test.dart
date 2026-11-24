import 'package:flutter_test/flutter_test.dart';
import 'package:taks_management_kanban/core/services/auth_redirect.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board_invite_link.dart';
import 'package:taks_management_kanban/features/board/domain/entities/public_board_link.dart';

void main() {
  const host = 'kboard-links.pages.dev';
  const validToken =
      '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
  const validBoardId = '11111111-2222-3333-4444-555555555555';

  group('BoardInviteLink chỉ dùng HTTPS App Links', () {
    test('Tạo liên kết HTTPS chuẩn', () {
      final link = BoardInviteLink(
        token: validToken,
        role: 'MEMBER',
        expiresAt: DateTime.utc(2026, 12, 1),
      );
      expect(link.uri.toString(), 'https://$host/invite/$validToken');
    });

    test('Chấp nhận HTTPS đúng host, từ chối custom scheme cũ và URL giả mạo', () {
      expect(
        BoardInviteLink.parse(
          'https://$host/invite/$validToken',
          httpsHost: host,
        ),
        validToken,
      );
      for (final invalid in [
        'io.supabase.kanbanflow://invite/$validToken',
        'https://evil.example/invite/$validToken',
        'http://$host/invite/$validToken',
        'https://user@$host/invite/$validToken',
        'https://$host:8443/invite/$validToken',
        'https://$host/invite/$validToken?x=1',
      ]) {
        expect(BoardInviteLink.parse(invalid, httpsHost: host), isNull);
      }
    });
  });

  group('PublicBoardLink chỉ dùng HTTPS App Links', () {
    test('Tạo liên kết HTTPS chuẩn', () {
      expect(
        PublicBoardLink.uri(validBoardId).toString(),
        'https://$host/board/$validBoardId',
      );
    });

    test('Chấp nhận HTTPS đúng host, từ chối custom scheme cũ và URL giả mạo', () {
      expect(
        PublicBoardLink.parse(
          'https://$host/board/$validBoardId',
          httpsHost: host,
        ),
        validBoardId,
      );
      for (final invalid in [
        'io.supabase.kanbanflow://board/$validBoardId',
        'https://evil.example/board/$validBoardId',
        'http://$host/board/$validBoardId',
        'https://$host/board/$validBoardId#frag',
      ]) {
        expect(PublicBoardLink.parse(invalid, httpsHost: host), isNull);
      }
    });
  });

  group('AuthRedirect chỉ dùng HTTPS App Links trên mobile', () {
    test('Chấp nhận https://<host>/login-callback, từ chối custom scheme cũ và giả mạo', () {
      final redirect = AuthRedirect();
      expect(AuthRedirect.mobileCallback, 'https://$host/login-callback');
      expect(
        redirect.shouldHandle(
          Uri.parse('https://$host/login-callback?code=abc123'),
          accountId: null,
          pendingEmail: null,
          httpsHost: host,
        ),
        isTrue,
      );
      expect(
        redirect.shouldHandle(
          Uri.parse('https://$host/login-callback/?code=abc123'),
          accountId: null,
          pendingEmail: null,
          httpsHost: host,
        ),
        isTrue,
      );
      for (final invalid in [
        'io.supabase.kanbanflow://login-callback/?code=abc123',
        'https://evil.example/login-callback?code=abc123',
        'http://$host/login-callback?code=abc123',
        'https://evil@$host/login-callback?code=abc123',
        'https://$host:8443/login-callback?code=abc123',
        'https://$host/other-path?code=abc123',
      ]) {
        expect(
          redirect.shouldHandle(
            Uri.parse(invalid),
            accountId: null,
            pendingEmail: null,
            httpsHost: host,
          ),
          isFalse,
        );
      }
    });

    test('Hỗ trợ #email-link và #facebook-link qua HTTPS callback', () {
      final redirect = AuthRedirect();
      redirect.expectFacebookLinkFor('acc-1');
      expect(
        redirect.shouldHandle(
          Uri.parse('https://$host/login-callback?code=fb-ok#facebook-link'),
          accountId: 'acc-1',
          pendingEmail: null,
          httpsHost: host,
        ),
        isTrue,
      );
      expect(redirect.takeFacebookLinkReturn('acc-1'), isTrue);

      expect(
        redirect.shouldHandle(
          Uri.parse('https://$host/login-callback?code=em-ok#email-link'),
          accountId: 'acc-1',
          pendingEmail: 'user@example.com',
          httpsHost: host,
        ),
        isTrue,
      );
      expect(redirect.takeVerifiedEmail('acc-1', 'user@example.com'), isTrue);
    });
  });
}

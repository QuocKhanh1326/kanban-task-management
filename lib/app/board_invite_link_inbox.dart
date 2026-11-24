import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:app_links/app_links.dart';

import '../features/board/domain/entities/board_invite_link.dart';
import '../features/board/domain/entities/public_board_link.dart';

/// Giữ lời mời tới khi màn đăng nhập và khởi động đã hoàn tất.
class BoardInviteLinkInbox {
  BoardInviteLinkInbox({
    Stream<Uri>? links,
    Future<Uri?> Function()? initialLink,
  }) {
    _subscription = links?.listen(
      (uri) => receive(uri.toString()),
      onError: (Object _) {},
    );
    if (initialLink != null) _readInitial(initialLink);
  }

  StreamSubscription<Uri>? _subscription;
  final _changes = ValueNotifier<int>(0);
  void addListener(VoidCallback listener) => _changes.addListener(listener);
  void removeListener(VoidCallback listener) =>
      _changes.removeListener(listener);
  String? pendingToken;
  String? activeToken;
  bool _disposed = false;
  bool _receivedLink = false;

  Future<void> _readInitial(Future<Uri?> Function() read) async {
    try {
      final uri = await read();
      if (!_disposed && !_receivedLink && uri != null) {
        receive(uri.toString());
      }
    } catch (_) {
      // Nền tảng không hỗ trợ vẫn dùng được cách dán liên kết trong ứng dụng.
    }
  }

  bool receive(String value) {
    final token =
        BoardInviteLink.parse(value) ?? PublicBoardLink.inboxKey(value);
    if (token == null || _disposed) return false;
    _receivedLink = true;
    if (token != activeToken && token != pendingToken) {
      pendingToken = token;
      _changes.value++;
    }
    return true;
  }

  String? take() {
    if (activeToken != null) return null;
    activeToken = pendingToken;
    pendingToken = null;
    return activeToken;
  }

  void finish() {
    activeToken = null;
    if (!_disposed) _changes.value++;
  }

  void dispose() {
    _disposed = true;
    _subscription?.cancel();
    _changes.dispose();
  }
}

class BoardInviteLinkHost extends StatefulWidget {
  const BoardInviteLinkHost({super.key, required this.child});
  final Widget child;
  @override
  State<BoardInviteLinkHost> createState() => _BoardInviteLinkHostState();
}

class _BoardInviteLinkHostState extends State<BoardInviteLinkHost> {
  late final BoardInviteLinkInbox _inbox;
  @override
  void initState() {
    super.initState();
    final links = AppLinks();
    _inbox = BoardInviteLinkInbox(
      links: links.uriLinkStream,
      initialLink: links.getInitialLink,
    );
  }

  @override
  void dispose() {
    _inbox.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      RepositoryProvider<BoardInviteLinkInbox>.value(
        value: _inbox,
        child: widget.child,
      );
}

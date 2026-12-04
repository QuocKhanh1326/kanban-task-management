import '../../../../core/utils/avatar_utils.dart';
import '../../../../core/widgets/account_image_provider.dart';

import 'dart:async';

import 'package:flutter/material.dart';

import '../../domain/entities/app_notification.dart';
import '../../../../core/widgets/kanban_logo.dart';

class InAppNotificationBanner {
  static OverlayEntry? _activeEntry;
  static Timer? _autoDismissTimer;

  static void show({
    BuildContext? context,
    GlobalKey<NavigatorState>? navigatorKey,
    required String title,
    required String message,
    String? type,
    String? actorName,
    String? actorAvatarUrl,
    DateTime? createdAt,
    String? notificationId,
    VoidCallback? onTap,
    VoidCallback? onReply,
    Future<void> Function()? onMarkAsRead,
    Duration duration = const Duration(seconds: 4, milliseconds: 500),
  }) {
    dismiss();

    OverlayState? overlayState;
    if (navigatorKey?.currentState?.overlay != null) {
      overlayState = navigatorKey!.currentState!.overlay;
    } else if (context != null) {
      overlayState =
          Navigator.maybeOf(context)?.overlay ?? Overlay.maybeOf(context);
    }

    if (overlayState == null) return;

    _activeEntry = OverlayEntry(
      builder: (ctx) => InAppNotificationWidget(
        title: title,
        message: message,
        type: type ?? 'SYSTEM',
        actorName: actorName,
        actorAvatarUrl: actorAvatarUrl,
        createdAt: createdAt ?? DateTime.now(),
        notificationId: notificationId,
        onTap: () {
          dismiss();
          onTap?.call();
        },
        onReply: () {
          dismiss();
          onReply?.call();
        },
        onMarkAsRead: () async {
          dismiss();
          if (onMarkAsRead != null) {
            await onMarkAsRead();
          }
        },
        onDismissed: dismiss,
      ),
    );

    overlayState.insert(_activeEntry!);

    _autoDismissTimer = Timer(duration, () {
      dismiss();
    });
  }

  static void dismiss() {
    _autoDismissTimer?.cancel();
    _autoDismissTimer = null;
    _activeEntry?.remove();
    _activeEntry = null;
  }
}

class InAppNotificationWidget extends StatefulWidget {
  final String title;
  final String message;
  final String type;
  final String? actorName;
  final String? actorAvatarUrl;
  final DateTime createdAt;
  final String? notificationId;
  final VoidCallback onTap;
  final VoidCallback onReply;
  final VoidCallback onMarkAsRead;
  final VoidCallback onDismissed;

  const InAppNotificationWidget({
    super.key,
    required this.title,
    required this.message,
    required this.type,
    this.actorName,
    this.actorAvatarUrl,
    required this.createdAt,
    this.notificationId,
    required this.onTap,
    required this.onReply,
    required this.onMarkAsRead,
    required this.onDismissed,
  });

  @override
  State<InAppNotificationWidget> createState() =>
      _InAppNotificationWidgetState();
}

class _InAppNotificationWidgetState extends State<InAppNotificationWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<Offset> _slideAnimation;
  late final Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    );
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, -1.0),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutBack));
    _fadeAnimation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOut,
    );
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _animateAndDismiss(VoidCallback callback) async {
    await _controller.reverse();
    callback();
  }

  String _formatRelativeTime(DateTime dateTime) {
    return AppNotification.formatRelativeTime(dateTime);
  }

  String _getInitials(String? name) {
    return extractInitials(name, fallback: 'KB');
  }

  bool get _isMention {
    final t = widget.type.toUpperCase();
    return t.contains('MENTION');
  }

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final topPadding = mediaQuery.padding.top > 0
        ? mediaQuery.padding.top + 8
        : 16.0;

    return Positioned(
      top: topPadding,
      left: 16,
      right: 16,
      child: SlideTransition(
        position: _slideAnimation,
        child: FadeTransition(
          opacity: _fadeAnimation,
          child: Material(
            color: Colors.transparent,
            child: Dismissible(
              key: const Key('in_app_notification_dismissible'),
              direction: DismissDirection.up,
              onDismissed: (_) => widget.onDismissed(),
              child: InkWell(
                onTap: () => _animateAndDismiss(widget.onTap),
                borderRadius: BorderRadius.circular(22),
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF161F30),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                      color: const Color(0xFF243044),
                      width: 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.5),
                        blurRadius: 20,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: const Color(0xFF0F172A),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: const Color(0xFF334155),
                            width: 1,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: const KanbanLogo(size: 20),
                      ),
                      const SizedBox(width: 12),

                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                const Text(
                                  'KBoard',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: -0.2,
                                  ),
                                ),
                                const Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 5),
                                  child: Text(
                                    '•',
                                    style: TextStyle(
                                      color: Color(0xFF94A3B8),
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    _formatRelativeTime(widget.createdAt),
                                    style: const TextStyle(
                                      color: Color(0xFF94A3B8),
                                      fontSize: 11,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),

                            _buildBodyContent(),

                            const SizedBox(height: 8),

                            _buildActionButtons(),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),

                      _buildActorAvatar(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBodyContent() {
    if (_isMention) {
      final prefix =
          widget.actorName != null && widget.actorName!.trim().isNotEmpty
          ? '@${widget.actorName!.trim()}'
          : '@Người dùng';

      final trimmedMessage = widget.message.trim();
      if (trimmedMessage.startsWith('@')) {
        return Text(
          trimmedMessage,
          style: const TextStyle(
            color: Color(0xFFE2E8F0),
            fontSize: 12.5,
            height: 1.35,
          ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        );
      }

      return Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '$prefix ',
              style: const TextStyle(
                color: Color(0xFF818CF8),
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            TextSpan(
              text: widget.message,
              style: const TextStyle(
                color: Color(0xFFE2E8F0),
                fontSize: 12.5,
                height: 1.35,
              ),
            ),
          ],
        ),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      );
    }

    return Text(
      widget.message,
      style: const TextStyle(
        color: Color(0xFFCBD5E1),
        fontSize: 12.5,
        height: 1.35,
      ),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
  }

  Widget _buildActionButtons() {
    if (_isMention) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: () => _animateAndDismiss(widget.onReply),
            borderRadius: BorderRadius.circular(14),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0xFF6366F1),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Text(
                'Trả lời',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),

          InkWell(
            onTap: () => _animateAndDismiss(widget.onMarkAsRead),
            borderRadius: BorderRadius.circular(14),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0xFF1E293B),
                border: Border.all(color: const Color(0xFF334155), width: 1),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Text(
                'Đánh dấu đã đọc',
                style: TextStyle(
                  color: Color(0xFFCBD5E1),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ],
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          onTap: () => _animateAndDismiss(widget.onMarkAsRead),
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: const Color(0xFF6366F1).withValues(alpha: 0.15),
              border: Border.all(
                color: const Color(0xFF6366F1).withValues(alpha: 0.35),
                width: 1,
              ),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Text(
              'Đánh dấu đã đọc',
              style: TextStyle(
                color: Color(0xFF818CF8),
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildActorAvatar() {
    final hasAvatar =
        widget.actorAvatarUrl != null &&
        widget.actorAvatarUrl!.trim().isNotEmpty;

    return CircleAvatar(
      radius: 17,
      backgroundColor: const Color(0xFF334155),
      backgroundImage: hasAvatar
          ? AccountImageProvider.of(context, widget.actorAvatarUrl!)
          : null,
      child: !hasAvatar
          ? Text(
              _getInitials(widget.actorName),
              style: const TextStyle(
                color: Color(0xFFE2E8F0),
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            )
          : null,
    );
  }
}

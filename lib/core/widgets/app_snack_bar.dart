import 'package:flutter/material.dart';

enum AppSnackBarKind { success, error, warning }

final _queues = Expando<_SnackBarQueue>();

void clearAppSnackBars(ScaffoldMessengerState? messenger) {
  if (messenger == null) return;
  _queues[messenger]?.waiting.clear();
  _queues[messenger] = null;
  messenger.clearSnackBars();
}

void dismissScreenSnackBars(BuildContext context) {
  final route = ModalRoute.of(context);
  if (route == null) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger != null) _queues[messenger]?.dismiss(route);
}

class AppSnackBarNavigatorObserver extends NavigatorObserver {
  AppSnackBarNavigatorObserver(this.messengerKey);

  final GlobalKey<ScaffoldMessengerState> messengerKey;
  Route<dynamic>? _page;

  @override
  void didChangeTop(Route<dynamic> topRoute, Route<dynamic>? previousTopRoute) {
    if (topRoute is PopupRoute || identical(topRoute, _page)) return;
    final oldPage = _page;
    _page = topRoute;
    final messenger = messengerKey.currentState;
    if (messenger != null && oldPage != null) {
      _queues[messenger]?.dismiss(oldPage);
    }
  }
}

void showAppSnackBar(
  BuildContext context,
  String message, {
  AppSnackBarKind kind = AppSnackBarKind.error,
  VoidCallback? onRetry,
}) {
  final route = ModalRoute.of(context);
  final observers = Navigator.maybeOf(context)?.widget.observers ?? const [];
  if (route != null &&
      route is! PopupRoute &&
      observers.whereType<AppSnackBarNavigatorObserver>().any(
        (observer) => observer._page != null && observer._page != route,
      )) {
    return;
  }
  _enqueue(
    ScaffoldMessenger.of(context),
    message,
    kind,
    onRetry,
    route is PopupRoute ? null : route,
  );
}

void showAppSnackBarOn(
  ScaffoldMessengerState? messenger,
  String message, {
  AppSnackBarKind kind = AppSnackBarKind.error,
  VoidCallback? onRetry,
}) => _enqueue(messenger, message, kind, onRetry, null);

void _enqueue(
  ScaffoldMessengerState? messenger,
  String message,
  AppSnackBarKind kind,
  VoidCallback? onRetry,
  Route<dynamic>? route,
) {
  if (messenger == null) return;
  final queue = _queues[messenger] ??= _SnackBarQueue(messenger);
  final entry = _SnackBarEntry(message, kind, onRetry, route);
  if (queue.active?.matches(entry) == true ||
      queue.waiting.any((queued) => queued.matches(entry))) {
    return;
  }
  queue.waiting.add(entry);
  queue.showNext();
}

class _SnackBarEntry {
  _SnackBarEntry(this.message, this.kind, this.onRetry, this.route);

  final String message;
  final AppSnackBarKind kind;
  final VoidCallback? onRetry;
  final Route<dynamic>? route;
  bool retrying = false;

  bool matches(_SnackBarEntry other) =>
      !retrying &&
      message == other.message &&
      kind == other.kind &&
      route == other.route;
}

class _SnackBarQueue {
  _SnackBarQueue(this.messenger);

  final ScaffoldMessengerState messenger;
  final waiting = <_SnackBarEntry>[];
  _SnackBarEntry? active;

  void dismiss(Route<dynamic> route) {
    waiting.removeWhere((entry) => entry.route == route);
    if (active?.route == route) messenger.removeCurrentSnackBar();
  }

  void showNext() {
    if (!messenger.mounted || active != null || waiting.isEmpty) return;
    final entry = waiting.removeAt(0);
    active = entry;
    messenger
        .showSnackBar(_buildSnackBar(messenger.context, entry))
        .closed
        .then((_) {
          active = null;
          if (identical(_queues[messenger], this)) showNext();
        });
  }
}

SnackBar _buildSnackBar(BuildContext context, _SnackBarEntry entry) {
  final theme = Theme.of(context);
  final kind = entry.kind;
  final onRetry = entry.onRetry;
  final darkBackground =
      theme.colorScheme.inverseSurface.computeLuminance() < .18;
  final (icon, color) = switch (kind) {
    AppSnackBarKind.success => (
      Icons.check_circle_outline,
      darkBackground ? const Color(0xFF34D399) : const Color(0xFF047857),
    ),
    AppSnackBarKind.error => (
      Icons.error_outline,
      darkBackground ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C),
    ),
    AppSnackBarKind.warning => (
      Icons.warning_amber_rounded,
      darkBackground ? const Color(0xFFFBBF24) : const Color(0xFF92400E),
    ),
  };
  return SnackBar(
    behavior: SnackBarBehavior.floating,
    margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
    duration: Duration(
      seconds: onRetry != null
          ? 6
          : kind == AppSnackBarKind.success
          ? 3
          : 5,
    ),
    persist: false,
    action: onRetry == null
        ? null
        : SnackBarAction(
            label: 'Thử lại',
            onPressed: () {
              entry.retrying = true;
              onRetry();
            },
          ),
    content: Row(
      children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(width: 10),
        Expanded(child: Text(entry.message)),
      ],
    ),
  );
}

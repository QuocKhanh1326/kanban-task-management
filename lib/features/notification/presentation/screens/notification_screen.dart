import '../widgets/notification_actions_sheet.dart';
import '../notification_opener.dart';
import '../widgets/notification_card_item.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_theme.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/widgets/app_snack_bar.dart';

import '../bloc/notification_bloc.dart';
import '../bloc/notification_event.dart';
import '../bloc/notification_state.dart';
import '../../domain/entities/app_notification.dart';

// Màn hình Trung tâm Thông báo
class NotificationScreen extends StatefulWidget {
  final NotificationOpener? opener;

  const NotificationScreen({super.key, this.opener});

  @override
  State<NotificationScreen> createState() => _NotificationScreenState();
}

class _NotificationScreenState extends State<NotificationScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        try {
          final state = context.read<NotificationBloc>().state;
          if (state is NotificationInitial) {
            context.read<NotificationBloc>().add(const LoadNotifications());
          }
        } catch (_) {}
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppTheme.overlayOf(context),
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: SafeArea(
          child: Column(
            children: [
              _buildHeader(context),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: _buildSegmentedControl(context),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: BlocConsumer<NotificationBloc, NotificationState>(
                  listener: (context, state) {
                    if (state is NotificationLoaded &&
                        state.errorMessage != null) {
                      showAppSnackBar(context, state.errorMessage!);
                    }
                  },
                  builder: (context, state) {
                    if (state is NotificationLoading) {
                      return Center(
                        child: CircularProgressIndicator(
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      );
                    }

                    if (state is NotificationError) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.error_outline_rounded,
                                size: 40,
                                color: Theme.of(context).colorScheme.error,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                state.message,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                  fontSize: 13,
                                ),
                              ),
                              const SizedBox(height: 16),
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Theme.of(context)
                                      .colorScheme
                                      .primary,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                onPressed: () {
                                  context.read<NotificationBloc>().add(
                                    const LoadNotifications(),
                                  );
                                },
                                child: Text(
                                  'Thử lại',
                                  style: TextStyle(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }

                    final List<AppNotification> notifications =
                        state is NotificationLoaded
                        ? state.filteredNotifications
                        : const [];

                    return RefreshIndicator(
                      color: Theme.of(context).colorScheme.primary,
                      backgroundColor: Theme.of(context).colorScheme.surface,
                      onRefresh: () async {
                        context.read<NotificationBloc>().add(
                          const LoadNotifications(),
                        );
                      },
                      child: notifications.isEmpty
                          ? _buildEmptyState()
                          : ListView.separated(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                              itemCount: notifications.length,
                              separatorBuilder: (context, index) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (context, index) {
                                final item = notifications[index];
                                return NotificationCardItem(
                                  notification: item,
                                  onTap: () => _handleNotificationTap(item),
                                  onReply:
                                      item.cardId != null &&
                                          item.cardId!.isNotEmpty
                                      ? () => _handleNotificationTap(
                                          item,
                                          isReply: true,
                                        )
                                      : null,
                                  onLongPress: () =>
                                      showNotificationActionsSheet(
                                        context,
                                        item,
                                      ),
                                );
                              },
                            ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Header gồm tiêu đề và nút đánh dấu tất cả đã đọc
  Widget _buildHeader(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border(
          bottom: BorderSide(
            color: Theme.of(context).colorScheme.outlineVariant,
            width: 1,
          ),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Text(
              'Hoạt động & Thông báo',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.onSurface,
                letterSpacing: -0.3,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Tooltip(
            message: 'Đánh dấu tất cả đã đọc',
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () {
                  context.read<NotificationBloc>().add(const MarkAllAsRead());
                },
                child: Container(
                  constraints: const BoxConstraints(minHeight: 40),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Theme.of(context).colorScheme.outlineVariant,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.done_all_rounded,
                        size: 16,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      SizedBox(width: 6),
                      Text(
                        'Đã đọc hết',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Segmented Control Tabs gồm 3 tab: Tất cả, Nhắc tên, Được giao việc
  Widget _buildSegmentedControl(BuildContext context) {
    final state = context.watch<NotificationBloc>().state;
    final currentFilter = state is NotificationLoaded
        ? state.currentFilter
        : 'all';

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Row(
        children: [
          _buildTabItem(
            context,
            label: 'Tất cả',
            filterKey: 'all',
            isActive: currentFilter == 'all',
          ),
          _buildTabItem(
            context,
            label: 'Nhắc tên',
            filterKey: 'mentions',
            isActive: currentFilter == 'mentions',
          ),
          _buildTabItem(
            context,
            label: 'Được giao việc',
            filterKey: 'assigned',
            isActive: currentFilter == 'assigned',
          ),
        ],
      ),
    );
  }

  Widget _buildTabItem(
    BuildContext context, {
    required String label,
    required String filterKey,
    required bool isActive,
  }) {
    return Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            context.read<NotificationBloc>().add(
              NotificationFilterChanged(filterKey),
            );
          },
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isActive
                  ? Theme.of(context).colorScheme.primary
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
              boxShadow: isActive
                  ? [
                      BoxShadow(
                        color: Theme.of(context).colorScheme.primary
                            .withValues(alpha: 0.25),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ]
                  : null,
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isActive ? FontWeight.bold : FontWeight.w600,
                color: isActive
                    ? Theme.of(context).colorScheme.onPrimary
                    : Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    );
  }

  // Trạng thái trống khi không có thông báo nào được căn giữa hoàn hảo theo trục dọc
  Widget _buildEmptyState() {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.notifications_none_rounded,
                    size: 48,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  SizedBox(height: 12),
                  Text(
                    'Không có thông báo nào trong mục này',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // Xử lý khi chạm vào thẻ thông báo hoặc nút Trả lời: đánh dấu đã đọc và điều hướng mở chi tiết
  Future<void> _handleNotificationTap(
    AppNotification item, {
    bool isReply = false,
  }) async {
    if (!item.isRead) context.read<NotificationBloc>().add(MarkAsRead(item.id));
    await (widget.opener ?? context.read<NotificationOpener>())(
      context,
      item,
      isReply: isReply,
    );
  }
}

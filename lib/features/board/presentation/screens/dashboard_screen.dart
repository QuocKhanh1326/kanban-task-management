import '../widgets/board_delete_dialog.dart';
import '../widgets/dashboard_header.dart';
import '../../../../app/board_invite_link_inbox.dart';
import '../widgets/board_invite_link_entry.dart';
import '../widgets/dashboard_board_list.dart';
import '../widgets/dashboard_filters.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_snack_bar.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../auth/presentation/screens/profile_screen.dart';
import '../bloc/board_bloc.dart';
import '../bloc/board_event.dart';
import '../bloc/board_state.dart';
import '../../domain/entities/board.dart';
import '../widgets/bottom_nav_bar.dart';
import 'create_board_screen.dart';
import '../my_tasks_builder.dart';
import '../board_detail_builder.dart';
import '../../../notification/presentation/bloc/notification_bloc.dart';
import '../../../notification/presentation/bloc/notification_state.dart';
import '../../../notification/presentation/screens/notification_screen.dart';

enum _BoardAction { edit, archive, delete }

// Màn hình chính hiển thị danh sách bảng công việc
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    this.openAccountRequest,
    this.currentUserId,
  });

  final int? openAccountRequest;
  final String? currentUserId;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  String _activeFilter = 'Tất cả';
  int _currentNavIndex = 0;
  bool _myTasksOpened = false;
  bool _isSearching = false;
  String _searchQuery = '';
  bool _isNavigating = false;
  late final TextEditingController _searchController;

  // Safe Accessor đọc số lượng thông báo chưa đọc, chống crash trong các widget test cũ
  int _getUnreadNotificationCount(BuildContext context) {
    try {
      final state = context.watch<NotificationBloc>().state;
      if (state is NotificationLoaded) {
        return state.unreadCount;
      }
    } catch (_) {
      // Dự phòng an toàn khi widget test không cung cấp NotificationBloc
    }
    return 0;
  }

  // Chuyển sang tab Trung tâm Thông báo trên thanh điều hướng đáy
  void _navigateToNotifications() {
    _selectNav(2);
  }

  void _selectNav(int index) {
    if (index == _currentNavIndex) return;
    dismissScreenSnackBars(context);
    FocusManager.instance.primaryFocus?.unfocus();
    if (index == 0) {
      context.read<BoardBloc>().add(
        const BoardFetchListRequested(silent: true, localOnly: true),
      );
    }
    setState(() {
      _currentNavIndex = index;
      if (index == 1) _myTasksOpened = true;
    });
  }

  @override
  void initState() {
    super.initState();
    if (widget.openAccountRequest != null) _currentNavIndex = 3;
    _searchController = TextEditingController();
    context.read<BoardBloc>().add(const BoardFetchListRequested());
  }

  @override
  void didUpdateWidget(covariant DashboardScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.openAccountRequest != null &&
        widget.openAccountRequest != oldWidget.openAccountRequest) {
      _currentNavIndex = 3;
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _toggleStar(String boardId) =>
      context.read<BoardBloc>().add(BoardStarToggled(boardId));

  Future<void> _showBoardActions(Board board) async {
    if (board.ownerId != widget.currentUserId) return;
    if (board.isArchived) {
      await _confirmBoardArchive(board);
      return;
    }
    HapticFeedback.mediumImpact();
    final action = await showModalBottomSheet<_BoardAction>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Chỉnh sửa thông tin bảng'),
              onTap: () => Navigator.pop(sheetContext, _BoardAction.edit),
            ),
            ListTile(
              leading: const Icon(Icons.archive_outlined),
              title: const Text('Lưu trữ bảng'),
              onTap: () => Navigator.pop(sheetContext, _BoardAction.archive),
            ),
            ListTile(
              leading: Icon(
                Icons.delete_outline_rounded,
                color: Theme.of(sheetContext).colorScheme.error,
              ),
              title: const Text('Xóa bảng'),
              onTap: () => Navigator.pop(sheetContext, _BoardAction.delete),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (action == _BoardAction.edit) _openCreateBoardScreen(board: board);
    if (action == _BoardAction.archive) await _confirmBoardArchive(board);
    if (action == _BoardAction.delete) _showDeleteBoardDialog(board);
  }

  Future<void> _confirmBoardArchive(Board board) async {
    final archive = !board.isArchived;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(archive ? 'Lưu trữ bảng' : 'Mở lại bảng'),
        content: Text(
          archive
              ? 'Bảng “${board.title}” sẽ được ẩn khỏi danh sách chính. Bạn có thể mở lại bảng trong mục Đã lưu trữ.'
              : 'Bảng “${board.title}” sẽ trở về danh sách bảng công việc.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(archive ? 'Lưu trữ' : 'Mở lại bảng'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    context.read<BoardBloc>().add(
      BoardArchiveSubmitted(boardId: board.id, isArchived: archive),
    );
  }

  void _showDeleteBoardDialog(Board board) {
    if (widget.currentUserId != null && board.ownerId != widget.currentUserId) {
      return;
    }
    HapticFeedback.mediumImpact();
    showDialog(
      context: context,
      builder: (_) => BoardDeleteDialog(
        boardTitle: board.title,
        onConfirm: () =>
            context.read<BoardBloc>().add(BoardDeleteRequested(board.id)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppTheme.overlayOf(context),
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: BlocListener<BoardBloc, BoardState>(
          listener: (context, state) {
            if (_currentNavIndex == 0 &&
                state is BoardLoaded &&
                state.errorMessage != null) {
              showAppSnackBar(context, state.errorMessage!);
            }
          },
          child: IndexedStack(
            index: _currentNavIndex,
            children: [
              _currentNavIndex == 0
                  ? SafeArea(
                      bottom: false,
                      child: Stack(
                        children: [
                          // Luồng nội dung cuộn chính
                          RefreshIndicator(
                            onRefresh: () async {
                              context.read<BoardBloc>().add(
                                const BoardFetchListRequested(),
                              );
                            },
                            color: Theme.of(context).colorScheme.primary,
                            backgroundColor: Theme.of(context)
                                .colorScheme
                                .surface,
                            child: CustomScrollView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              slivers: [
                                // Tiêu đề bảng việc và các thao tác tìm kiếm, thông báo.
                                SliverToBoxAdapter(
                                  child: DashboardHeader(
                                    isSearching: _isSearching,
                                    searchQuery: _searchQuery,
                                    searchController: _searchController,
                                    unreadCount: _getUnreadNotificationCount(
                                      context,
                                    ),
                                    onSearchChanged: (value) =>
                                        setState(() => _searchQuery = value),
                                    onClearSearch: () {
                                      _searchController.clear();
                                      setState(() => _searchQuery = '');
                                    },
                                    onCloseSearch: () {
                                      _searchController.clear();
                                      setState(() {
                                        _isSearching = false;
                                        _searchQuery = '';
                                      });
                                    },
                                    onOpenSearch: () =>
                                        setState(() => _isSearching = true),
                                    onNotifications: _navigateToNotifications,
                                    onOpenInviteLink: () async {
                                      final value = await showDialog<String>(
                                        context: context,
                                        builder: (_) =>
                                            const BoardInviteLinkEntry(),
                                      );
                                      if (context.mounted && value != null) {
                                        context
                                            .read<BoardInviteLinkInbox?>()
                                            ?.receive(value);
                                      }
                                    },
                                  ),
                                ),

                                // 2. Main Content tu BLoC
                                BlocBuilder<BoardBloc, BoardState>(
                                  builder: (context, state) =>
                                      DashboardBoardList(
                                        currentUserId: widget.currentUserId,
                                        state: state,
                                        activeFilter: _activeFilter,
                                        searchQuery: _searchQuery,
                                        starredBoardIds: state is BoardLoaded
                                            ? state.boards
                                                  .where(
                                                    (board) => board.isStarred,
                                                  )
                                                  .map((board) => board.id)
                                                  .toSet()
                                            : const <String>{},
                                        onFilterChanged: (filter) => setState(
                                          () => _activeFilter = filter,
                                        ),
                                        onToggleStar: _toggleStar,
                                        onOpen: _navigateToBoardDetail,
                                        onManage: _showBoardActions,
                                        onRetry: () =>
                                            context.read<BoardBloc>().add(
                                              const BoardFetchListRequested(),
                                            ),
                                        onClearSearch: () {
                                          _searchController.clear();
                                          setState(() => _searchQuery = '');
                                        },
                                        onCreate: _openCreateBoardScreen,
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    )
                  : const SizedBox.shrink(),
              TickerMode(
                enabled: _currentNavIndex == 1,
                child: _myTasksOpened
                    ? context.read<MyTasksBuilder>()(() => _selectNav(3))
                    : const SizedBox.shrink(),
              ),
              _currentNavIndex == 2
                  ? const NotificationScreen()
                  : const SizedBox.shrink(),
              _currentNavIndex == 3
                  ? const ProfileScreen()
                  : const SizedBox.shrink(),
            ],
          ),
        ),
        bottomNavigationBar: BottomNavBar(
          currentIndex: _currentNavIndex,
          unreadNotificationsCount: _getUnreadNotificationCount(context),
          onTap: _selectNav,
        ),
        floatingActionButton:
            _currentNavIndex == 0 && _activeFilter != archivedBoardsFilter
            ? FloatingActionButton(
                backgroundColor: Theme.of(context).colorScheme.primary,
                foregroundColor: Theme.of(context).colorScheme.onPrimary,
                elevation: 6,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                onPressed: _openCreateBoardScreen,
                child: const Icon(Icons.add_rounded, size: 26),
              )
            : null,
      ),
    );
  }

  void _openCreateBoardScreen({Board? board}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BlocProvider.value(
          value: context.read<BoardBloc>(),
          child: CreateBoardScreen(board: board),
        ),
      ),
    );
  }

  void _navigateToBoardDetail(Board board) {
    if (_isNavigating) return;
    _isNavigating = true;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => context.read<BoardDetailBuilder>()(board),
      ),
    ).then((_) {
      if (mounted) {
        context.read<BoardBloc>().add(
          const BoardFetchListRequested(silent: true),
        );
        setState(() {
          _isNavigating = false;
        });
      }
    });
  }
}

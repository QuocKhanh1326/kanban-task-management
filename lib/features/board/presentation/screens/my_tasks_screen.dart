import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/theme/app_theme.dart';
import '../bloc/my_tasks_cubit.dart';
import '../../domain/entities/assigned_task.dart';
import '../../domain/entities/board_member.dart';
import '../widgets/card_feed_avatar.dart';
import '../widgets/my_task_tile.dart';
import '../widgets/my_tasks_controls.dart';
import '../widgets/my_tasks_summary.dart';

class MyTasksScreen extends StatefulWidget {
  const MyTasksScreen({
    super.key,
    this.onProfileTap,
    required this.onOpenTask,
    this.avatarUrl,
    this.displayName,
    this.currentUserId,
    this.now = DateTime.now,
  });

  final VoidCallback? onProfileTap;
  final Future<void> Function(AssignedTask) onOpenTask;
  final String? avatarUrl;
  final String? displayName;
  final String? currentUserId;
  final DateTime Function() now;

  @override
  State<MyTasksScreen> createState() => _MyTasksScreenState();
}

class _MyTasksScreenState extends State<MyTasksScreen>
    with WidgetsBindingObserver {
  final _searchController = TextEditingController();
  String _query = '';
  int _category = 0;
  String? _boardId;
  bool _opening = false;
  bool? _tickerEnabled;
  Timer? _midnightTimer;

  void _cancelMidnightRefresh() {
    _midnightTimer?.cancel();
    _midnightTimer = null;
  }

  void _scheduleMidnightRefresh() {
    _cancelMidnightRefresh();
    if (!mounted || _tickerEnabled == false) return;
    final current = widget.now().toLocal();
    final nextMidnight = DateTime(current.year, current.month, current.day + 1);
    final remaining = nextMidnight.difference(current);
    final delay = remaining > Duration.zero
        ? remaining
        : const Duration(seconds: 1);
    _midnightTimer = Timer(delay, () {
      if (!mounted) return;
      setState(() {});
      _scheduleMidnightRefresh();
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didUpdateWidget(covariant MyTasksScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.now != widget.now) {
      _scheduleMidnightRefresh();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final enabled = TickerMode.valuesOf(context).enabled;
    final wasDisabled = _tickerEnabled == false;
    _tickerEnabled = enabled;
    if (enabled) {
      if (wasDisabled) {
        // Khi tab hiện lại, đọc thay đổi cục bộ mà không yêu cầu đồng bộ mới.
        context.read<MyTasksCubit>().load(localOnly: true);
      }
      _scheduleMidnightRefresh();
    } else {
      _cancelMidnightRefresh();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      context.read<MyTasksCubit>().load();
      if (mounted) {
        setState(() {});
        _scheduleMidnightRefresh();
      }
    } else if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      _cancelMidnightRefresh();
    }
  }

  @override
  void dispose() {
    _cancelMidnightRefresh();
    WidgetsBinding.instance.removeObserver(this);
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _open(AssignedTask task) async {
    if (_opening) return;
    _opening = true;
    try {
      await widget.onOpenTask(task);
    } finally {
      _opening = false;
    }
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: AppTheme.overlayOf(context),
    child: Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _header(),
            Expanded(
              child: BlocBuilder<MyTasksCubit, MyTasksState>(
                builder: (context, state) {
                  // Lần đầu sau cài mới chưa có snapshot đầy đủ: tránh hiển thị số đếm tạm gây hiểu nhầm.
                  final initialSyncing =
                      !state.snapshot.hasSnapshot &&
                      (state.loading || state.refreshing) &&
                      !state.snapshot.isOffline &&
                      state.error == null;
                  if (initialSyncing) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const CircularProgressIndicator(),
                            const SizedBox(height: 16),
                            Text(
                              'Đang đồng bộ danh sách công việc...',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }
                  final now = widget.now();
                  final tasks = state.snapshot.tasks;
                  final selectedBoard =
                      state.snapshot.boards.any((board) => board.id == _boardId)
                      ? _boardId
                      : null;
                  final query = _query.trim().toLowerCase();
                  final filtered =
                      tasks
                          .where(
                            (task) =>
                                (_category == 0 ||
                                    task.card.isCompleted ==
                                        (_category == 2)) &&
                                (selectedBoard == null ||
                                    task.board.id == selectedBoard) &&
                                (task.card.title.toLowerCase().contains(
                                      query,
                                    ) ||
                                    task.board.title.toLowerCase().contains(
                                      query,
                                    )),
                          )
                          .toList()
                        ..sort((a, b) {
                          final left = a.card.dueDate;
                          final right = b.card.dueDate;
                          if (left == null && right != null) return 1;
                          if (right == null && left != null) return -1;
                          final order = left?.compareTo(right!) ?? 0;
                          if (order == 0) {
                            return a.card.id.compareTo(b.card.id);
                          }
                          return order;
                        });
                  final groups = <TaskDateGroup, List<AssignedTask>>{};
                  for (final task in filtered) {
                    (groups[task.dateGroup(now)] ??= []).add(task);
                  }
                  var semanticOffset = 0;
                  final taskSlivers = <Widget>[];
                  for (final group in TaskDateGroup.values) {
                    final rows = groups[group];
                    if (rows == null) continue;
                    taskSlivers.addAll(
                      _group(group, rows, now, state, semanticOffset),
                    );
                    semanticOffset += rows.length;
                  }
                  return RefreshIndicator(
                    onRefresh: () => context.read<MyTasksCubit>().load(),
                    child: CustomScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      semanticChildCount: filtered.length,
                      slivers: [
                        SliverPadding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          sliver: SliverMainAxisGroup(
                            slivers: [
                              SliverList.list(
                                addSemanticIndexes: false,
                                children: [
                                  const SizedBox(height: 12),
                                  MyTasksSummary(tasks: tasks, now: now),
                                  const SizedBox(height: 14),
                                  MyTasksControls(
                                    controller: _searchController,
                                    onSearch: (value) =>
                                        setState(() => _query = value),
                                    category: _category,
                                    onCategory: (value) =>
                                        setState(() => _category = value),
                                    tasks: tasks,
                                    boards: state.snapshot.boards,
                                    boardId: selectedBoard,
                                    onBoard: (value) =>
                                        setState(() => _boardId = value),
                                  ),
                                  if (state.loading || state.refreshing)
                                    const LinearProgressIndicator(minHeight: 2),
                                  if (state.snapshot.isOffline ||
                                      !state.snapshot.hasSnapshot ||
                                      state.syncPending)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 12,
                                      ),
                                      child: Text(
                                        state.snapshot.isOffline
                                            ? 'Đang ngoại tuyến. Hiển thị công việc đã lưu trên thiết bị.'
                                            : state.syncPending
                                            ? 'Đang đồng bộ trong nền. Bạn vẫn có thể sử dụng dữ liệu đã lưu.'
                                            : 'Danh sách từ dữ liệu đã lưu có thể chưa đầy đủ. Đang chờ đồng bộ.',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                  if (state.error != null)
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            state.error!,
                                            style: TextStyle(
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .error,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ),
                                        TextButton(
                                          onPressed: () => context
                                              .read<MyTasksCubit>()
                                              .load(),
                                          child: const Text('Thử lại'),
                                        ),
                                      ],
                                    ),
                                  const SizedBox(height: 14),
                                  if (!state.loading && filtered.isEmpty)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 24,
                                      ),
                                      child: Text(
                                        tasks.isEmpty
                                            ? (state.snapshot.hasSnapshot
                                                  ? 'Bạn chưa được giao công việc nào.'
                                                  : 'Chưa có công việc được giao trong dữ liệu đã lưu.')
                                            : 'Không có công việc khớp bộ lọc.',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              ...taskSlivers,
                              const SliverToBoxAdapter(
                                child: SizedBox(height: 36),
                              ),
                            ],
                          ),
                        ),
                      ],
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

  Widget _header() => Container(
    padding: const EdgeInsets.fromLTRB(20, 12, 16, 12),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      border: Border(
        bottom: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      ),
    ),
    child: Row(
      children: [
        Expanded(
          child: Text(
            'Việc của tôi',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w900,
              color: Theme.of(context).colorScheme.onSurface,
              letterSpacing: -0.3,
            ),
          ),
        ),
        IconButton(
          tooltip: 'Mở Tài khoản',
          onPressed: widget.onProfileTap,
          iconSize: 48,
          constraints: const BoxConstraints.tightFor(width: 48, height: 48),
          padding: EdgeInsets.zero,
          icon: CardFeedAvatar(
            size: 44,
            showBorder: false,
            avatarUrl: widget.avatarUrl,
            userName: widget.displayName,
          ),
        ),
      ],
    ),
  );

  List<Widget> _group(
    TaskDateGroup group,
    List<AssignedTask> rows,
    DateTime now,
    MyTasksState state,
    int semanticOffset,
  ) {
    final (title, color) = switch (group) {
      TaskDateGroup.overdue => ('QUÁ HẠN', Theme.of(context).colorScheme.error),
      TaskDateGroup.today => ('HÔM NAY', Theme.of(context).colorScheme.primary),
      TaskDateGroup.upcoming => (
        'SẮP TỚI',
        Theme.of(context).colorScheme.onSurfaceVariant,
      ),
      TaskDateGroup.undated => (
        'CHƯA CÓ HẠN',
        Theme.of(context).colorScheme.onSurfaceVariant,
      ),
      TaskDateGroup.completed => ('HOÀN THÀNH', AppTheme.successOf(context)),
    };
    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: color,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '${rows.length}',
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Divider(
                  color: Theme.of(context).colorScheme.outlineVariant,
                  height: 1,
                ),
              ),
            ],
          ),
        ),
      ),
      SliverList.builder(
        key: ValueKey(group),
        itemCount: rows.length,
        semanticIndexOffset: semanticOffset,
        findChildIndexCallback: (key) {
          final index = rows.indexWhere(
            (task) => ValueKey(task.card.id) == key,
          );
          return index < 0 ? null : index;
        },
        itemBuilder: (context, index) {
          final task = rows[index];
          final user = widget.currentUserId;
          final canWrite =
              user == null ||
              BoardMember.canWriteBoard(
                user,
                task.board.id,
                task.members,
                ownerId: task.board.ownerId,
              );
          return MyTaskTile(
            key: ValueKey(task.card.id),
            assigned: task,
            now: now,
            saving: state.saving.contains(task.card.id),
            onToggle: canWrite
                ? () => context.read<MyTasksCubit>().toggle(task)
                : null,
            onOpen: () => _open(task),
          );
        },
      ),
      const SliverToBoxAdapter(child: SizedBox(height: 16)),
    ];
  }
}

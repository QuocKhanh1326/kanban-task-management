import 'package:flutter/material.dart';

import '../../../../core/theme/app_typography.dart';
import '../../domain/entities/board.dart';
import '../bloc/board_state.dart';
import 'board_card_widget.dart';
import 'starred_board_card_widget.dart';
import 'dashboard_filters.dart';
import 'dashboard_empty_state.dart';

class DashboardBoardList extends StatelessWidget {
  final BoardState state;
  final String activeFilter, searchQuery;
  final String? currentUserId;
  final Set<String> starredBoardIds;
  final ValueChanged<String> onFilterChanged, onToggleStar;
  final ValueChanged<Board> onOpen, onManage;
  final VoidCallback onRetry, onClearSearch, onCreate;
  const DashboardBoardList({
    super.key,
    required this.state,
    required this.activeFilter,
    required this.searchQuery,
    required this.starredBoardIds,
    required this.onFilterChanged,
    required this.onToggleStar,
    required this.onOpen,
    required this.onManage,
    required this.onRetry,
    required this.onClearSearch,
    required this.onCreate,
    this.currentUserId,
  });

  VoidCallback? _manageAction(Board board) =>
      currentUserId == null || board.ownerId == currentUserId
      ? () => onManage(board)
      : null;
  @override
  Widget build(BuildContext context) {
    final state = this.state;
    if (state is BoardLoading) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: Center(
          child: CircularProgressIndicator(
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
      );
    }

    if (state is BoardFailureState) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.error_outline_rounded,
                  size: 48,
                  color: Theme.of(context).colorScheme.error,
                ),
                const SizedBox(height: 12),
                Text(
                  state.message,
                  textAlign: TextAlign.center,
                  style: AppTypography.bodyMedium,
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: onRetry,
                  child: const Text('Thử lại'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (state is BoardLoaded) {
      final showArchived = activeFilter == archivedBoardsFilter;
      final allBoards = state.boards.where(
        (board) =>
            board.isArchived == showArchived &&
            (!showArchived || board.ownerId == currentUserId),
      );

      final displayStarred = allBoards.where((b) {
        if (showArchived) return false;
        final isStarred = starredBoardIds.contains(b.id);
        if (!isStarred) return false;
        if (searchQuery.trim().isEmpty) return true;
        final q = searchQuery.trim().toLowerCase();
        return b.title.toLowerCase().contains(q);
      }).toList();

      final filteredBoards = allBoards
          .where((b) {
            if (activeFilter == 'Tất cả' || activeFilter == 'All') {
              return true;
            }
            if (activeFilter == 'Hoạt động' || activeFilter == 'Active') {
              return !b.isArchived;
            }
            if (activeFilter == 'Cá nhân' || activeFilter == 'Personal') {
              return b.isPrivate;
            }
            if (activeFilter == 'Chia sẻ' || activeFilter == 'Shared') {
              return !b.isPrivate;
            }
            return true;
          })
          .where((b) {
            if (searchQuery.trim().isEmpty) {
              return true;
            }
            final q = searchQuery.trim().toLowerCase();
            final matchesTitle = b.title.toLowerCase().contains(q);
            final matchesDesc =
                b.description != null &&
                b.description!.toLowerCase().contains(q);
            return matchesTitle || matchesDesc;
          })
          .toList();

      filteredBoards.sort((a, b) {
        final aStarred = starredBoardIds.contains(a.id);
        final bStarred = starredBoardIds.contains(b.id);
        if (aStarred && !bStarred) return -1;
        if (!aStarred && bStarred) return 1;
        if (a.createdAt != null && b.createdAt != null) {
          return b.createdAt!.compareTo(a.createdAt!);
        }
        return 0;
      });

      return SliverMainAxisGroup(
        slivers: [
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (displayStarred.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.star_rounded,
                              size: 16,
                              color: Color(0xFFFBBF24),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'BẢNG ĐÃ GHIM',
                              style: AppTypography.label.copyWith(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.8,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                        Text(
                          '${displayStarred.length} bảng',
                          style: AppTypography.bodySmall.copyWith(
                            fontSize: 11,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    height: 142,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      itemCount: displayStarred.length,
                      itemBuilder: (context, index) {
                        final board = displayStarred[index];
                        return StarredBoardCardWidget(
                          board: board.copyWith(isStarred: true),
                          onTap: () => onOpen(board),
                          onToggleStar: () => onToggleStar(board.id),
                          onLongPress: _manageAction(board),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 16),
                ],

                Padding(
                  padding: EdgeInsets.fromLTRB(
                    20,
                    displayStarred.isEmpty ? 18 : 6,
                    20,
                    6,
                  ),
                  child: Text(
                    showArchived ? 'BẢNG ĐÃ LƯU TRỮ' : 'TẤT CẢ BẢNG CÔNG VIỆC',
                    style: AppTypography.label.copyWith(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.8,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                DashboardFilters(
                  activeFilter: activeFilter,
                  onSelected: onFilterChanged,
                ),
                const SizedBox(height: 16),

                if (filteredBoards.isEmpty &&
                    showArchived &&
                    searchQuery.trim().isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: Text('Chưa có bảng đã lưu trữ.')),
                  )
                else if (filteredBoards.isEmpty)
                  DashboardEmptyState(
                    searchQuery: searchQuery,
                    onClearSearch: onClearSearch,
                    onCreate: onCreate,
                  ),
              ],
            ),
          ),
          if (filteredBoards.isNotEmpty)
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              sliver: SliverList.builder(
                itemCount: filteredBoards.length,
                itemBuilder: (context, index) {
                  final board = filteredBoards[index];
                  return BoardCardWidget(
                    key: ValueKey(board.id),
                    board: board.copyWith(
                      isStarred: starredBoardIds.contains(board.id),
                    ),
                    onTap: () => showArchived ? onManage(board) : onOpen(board),
                    onToggleStar: showArchived
                        ? null
                        : () => onToggleStar(board.id),
                    onLongPress: showArchived ? null : _manageAction(board),
                  );
                },
              ),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 100)),
        ],
      );
    }

    return const SliverToBoxAdapter(child: SizedBox.shrink());
  }
}

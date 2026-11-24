import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/services/offline_sync_events.dart';
import '../core/widgets/short_slide_route.dart';
import '../features/auth/presentation/bloc/auth_bloc.dart';
import '../features/auth/presentation/bloc/auth_state.dart'
    show AuthAuthenticated;
import '../features/board/presentation/bloc/card_bloc.dart';
import '../features/board/presentation/bloc/card_event.dart';
import '../features/board/presentation/bloc/card_state.dart';
import '../features/board/presentation/bloc/label_bloc.dart';
import '../features/board/presentation/bloc/my_tasks_cubit.dart';
import '../features/board/data/datasources/card_remote_data_source.dart';
import '../features/board/data/datasources/label_remote_data_source.dart';
import '../features/board/data/datasources/my_tasks_remote_data_source.dart';
import '../features/board/data/repositories/card_repository_impl.dart';
import '../features/board/data/repositories/label_repository_impl.dart';
import '../features/board/data/repositories/my_tasks_repository_impl.dart';
import '../features/board/domain/entities/assigned_task.dart';
import '../features/board/domain/entities/kanban_card.dart';
import '../features/board/domain/repositories/board_repository.dart';
import '../features/board/presentation/card_detail_builder.dart';
import '../features/board/presentation/screens/my_tasks_screen.dart';

class MyTasksRoute extends StatelessWidget {
  const MyTasksRoute({
    super.key,
    required this.accountId,
    required this.currentAccountId,
    required this.client,
    required this.boards,
    required this.onProfileTap,
  });

  final String accountId;
  final String? Function() currentAccountId;
  final SupabaseClient client;
  final BoardRepository boards;
  final VoidCallback onProfileTap;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => MyTasksCubit(
        repository: MyTasksRepositoryImpl(
          accountId: accountId,
          currentAccountId: currentAccountId,
          remoteDataSource: MyTasksRemoteDataSource(client),
        ),
        cards: CardRepositoryImpl(
          remoteDataSource: CardRemoteDataSourceImpl(client: client),
          parentRepository: boards,
        ),
        changes: OfflineSyncEvents.completions.stream
            .where((id) => id == accountId && currentAccountId() == accountId)
            .map((_) {}),
      )..load(),
      child: Builder(
        builder: (context) {
          final auth = context.watch<AuthBloc>().state;
          final profile = auth is AuthAuthenticated && auth.user.id == accountId
              ? auth.user
              : null;
          return MyTasksScreen(
            currentUserId: accountId,
            avatarUrl: profile?.avatarUrl,
            displayName: profile?.fullName ?? profile?.email,
            onProfileTap: onProfileTap,
            onOpenTask: (task) async {
              final cubit = context.read<MyTasksCubit>();
              await Navigator.of(context).push<void>(
                shortSlideRoute<void>(
                  context,
                  (_) => _MyTaskDetailRoute(
                    task: task,
                    client: client,
                    boards: boards,
                  ),
                ),
              );
              if (!cubit.isClosed) await cubit.load(localOnly: true);
            },
          );
        },
      ),
    );
  }
}

class _MyTaskDetailRoute extends StatefulWidget {
  const _MyTaskDetailRoute({
    required this.task,
    required this.client,
    required this.boards,
  });
  final AssignedTask task;
  final SupabaseClient client;
  final BoardRepository boards;

  @override
  State<_MyTaskDetailRoute> createState() => _MyTaskDetailRouteState();
}

class _MyTaskDetailRouteState extends State<_MyTaskDetailRoute> {
  late final CardBloc _cards;
  late final LabelBloc _labels;
  late KanbanCard _base;

  @override
  void initState() {
    super.initState();
    _base = widget.task.card;
    _cards = CardBloc(
      repository: CardRepositoryImpl(
        remoteDataSource: CardRemoteDataSourceImpl(client: widget.client),
        parentRepository: widget.boards,
      ),
    )..add(CardsFetchRequested(_base.boardId));
    _labels = LabelBloc(
      repository: LabelRepositoryImpl(
        remoteDataSource: LabelRemoteDataSourceImpl(client: widget.client),
      ),
    );
  }

  @override
  void dispose() {
    _cards.close();
    _labels.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MultiBlocProvider(
    providers: [
      BlocProvider.value(value: _cards),
      BlocProvider.value(value: _labels),
    ],
    child: context.read<CardDetailBuilder>()(
      card: widget.task.card,
      boardTitle: widget.task.board.title,
      columns: widget.task.columns,
      members: widget.task.members,
      onUpdateCard: (updated) {
        if (_cards.isClosed) return;
        final state = _cards.state;
        if (state is CardLoaded) {
          for (final card in state.cards) {
            if (card.id == updated.id) {
              _base = card;
              break;
            }
          }
        }
        _cards.add(
          CardUpdated(card: updated, boardId: updated.boardId, base: _base),
        );
        _base = updated;
      },
      onDeleteCard: () {
        if (!_cards.isClosed) {
          _cards.add(CardDeleted(cardId: _base.id, boardId: _base.boardId));
        }
      },
    ),
  );
}

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/board/domain/entities/board.dart';
import '../features/board/domain/repositories/board_repository.dart';
import '../features/board/data/repositories/card_repository_impl.dart';
import '../features/board/domain/repositories/card_repository.dart';
import '../features/board/data/repositories/label_repository_impl.dart';
import '../features/board/domain/repositories/label_repository.dart';
import '../features/board/data/datasources/card_remote_data_source.dart';
import '../features/board/data/datasources/label_remote_data_source.dart';
import '../features/board/presentation/bloc/column_bloc.dart';
import '../features/board/presentation/bloc/column_event.dart';
import '../features/board/presentation/bloc/card_bloc.dart';
import '../features/board/presentation/bloc/card_event.dart';
import '../features/board/presentation/bloc/label_bloc.dart';
import '../features/board/presentation/bloc/label_event.dart';
import '../features/board/presentation/screens/board_detail_screen.dart';

class BoardDetailRoute extends StatefulWidget {
  final Board board;
  final BoardRepository boardRepository;
  final SupabaseClient client;

  const BoardDetailRoute({
    super.key,
    required this.board,
    required this.boardRepository,
    required this.client,
  });

  @override
  State<BoardDetailRoute> createState() => _BoardDetailRouteState();
}

class _BoardDetailRouteState extends State<BoardDetailRoute> {
  late final BoardRepository _boardRepository;
  late final CardRepository _cardRepository;
  late final LabelRepository _labelRepository;
  late final ColumnBloc _columnBloc;
  late final CardBloc _cardBloc;
  late final LabelBloc _labelBloc;

  @override
  void initState() {
    super.initState();
    final client = widget.client;
    _boardRepository = widget.boardRepository;
    _cardRepository = CardRepositoryImpl(
      remoteDataSource: CardRemoteDataSourceImpl(client: client),
      parentRepository: _boardRepository,
    );
    _labelRepository = LabelRepositoryImpl(
      remoteDataSource: LabelRemoteDataSourceImpl(client: client),
    );

    final initialColumns = _boardRepository.getCachedColumns(widget.board.id);
    final initialCards = _cardRepository.getCachedCards(widget.board.id);

    _columnBloc = ColumnBloc(
      repository: _boardRepository,
      initialColumns: initialColumns,
    )..add(ColumnFetchRequested(
        widget.board.id,
        silent: initialColumns != null && initialColumns.isNotEmpty,
      ));
    _cardBloc = CardBloc(
      repository: _cardRepository,
      initialCards: initialCards,
    )..add(CardsFetchRequested(
        widget.board.id,
        silent: initialCards != null && initialCards.isNotEmpty,
      ));
    _labelBloc = LabelBloc(repository: _labelRepository)
      ..add(LabelsRequested(boardId: widget.board.id));
  }

  @override
  void dispose() {
    _columnBloc.close();
    _cardBloc.close();
    _labelBloc.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider<ColumnBloc>.value(value: _columnBloc),
        BlocProvider<CardBloc>.value(value: _cardBloc),
        BlocProvider<LabelBloc>.value(value: _labelBloc),
      ],
      child: BoardDetailScreen(
        board: widget.board,
        memberRepository: _boardRepository,
        currentUserId: widget.client.auth.currentUser?.id,
      ),
    );
  }
}

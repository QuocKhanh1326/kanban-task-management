import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/errors/failures.dart';
import '../core/services/network_info_service.dart';
import '../features/board/data/repositories/public_board_reader.dart';
import '../features/board/data/repositories/public_board_attachments.dart';
import '../features/board/presentation/bloc/column_bloc.dart';
import '../features/board/presentation/bloc/column_event.dart';
import '../features/board/presentation/bloc/card_bloc.dart';
import '../features/board/presentation/bloc/card_event.dart';
import '../features/board/presentation/bloc/label_bloc.dart';
import '../features/board/presentation/bloc/label_event.dart';
import '../features/board/presentation/board_detail_builder.dart';
import '../features/board/presentation/card_detail_builder.dart';
import '../features/board/presentation/screens/board_detail_screen.dart';
import '../features/board/presentation/screens/card_detail_screen.dart';
import '../features/board/domain/entities/kanban_card.dart';
import '../features/board/domain/entities/board_column.dart';
import '../features/board/domain/entities/board_member.dart';
import '../features/comment/presentation/bloc/comment_bloc.dart';
import '../features/comment/presentation/bloc/comment_event.dart';
import '../features/attachment/presentation/bloc/attachment_bloc.dart';
import '../features/attachment/presentation/bloc/attachment_event.dart';

/// Cổng xem kiểm tra lại quyền độc lập với RLS Realtime khi bảng thành riêng tư.
class PublicBoardRoute extends StatefulWidget {
  const PublicBoardRoute({
    super.key,
    required this.boardId,
    required this.accountId,
    required this.client,
    required this.currentAccountId,
    this.network,
  });
  final String boardId, accountId;
  final SupabaseClient client;
  final String? Function() currentAccountId;
  final NetworkInfoService? network;
  @override
  State<PublicBoardRoute> createState() => _PublicBoardRouteState();
}

class _PublicBoardRouteState extends State<PublicBoardRoute>
    with WidgetsBindingObserver {
  late final NetworkInfoService _network;
  final _navigator = GlobalKey<NavigatorState>();
  late PublicBoardReader _reader;
  StreamSubscription<bool>? _connection;
  StreamSubscription<AuthState>? _auth;
  Timer? _timer;
  String? _error;
  bool _loaded = false, _checking = false, _foreground = true;
  int _ticks = 0;
  bool get _current => mounted && widget.currentAccountId() == widget.accountId;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _network = widget.network ?? NetworkInfoService();
    _reader = PublicBoardReader(
      client: widget.client,
      boardId: widget.boardId,
      accountId: widget.accountId,
      currentAccountId: widget.currentAccountId,
      isConnected: () => _network.isConnected,
    );
    _connection = _network.onConnectivityChanged.listen((online) {
      if (!online && _loaded && !_reader.joined) {
        _lock('Cần kết nối mạng để xem bảng công khai.');
      }
    });
    _auth = widget.client.auth.onAuthStateChange.listen((_) {
      if (widget.currentAccountId() != widget.accountId) {
        _lock('Phiên xem đã kết thúc.');
      }
    });
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      await _reader.load();
      if (!_current) return;
      setState(() => _loaded = true);
      if (!_reader.joined) {
        _timer = Timer.periodic(
          const Duration(seconds: 2),
          (_) => unawaited(_verify()),
        );
      }
    } catch (e) {
      _lock(e is Failure ? e.message : 'Không thể mở bảng.');
    }
  }

  Future<void> _verify() async {
    if (_checking || !_current || _error != null || !_foreground) return;
    _checking = true;
    try {
      await _reader.verifyAccess();
      if (++_ticks % 5 == 0) await _reader.load();
    } catch (e) {
      _lock(e is Failure ? e.message : 'Không thể xác nhận quyền xem bảng.');
    } finally {
      _checking = false;
    }
  }

  void _lock(String message) {
    if (!mounted || _error != null) return;
    // Đóng cả hộp xem tệp được mở ở Navigator gốc trước khi gỡ cây chi tiết.
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) {
      Navigator.of(context).popUntil((candidate) => candidate == route);
    }
    _timer?.cancel();
    setState(() => _error = message);
    unawaited(_reader.dispose());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground && _loaded && !_reader.joined) unawaited(_verify());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _connection?.cancel();
    _auth?.cancel();
    unawaited(_reader.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null || !_loaded) {
      return Scaffold(
        appBar: AppBar(title: const Text('Xem bảng')),
        body: Center(
          child: _error == null
              ? const CircularProgressIndicator()
              : Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(_error!, textAlign: TextAlign.center),
                ),
        ),
      );
    }
    if (_reader.joined) {
      return context.read<BoardDetailBuilder>()(_reader.board);
    }
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (!didPop &&
            !(await _navigator.currentState!.maybePop()) &&
            context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: _PublicBoardCanvas(
        reader: _reader,
        navigatorKey: _navigator,
        onBack: () => Navigator.of(context).pop(),
      ),
    );
  }
}

class _PublicBoardCanvas extends StatefulWidget {
  const _PublicBoardCanvas({
    required this.reader,
    required this.navigatorKey,
    required this.onBack,
  });
  final PublicBoardReader reader;
  final GlobalKey<NavigatorState> navigatorKey;
  final VoidCallback onBack;
  @override
  State<_PublicBoardCanvas> createState() => _PublicBoardCanvasState();
}

class _PublicBoardCanvasState extends State<_PublicBoardCanvas> {
  late final ColumnBloc _columns;
  late final CardBloc _cards;
  late final LabelBloc _labels;
  @override
  void initState() {
    super.initState();
    final r = widget.reader;
    _columns = ColumnBloc(
      repository: r,
      initialColumns: r.getCachedColumns(r.boardId),
    )..add(ColumnFetchRequested(r.boardId, silent: true));
    _cards = CardBloc(repository: r, initialCards: r.getCachedCards(r.boardId))
      ..add(CardsFetchRequested(r.boardId, silent: true));
    _labels = LabelBloc(repository: r)
      ..add(LabelsRequested(boardId: r.boardId));
  }

  @override
  void dispose() {
    unawaited(_columns.close());
    unawaited(_cards.close());
    unawaited(_labels.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MultiBlocProvider(
    providers: [
      BlocProvider<ColumnBloc>.value(value: _columns),
      BlocProvider<CardBloc>.value(value: _cards),
      BlocProvider<LabelBloc>.value(value: _labels),
    ],
    child: RepositoryProvider<CardDetailBuilder>.value(
      value:
          ({
            required card,
            required boardTitle,
            required columns,
            members,
            required onUpdateCard,
            required onDeleteCard,
            initialScrollToComments,
            targetCommentId,
            autoFocusComment,
            initialReplyUserName,
          }) => _PublicCardRoute(
            reader: widget.reader,
            card: card,
            boardTitle: boardTitle,
            columns: columns,
            members: members ?? const [],
          ),
      child: Navigator(
        key: widget.navigatorKey,
        onGenerateRoute: (_) => MaterialPageRoute<void>(
          builder: (_) => BoardDetailScreen(
            board: widget.reader.board,
            memberRepository: widget.reader,
            currentUserId: widget.reader.accountId,
            publicView: true,
            onBack: widget.onBack,
          ),
        ),
      ),
    ),
  );
}

class _PublicCardRoute extends StatefulWidget {
  const _PublicCardRoute({
    required this.reader,
    required this.card,
    required this.boardTitle,
    required this.columns,
    required this.members,
  });
  final PublicBoardReader reader;
  final KanbanCard card;
  final String boardTitle;
  final List<BoardColumn> columns;
  final List<BoardMember> members;
  @override
  State<_PublicCardRoute> createState() => _PublicCardRouteState();
}

class _PublicCardRouteState extends State<_PublicCardRoute> {
  late final CommentBloc _comments;
  late final AttachmentBloc _attachments;
  late final PublicBoardAttachments _files;
  @override
  void initState() {
    super.initState();
    _files = PublicBoardAttachments(widget.reader);
    _comments = CommentBloc(
      repository: widget.reader,
      realtimeManagedByApp: true,
    )..add(CommentsLoadRequested(widget.card.id));
    _attachments = AttachmentBloc(repository: _files)
      ..add(LoadAttachmentsEvent(widget.card.id));
  }

  @override
  void dispose() {
    unawaited(_comments.close());
    unawaited(_attachments.close());
    unawaited(_files.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CardDetailScreen(
    card: widget.card,
    boardTitle: widget.boardTitle,
    columns: widget.columns,
    members: widget.members,
    commentBloc: _comments,
    attachmentBloc: _attachments,
    currentUserId: widget.reader.accountId,
    publicView: true,
    onUpdateCard: (_) {},
    onDeleteCard: () {},
  );
}

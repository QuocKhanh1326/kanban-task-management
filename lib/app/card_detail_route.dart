import '../features/board/presentation/card_detail_builder.dart';
import '../features/board/presentation/screens/card_detail_screen.dart';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/comment/presentation/bloc/comment_bloc.dart';
import '../features/auth/presentation/bloc/auth_bloc.dart';
import '../features/auth/presentation/bloc/auth_state.dart';
import '../features/comment/presentation/bloc/comment_event.dart';
import '../features/comment/data/datasources/comment_remote_data_source.dart';
import '../features/comment/data/repositories/comment_repository.dart';
import '../features/attachment/presentation/bloc/attachment_bloc.dart';
import '../features/attachment/presentation/bloc/attachment_event.dart';
import '../features/attachment/data/datasources/attachment_remote_data_source.dart';
import '../features/attachment/data/repositories/attachment_repository_impl.dart';

class CardDetailRoute extends StatefulWidget {
  final String cardId;
  final SupabaseClient client;
  final Widget Function(CommentBloc, AttachmentBloc, String?, String?) builder;
  const CardDetailRoute({
    super.key,
    required this.cardId,
    required this.client,
    required this.builder,
  });
  @override
  State<CardDetailRoute> createState() => _CardDetailRouteState();
}

class _CardDetailRouteState extends State<CardDetailRoute> {
  late final CommentBloc _comments;
  late final AttachmentBloc _attachments;
  @override
  void initState() {
    super.initState();
    _comments = CommentBloc(
      realtimeManagedByApp: true,
      repository: CommentRepositoryImpl(
        remoteDataSource: CommentRemoteDataSourceImpl(client: widget.client),
      ),
    )..add(CommentsLoadRequested(widget.cardId));
    _attachments = AttachmentBloc(
      repository: AttachmentRepositoryImpl(
        remoteDataSource: AttachmentRemoteDataSourceImpl(client: widget.client),
      ),
    )..add(LoadAttachmentsEvent(widget.cardId));
  }

  @override
  void dispose() {
    _comments.close();
    _attachments.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    User? user;
    try {
      user = widget.client.auth.currentUser;
    } on AuthException {
      // Client dùng token bên ngoài không cung cấp phiên GoTrue cho giao diện.
    }
    final authState = context.watch<AuthBloc?>()?.state;
    final profileAvatar =
        authState is AuthAuthenticated && authState.user.id == user?.id
        ? authState.user.avatarUrl?.trim()
        : null;
    final metaAvatar = (user?.userMetadata?['avatar_url'] ??
            user?.userMetadata?['picture']) as String?;
    return widget.builder(
      _comments,
      _attachments,
      user?.id,
      profileAvatar?.isNotEmpty == true
          ? profileAvatar
          : (metaAvatar != null && metaAvatar.trim().isNotEmpty
              ? metaAvatar.trim()
              : null),
    );
  }
}

CardDetailBuilder createCardDetailBuilder(SupabaseClient Function() client) =>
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
    }) => CardDetailRoute(
      cardId: card.id,
      client: client(),
      builder: (comments, attachments, userId, avatar) => CardDetailScreen(
        card: card,
        boardTitle: boardTitle,
        columns: columns,
        members: members ?? const [],
        onUpdateCard: onUpdateCard,
        onDeleteCard: onDeleteCard,
        commentBloc: comments,
        attachmentBloc: attachments,
        currentUserId: userId,
        currentUserAvatar: avatar,
        initialScrollToComments: initialScrollToComments ?? false,
        targetCommentId: targetCommentId,
        autoFocusComment: autoFocusComment ?? false,
        initialReplyUserName: initialReplyUserName,
      ),
    );

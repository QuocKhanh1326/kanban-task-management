import 'package:flutter/widgets.dart';

import '../domain/entities/kanban_card.dart';
import '../domain/entities/board_column.dart';
import '../domain/entities/board_member.dart';

typedef CardDetailBuilder = Widget Function({
  required KanbanCard card,
  required String boardTitle,
  required List<BoardColumn> columns,
  List<BoardMember>? members,
  required ValueChanged<KanbanCard> onUpdateCard,
  required VoidCallback onDeleteCard,
  bool? initialScrollToComments,
  String? targetCommentId,
  bool? autoFocusComment,
  String? initialReplyUserName,
});

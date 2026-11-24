import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../bloc/card_bloc.dart';
import '../bloc/card_event.dart';
import '../bloc/card_state.dart';
import '../bloc/column_bloc.dart';
import '../bloc/column_event.dart';
import '../bloc/label_bloc.dart';
import '../../domain/entities/board_member.dart';
import '../../domain/entities/kanban_card.dart';
import '../../domain/entities/board_column.dart';
import '../card_detail_builder.dart';
import 'kanban_card_column.dart';

import 'kanban_column_header.dart';
import 'kanban_create_card_dialog.dart';
import 'kanban_add_card_button.dart';

class KanbanColumnView extends StatefulWidget {
  final BoardColumn column;
  final String boardId;
  final String boardTitle;
  final List<BoardColumn> allColumns;
  final List<BoardMember> members;
  final double columnWidth;
  final bool readOnly;
  final VoidCallback onDelete;
  final VoidCallback? onArchive;
  final void Function(Offset globalPos)? onHorizontalDragUpdate;
  final bool Function(KanbanCard)? cardFilter;
  final ValueListenable<CardDragInfo> cardDragNotifier;
  final void Function(KanbanCard card) onCardDragStarted;
  final void Function(String columnId, int hoverIndex) onCardDragHover;
  final void Function(String columnId) onCardDragLeave;
  final VoidCallback onCardDragEnded;
  final void Function(KanbanCard card, String targetColumnId, int targetIndex)
  onCardDropped;

  const KanbanColumnView({
    super.key,
    required this.column,
    required this.boardId,
    required this.boardTitle,
    required this.allColumns,
    this.members = const [],
    this.columnWidth = 320.0,
    this.readOnly = false,
    required this.onDelete,
    this.onArchive,
    this.onHorizontalDragUpdate,
    this.cardFilter,
    required this.cardDragNotifier,
    required this.onCardDragStarted,
    required this.onCardDragHover,
    required this.onCardDragLeave,
    required this.onCardDragEnded,
    required this.onCardDropped,
  });

  @override
  State<KanbanColumnView> createState() => _KanbanColumnViewState();
}

class _KanbanColumnViewState extends State<KanbanColumnView>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  void _showAddCardDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => KanbanCreateCardDialog(onCreate: _createCard),
    );
  }

  void _createCard(String title) {
    if (!widget.readOnly && title.isNotEmpty) {
      context.read<CardBloc>().add(
        CardQuickCreated(
          boardId: widget.boardId,
          columnId: widget.column.id,
          title: title,
        ),
      );
    }
  }

  Future<void> _openCardDetail(KanbanCard card) async {
    final labelBloc = context.read<LabelBloc>();
    final cardBloc = context.read<CardBloc>();
    var editBase = card;
    void saveEdits(KanbanCard updated) {
      if (!mounted || widget.readOnly) return;
      final state = cardBloc.state;
      if (state is CardLoaded) {
        for (final latest in state.cards) {
          if (latest.id == updated.id) {
            editBase = latest;
            break;
          }
        }
      }
      cardBloc.add(
        CardUpdated(card: updated, boardId: widget.boardId, base: editBase),
      );
      editBase = updated;
    }

    final updatedCard = await Navigator.push<KanbanCard>(
      context,
      MaterialPageRoute(
        builder: (sheetContext) => MultiBlocProvider(
          providers: [
            BlocProvider.value(value: labelBloc),
            BlocProvider.value(value: cardBloc),
          ],
          child: context.read<CardDetailBuilder>()(
            card: card,
            boardTitle: widget.boardTitle,
            columns: widget.allColumns,
            members: widget.members,
            onUpdateCard: saveEdits,
            onDeleteCard: () {
              if (!mounted || widget.readOnly) return;
              cardBloc.add(
                CardDeleted(cardId: card.id, boardId: widget.boardId),
              );
            },
          ),
        ),
      ),
    );
    if (!mounted) return;
    if (updatedCard != null && updatedCard != editBase) {
      saveEdits(updatedCard);
    }
    cardBloc.add(CardsFetchRequested(widget.boardId, silent: true));
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return BlocSelector<CardBloc, CardState, CardLoaded>(
      selector: (state) {
        if (state is! CardLoaded) return const CardLoaded([]);
        return CardLoaded(
          state.cards
              .where((card) => card.columnId == widget.column.id)
              .toList(),
        );
      },
      builder: (context, selected) {
        final filter = widget.cardFilter;
        final columnCards =
            (filter == null
                  ? selected.cards.toList()
                  : selected.cards.where(filter).toList())
              ..sort((a, b) => a.position.compareTo(b.position));

        return KanbanCardColumn(
          readOnly: widget.readOnly,
          columnId: widget.column.id,
          columnWidth: widget.columnWidth,
          cards: columnCards,
          cardDragNotifier: widget.cardDragNotifier,
          onOpenCard: _openCardDetail,
          onHorizontalDragUpdate: widget.onHorizontalDragUpdate,
          onCardDragStarted: widget.onCardDragStarted,
          onCardDragHover: widget.onCardDragHover,
          onCardDragLeave: widget.onCardDragLeave,
          onCardDragEnded: widget.onCardDragEnded,
          onCardDropped: widget.onCardDropped,
          header: KanbanColumnHeader(
            readOnly: widget.readOnly,
            title: widget.column.title,
            cardCount: columnCards.length,
            onRename: (title) => context.read<ColumnBloc>().add(
              ColumnUpdateTitleSubmitted(
                columnId: widget.column.id,
                newTitle: title,
                boardId: widget.boardId,
              ),
            ),
            onCreateCard: () => _showAddCardDialog(context),
            onDelete: widget.onDelete,
            onArchive: widget.onArchive,
          ),
          footer: widget.readOnly
              ? const SizedBox.shrink()
              : KanbanAddCardButton(
                  onPressed: () => _showAddCardDialog(context),
                ),
        );
      },
    );
  }
}

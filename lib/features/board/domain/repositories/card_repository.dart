import '../entities/kanban_card.dart';
import '../ordering/fractional_indexing.dart';

abstract class CardRepository {
  Future<List<PositionAssignment>> moveCardAtIndex({
    required String boardId,
    required String cardId,
    required String targetColumnId,
    required int index,
  });
  Future<List<KanbanCard>> fetchCards(String boardId);

  Stream<List<KanbanCard>> watchCards(String boardId);

  List<KanbanCard>? getCachedCards(String boardId) => null;

  Future<KanbanCard> createCard({
    required String boardId,
    required String columnId,
    required String title,
    double? position,
    String? description,
    String? id,
  });

  Future<void> updateCardPosition({
    required String cardId,
    required String targetColumnId,
    required double newPosition,
  });

  Future<void> updateCard(KanbanCard card, {KanbanCard? base});

  Future<void> deleteCard(String cardId);
}

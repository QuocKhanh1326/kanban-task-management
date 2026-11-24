import '../entities/kanban_card.dart';
import '../ordering/fractional_indexing.dart';

// Giao diện kho lưu trữ quản lý Thẻ công việc (CardRepository)
abstract class CardRepository {
  Future<List<PositionAssignment>> moveCardAtIndex({
    required String boardId,
    required String cardId,
    required String targetColumnId,
    required int index,
  });
  Future<List<KanbanCard>> fetchCards(String boardId);

  Stream<List<KanbanCard>> watchCards(String boardId);

  /// Lấy danh sách thẻ từ bộ nhớ đệm RAM (0ms) nếu đã từng nạp trước đó.
  List<KanbanCard>? getCachedCards(String boardId) => null;

  /// Không truyền vị trí thì thêm cuối theo dữ liệu cục bộ mới nhất.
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

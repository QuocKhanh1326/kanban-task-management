import '../entities/board_label.dart';

abstract class LabelRepository {
  Future<List<BoardLabel>> readCachedBoardLabels(String boardId);

  Future<List<BoardLabel>> fetchBoardLabels(String boardId);

  Future<BoardLabel> createLabel({
    required String boardId,
    required String name,
    required String colorHex,
  });

  Future<BoardLabel> updateLabel({
    required String labelId,
    required String name,
    required String colorHex,
  });

  Future<void> deleteLabel(String labelId);

  Future<void> assignLabelToCard({
    required String cardId,
    required String labelId,
  });

  Future<void> removeLabelFromCard({
    required String cardId,
    required String labelId,
  });
}

import '../entities/board_column.dart';
import '../ordering/fractional_indexing.dart';

abstract class ColumnRepository {
  Future<List<PositionAssignment>> moveColumnAtIndex({
    required String boardId,
    required String columnId,
    required int index,
  });
  Future<List<BoardColumn>> fetchColumns(String boardId);

  Stream<List<BoardColumn>> watchColumns(String boardId);

  List<BoardColumn>? getCachedColumns(String boardId) => null;

  Future<BoardColumn> createColumn({
    required String boardId,
    required String title,
    double? position,
  });

  Future<void> updateColumnTitle(String columnId, String newTitle);

  Future<void> setColumnArchived(String columnId, bool isArchived);

  Future<void> updateColumnPosition({
    required String columnId,
    required double newPosition,
  });

  Future<void> deleteColumn(String columnId);
}

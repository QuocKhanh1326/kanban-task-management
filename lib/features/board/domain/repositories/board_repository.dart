import '../entities/board.dart';
import 'column_repository.dart';
import 'board_member_repository.dart';

abstract class BoardRepository
    implements ColumnRepository, BoardMemberRepository {
  Future<List<Board>> fetchBoards();

  Future<List<Board>> readCachedBoards();

  Stream<List<Board>> watchBoards();

  Future<Board> getBoardById(String boardId);

  Future<Board> createBoard({
    required String title,
    String? description,
    String backgroundColor = '#6366F1',
    bool isPrivate = false,
  });

  Future<void> updateBoard(Board board);

  Future<void> archiveBoard(String boardId, bool isArchived);

  Future<void> deleteBoard(String boardId);

  Future<void> setStarred(String boardId, bool starred);
}

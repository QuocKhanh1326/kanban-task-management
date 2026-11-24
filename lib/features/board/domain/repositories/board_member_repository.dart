import '../entities/board_member.dart';
import '../entities/board_invitation.dart';

abstract class BoardMemberRepository {
  List<BoardMember>? getCachedMembers(String boardId) => null;

  Future<List<BoardMember>> getLocalMembers(String boardId) =>
      fetchBoardMembers(boardId);

  Future<List<BoardMember>> fetchBoardMembers(String boardId);

  Future<void> inviteMemberByEmail({
    required String boardId,
    required String email,
    String role = 'MEMBER',
  });

  Future<void> updateBoardMemberRole({
    required String memberId,
    required String role,
  });

  Future<void> removeBoardMember(String memberId);

  Future<BoardInvitation?> getBoardInvitation(String id);
  Future<List<BoardInvitation>> getPendingBoardInvitations(String boardId);
  Future<void> respondToBoardInvitation(String id, {required bool accept});
}

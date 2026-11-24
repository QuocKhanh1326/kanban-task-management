import '../entities/board_invitation.dart';
import '../entities/board_invite_link.dart';

abstract class BoardInviteLinkRepository {
  Future<BoardInviteLink> create(String boardId, String role);
  Future<void> revoke(String boardId);
  Future<BoardInvitation> preview(String token);
  Future<String> accept(String token);
}

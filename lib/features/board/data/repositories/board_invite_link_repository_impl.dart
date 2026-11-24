import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/errors/failures.dart';
import '../../../../core/services/network_info_service.dart';
import '../../domain/entities/board_invitation.dart';
import '../../domain/entities/board_invite_link.dart';
import '../../domain/repositories/board_invite_link_repository.dart';

class BoardInviteLinkRepositoryImpl implements BoardInviteLinkRepository {
  BoardInviteLinkRepositoryImpl({
    required this.client,
    required this.network,
    String? Function()? currentAccountId,
  }) : currentAccountId =
           currentAccountId ?? (() => client.auth.currentUser?.id);

  final SupabaseClient client;
  final NetworkInfoService network;
  final String? Function() currentAccountId;

  Future<T> _request<T>(
    String function,
    Map<String, dynamic> parameters,
    T Function(dynamic) decode,
  ) async {
    final account = currentAccountId();
    final session = client.auth.currentSession;
    if (account == null) {
      throw const ServerFailure('Vui lòng đăng nhập để xử lý lời mời.');
    }
    if (session != null && session.user.id != account) {
      throw const ServerFailure(
        'Tài khoản đã thay đổi. Vui lòng mở lại lời mời.',
      );
    }
    try {
      if (!await network.isConnected) {
        throw const ServerFailure('Cần kết nối mạng để xử lý lời mời.');
      }
      if (currentAccountId() != account) {
        throw const ServerFailure(
          'Tài khoản đã thay đổi. Vui lòng mở lại lời mời.',
        );
      }
      final request = client.rpc(function, params: parameters);
      // Giữ quyền của phiên đã bấm xác nhận, không mượn phiên mới khi đổi tài khoản.
      final data =
          await (session == null
                  ? request
                  : request.setHeader(
                      'Authorization',
                      'Bearer ${session.accessToken}',
                    ))
              .timeout(const Duration(seconds: 20));
      if (currentAccountId() != account) {
        throw const ServerFailure(
          'Tài khoản đã thay đổi. Vui lòng mở lại lời mời.',
        );
      }
      return decode(data);
    } on Failure {
      rethrow;
    } on PostgrestException catch (error) {
      throw ServerFailure(error.message);
    } catch (_) {
      throw const ServerFailure(
        'Không thể xử lý liên kết mời. Vui lòng thử lại.',
      );
    }
  }

  @override
  Future<BoardInviteLink> create(String boardId, String role) => _request(
    'create_board_invite_link',
    {'target_board': boardId, 'member_role': role},
    (data) => BoardInviteLink(
      token: data['token'] as String,
      role: data['role'] as String,
      expiresAt: DateTime.parse(data['expires_at'] as String),
    ),
  );

  @override
  Future<void> revoke(String boardId) =>
      _request('revoke_board_invite_links', {'target_board': boardId}, (_) {});

  @override
  Future<BoardInvitation> preview(String token) => _request(
    'preview_board_invite_link',
    {'link_token': token},
    (data) => BoardInvitation(
      id: token,
      boardId: data['board_id'] as String,
      boardTitle: data['board_title'] as String,
      inviteeEmail: '',
      role: data['role'] as String,
      status: data['status'] as String,
    ),
  );

  @override
  Future<String> accept(String token) => _request('accept_board_invite_link', {
    'link_token': token,
  }, (data) => data as String);
}

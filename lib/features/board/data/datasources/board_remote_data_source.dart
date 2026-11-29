import '../../../../core/database/app_database.dart';
import '../../../../core/database/delta_sync.dart';
import '../../../../core/errors/failures.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/board_member_model.dart';
import '../models/board_model.dart';
import '../models/column_model.dart';
import '../../domain/entities/board_invitation.dart';

// Giao diện nguồn dữ liệu thao tác với bảng và cột qua Supabase PostgREST
abstract class BoardRemoteDataSource {
  Future<BoardInvitation?> getBoardInvitation(String id);
  Future<List<BoardInvitation>> getPendingBoardInvitations(String boardId);
  Future<void> respondToBoardInvitation(String id, {required bool accept});
  Future<List<BoardModel>> getBoards({DateTime? lastSyncedAt});

  Future<BoardModel> getBoardById(String boardId);

  Future<BoardModel> createBoard({
    required String title,
    String? description,
    String backgroundColor = '#6366F1',
    bool isPrivate = false,
  });

  Future<void> updateBoard(BoardModel board);

  Future<void> archiveBoard(String boardId, bool isArchived);

  Future<void> setStarred(String boardId, bool starred);

  Future<void> deleteBoard(String boardId);

  Future<List<ColumnModel>> getColumns(
    String boardId, {
    DateTime? lastSyncedAt,
  });

  Future<ColumnModel> createColumn({
    String? id,
    required String boardId,
    required String title,
    required double position,
  });

  Future<void> updateColumnTitle(String columnId, String newTitle);

  Future<void> updateColumnPosition({
    required String columnId,
    required double newPosition,
  });

  Future<void> deleteColumn(String columnId);

  Future<List<BoardMemberModel>> getBoardMembers(String boardId);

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
}

// Triển khai BoardRemoteDataSource trực tiếp trên Supabase PostgREST
class BoardRemoteDataSourceImpl implements BoardRemoteDataSource {
  final SupabaseClient client;

  BoardRemoteDataSourceImpl({required this.client});

  @override
  Future<List<BoardModel>> getBoards({DateTime? lastSyncedAt}) async {
    AppDatabase.checkSession();
    // RLS trên Supabase sẽ tự động lọc các bảng người dùng có quyền truy cập
    final rows = await fetchDeltaRows(
      () => client
          .from('boards')
          .select(
            'id, title, description, background_color, background_image, is_private, is_archived, owner_id, created_at, updated_at',
          ),
      // Quyền thành viên có thể đổi mà thời gian cập nhật bảng không đổi.
    );
    final summaries = <String, Map<String, dynamic>>{};
    if (rows.isNotEmpty) {
      try {
        final raw = await client.rpc('get_dashboard_board_summaries');
        if (raw is List) {
          for (final item in raw) {
            if (item is Map) {
              final map = Map<String, dynamic>.from(item);
              final id = map['board_id'] as String?;
              if (id != null) summaries[id] = map;
            }
          }
        }
      } catch (_) {
        // Nếu máy chủ chưa có RPC hoặc đang chạy kiểm thử giả lập, giữ dữ liệu bảng nền.
      }
    }
    return rows.map((row) {
      final model = BoardModel.fromMap(row);
      final summary = summaries[model.id];
      if (summary == null) return model;
      return model.copyWith(
        totalTasks: (summary['total_tasks'] as num?)?.toInt() ?? 0,
        doneTasks: (summary['done_tasks'] as num?)?.toInt() ?? 0,
        membersCount: (summary['members_count'] as num?)?.toInt() ?? 0,
        memberPreviews: BoardModel.parseMemberPreviews(
          summary['member_previews'],
        ),
        isStarred: summary['is_starred'] == true,
        taskCountsKnown: true,
        hasServerSummary: true,
      );
    }).toList();
  }

  @override
  Future<BoardModel> getBoardById(String boardId) async {
    AppDatabase.checkSession();
    final response = await client
        .from('boards')
        .select()
        .eq('id', boardId)
        .single();

    return BoardModel.fromMap(response);
  }

  @override
  Future<BoardModel> createBoard({
    required String title,
    String? description,
    String backgroundColor = '#6366F1',
    bool isPrivate = false,
  }) async {
    AppDatabase.checkSession();
    final currentUserId = client.auth.currentUser?.id;
    if (currentUserId == null) {
      throw const AuthException('Nguoi dung chua dang nhap.');
    }

    // 1. Tạo bản ghi Bảng mới
    final boardData = {
      'title': title.trim(),
      if (description != null && description.trim().isNotEmpty)
        'description': description.trim(),
      'background_color': backgroundColor,
      'is_private': isPrivate,
      'owner_id': currentUserId,
    };

    final boardResponse = await client
        .from('boards')
        .insert(boardData)
        .select()
        .single();
    final newBoard = BoardModel.fromMap(boardResponse);

    // 2. Thêm chủ sở hữu vào bảng trung gian board_members với vai trò OWNER
    await client.from('board_members').insert({
      'board_id': newBoard.id,
      'user_id': currentUserId,
      'role': 'OWNER',
    });

    return newBoard;
  }

  @override
  Future<void> updateBoard(BoardModel board) async {
    AppDatabase.checkSession();
    await client
        .from('boards')
        .update({
          'title': board.title,
          'description': board.description,
          'background_color': board.backgroundColor,
          'is_private': board.isPrivate,
        })
        .eq('id', board.id)
        .select('id')
        .single();
  }

  @override
  Future<void> archiveBoard(String boardId, bool isArchived) async {
    AppDatabase.checkSession();
    await client
        .from('boards')
        .update({'is_archived': isArchived})
        .eq('id', boardId)
        .select('id')
        .single();
  }

  @override
  Future<void> setStarred(String boardId, bool starred) async {
    AppDatabase.checkSession();
    final userId = client.auth.currentUser?.id;
    if (userId == null) return;
    if (starred) {
      await client.from('board_stars').upsert({
        'user_id': userId,
        'board_id': boardId,
      });
    } else {
      await client
          .from('board_stars')
          .delete()
          .eq('user_id', userId)
          .eq('board_id', boardId);
    }
  }

  @override
  Future<void> deleteBoard(String boardId) async {
    AppDatabase.checkSession();
    await client
        .from('boards')
        .delete()
        .eq('id', boardId)
        .select('id')
        .single();
  }

  @override
  Future<List<ColumnModel>> getColumns(
    String boardId, {
    DateTime? lastSyncedAt,
  }) async {
    AppDatabase.checkSession();
    final rows = await fetchDeltaRows(
      () => client.from('columns').select().eq('board_id', boardId),
      lastSyncedAt: lastSyncedAt,
    );
    return rows.map(ColumnModel.fromMap).toList();
  }

  @override
  Future<ColumnModel> createColumn({
    String? id,
    required String boardId,
    required String title,
    required double position,
  }) async {
    AppDatabase.checkSession();
    final response = await client
        .from('columns')
        .insert({
          'id': ?id,
          'board_id': boardId,
          'title': title.trim(),
          'position': position,
        })
        .select()
        .single();

    return ColumnModel.fromMap(response);
  }

  @override
  Future<void> updateColumnTitle(String columnId, String newTitle) async {
    AppDatabase.checkSession();
    await client
        .from('columns')
        .update({'title': newTitle.trim()})
        .eq('id', columnId)
        .select('id')
        .single();
  }

  @override
  Future<void> updateColumnPosition({
    required String columnId,
    required double newPosition,
  }) async {
    AppDatabase.checkSession();
    await client
        .from('columns')
        .update({'position': newPosition})
        .eq('id', columnId)
        .select('id')
        .single();
  }

  @override
  Future<void> deleteColumn(String columnId) async {
    AppDatabase.checkSession();
    await client
        .from('columns')
        .delete()
        .eq('id', columnId)
        .select('id')
        .single();
  }

  @override
  Future<List<BoardMemberModel>> getBoardMembers(String boardId) async {
    AppDatabase.checkSession();
    final response = await client
        .from('board_members')
        .select(
          'id, board_id, user_id, role, joined_at, profiles(email, full_name, avatar_url)',
        )
        .eq('board_id', boardId)
        .order('joined_at', ascending: true)
        .order('id', ascending: true);

    return (response as List<dynamic>)
        .map((json) => BoardMemberModel.fromMap(json as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<void> inviteMemberByEmail({
    required String boardId,
    required String email,
    String role = 'MEMBER',
  }) async {
    AppDatabase.checkSession();
    final cleanEmail = email.trim().toLowerCase();
    await client
        .rpc(
          'send_board_invitation',
          params: {
            'target_board': boardId,
            'recipient_email': cleanEmail,
            'member_role': role,
          },
        )
        .timeout(const Duration(seconds: 20));
    AppDatabase.checkSession();
  }

  static BoardInvitation _invitation(Map<String, dynamic> row) =>
      BoardInvitation(
        id: row['id'] as String,
        boardId: row['board_id'] as String,
        boardTitle: row['board_title'] as String,
        inviteeEmail: row['invitee_email'] as String,
        role: row['role'] as String,
        status: row['status'] as String,
      );

  @override
  Future<BoardInvitation?> getBoardInvitation(String id) async {
    AppDatabase.checkSession();
    final row = await client
        .from('board_invitations')
        .select()
        .eq('id', id)
        .maybeSingle()
        .timeout(const Duration(seconds: 20));
    AppDatabase.checkSession();
    return row == null ? null : _invitation(row);
  }

  @override
  Future<List<BoardInvitation>> getPendingBoardInvitations(
    String boardId,
  ) async {
    AppDatabase.checkSession();
    final rows = await client
        .from('board_invitations')
        .select()
        .eq('board_id', boardId)
        .eq('status', 'PENDING')
        .order('created_at')
        .timeout(const Duration(seconds: 20));
    AppDatabase.checkSession();
    return rows.map(_invitation).toList();
  }

  @override
  Future<void> respondToBoardInvitation(
    String id, {
    required bool accept,
  }) async {
    AppDatabase.checkSession();
    await client
        .rpc(
          'respond_board_invitation',
          params: {'invitation_id': id, 'accept_invitation': accept},
        )
        .timeout(const Duration(seconds: 20));
    AppDatabase.checkSession();
  }

  @override
  Future<void> updateBoardMemberRole({
    required String memberId,
    required String role,
  }) async {
    AppDatabase.checkSession();
    final normalized = role.toUpperCase();
    if (normalized != 'MEMBER' && normalized != 'OBSERVER') {
      throw const ValidationFailure('Vai trò thành viên không hợp lệ.');
    }
    await client
        .from('board_members')
        .update({'role': normalized})
        .eq('id', memberId)
        .select('id, role')
        .single();
  }

  @override
  Future<void> removeBoardMember(String memberId) async {
    AppDatabase.checkSession();
    await client
        .from('board_members')
        .delete()
        .eq('id', memberId)
        .select('id')
        .single();
  }
}

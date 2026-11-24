import 'dart:async';
import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/errors/failures.dart';
import '../../domain/entities/board.dart';
import '../../domain/entities/board_column.dart';
import '../../domain/entities/board_invitation.dart';
import '../../domain/entities/board_member.dart';
import '../../domain/entities/board_label.dart';
import '../../domain/entities/kanban_card.dart';
import '../../domain/ordering/fractional_indexing.dart';
import '../../domain/repositories/column_repository.dart';
import '../../domain/repositories/card_repository.dart';
import '../../domain/repositories/label_repository.dart';
import '../../domain/repositories/board_member_repository.dart';
import '../../../comment/domain/repositories/comment_repository.dart';
import '../../../comment/domain/entities/comment.dart';
import '../../../comment/domain/entities/activity_log.dart';
import '../../../comment/data/models/comment_model.dart';
import '../../../comment/data/models/activity_log_model.dart';
import '../models/board_model.dart';
import '../models/column_model.dart';
import '../models/card_model.dart';
import '../models/label_model.dart';
import '../models/board_member_model.dart';

/// Dữ liệu khách chỉ tồn tại trong lượt xem; không truy cập SQLite hay hàng đợi ghi.
class PublicBoardReader
    implements
        ColumnRepository,
        CardRepository,
        LabelRepository,
        BoardMemberRepository,
        CommentRepository {
  PublicBoardReader({
    required this.client,
    required this.boardId,
    required this.accountId,
    required this.currentAccountId,
    required this.isConnected,
  });

  final SupabaseClient client;
  final String boardId, accountId;
  final String? Function() currentAccountId;
  final Future<bool> Function() isConnected;
  final _changes = StreamController<void>.broadcast();
  final _details = <String, Map<String, dynamic>>{};
  final _pending = <String, Future<Map<String, dynamic>>>{};
  Map<String, dynamic> _snapshot = {};
  String? _fingerprint;
  bool _disposed = false;
  bool get joined => _snapshot['joined'] == true;
  Board get board =>
      BoardModel.fromMap(Map<String, dynamic>.from(_snapshot['board']))
          .toEntity();

  void checkSession() {
    if (_disposed || currentAccountId() != accountId) {
      throw const PermissionFailure(
        'Phiên xem đã kết thúc. Vui lòng mở lại liên kết.',
      );
    }
  }

  Future<dynamic> request(String function, Map<String, dynamic> params) async {
    checkSession();
    final session = client.auth.currentSession;
    if (session != null && session.user.id != accountId) {
      throw const PermissionFailure('Tài khoản đã thay đổi.');
    }
    if (!await isConnected()) {
      throw const ServerFailure('Cần kết nối mạng để xem bảng công khai.');
    }
    checkSession();
    try {
      final rpc = client.rpc(function, params: params);
      final result =
          await (session == null
                  ? rpc
                  : rpc.setHeader(
                      'Authorization',
                      'Bearer ${session.accessToken}',
                    ))
              .timeout(const Duration(seconds: 5));
      checkSession();
      return result;
    } on Failure {
      rethrow;
    } on PostgrestException catch (error) {
      if (error.code == '42501') throw PermissionFailure(error.message);
      throw const ServerFailure(
        'Không thể tải bảng công khai. Vui lòng thử lại.',
      );
    } catch (_) {
      throw const ServerFailure(
        'Không thể xác nhận quyền xem bảng. Vui lòng thử lại.',
      );
    }
  }

  Future<void> load() async {
    final data = Map<String, dynamic>.from(
      await request('read_public_board', {'target_board': boardId}),
    );
    final fingerprint = jsonEncode(data);
    if (_fingerprint != fingerprint) {
      _snapshot = data;
      _fingerprint = fingerprint;
      _details.clear();
      _changes.add(null);
    }
  }

  Future<void> verifyAccess() async {
    if (await request('can_view_public_board', {'target_board': boardId}) !=
        true) {
      throw const PermissionFailure(
        'Bảng đã chuyển riêng tư hoặc không còn khả dụng.',
      );
    }
  }

  Future<Map<String, dynamic>> cardDetails(String cardId) async {
    checkSession();
    if (!getCachedCards(boardId).any((c) => c.id == cardId)) {
      throw const PermissionFailure('Thẻ không thuộc bảng đang xem.');
    }
    return _details[cardId] ??
        await (_pending[cardId] ??= _readDetails(cardId));
  }

  Future<Map<String, dynamic>> _readDetails(String cardId) async {
    try {
      final result = Map<String, dynamic>.from(
        await request('read_public_card', {'target_card': cardId}),
      );
      checkSession();
      return _details[cardId] = result;
    } finally {
      _pending.remove(cardId);
    }
  }

  List<T> _rows<T>(
    Map<String, dynamic> map,
    String key,
    T Function(Map<String, dynamic>) decode,
  ) => ((map[key] as List?) ?? [])
      .map((r) => decode(Map<String, dynamic>.from(r)))
      .toList();

  void _board(String id) {
    checkSession();
    if (id != boardId) throw const PermissionFailure();
  }

  @override
  List<BoardColumn> getCachedColumns(String id) {
    _board(id);
    return _rows(
      _snapshot,
      'columns',
      (r) => ColumnModel.fromMap(r).toEntity(),
    );
  }

  @override
  List<KanbanCard> getCachedCards(String id) {
    _board(id);
    return _rows(_snapshot, 'cards', (r) => CardModel.fromMap(r).toEntity());
  }

  @override
  List<BoardMember> getCachedMembers(String id) {
    _board(id);
    return _rows(
      _snapshot,
      'members',
      (r) => BoardMemberModel.fromMap(r).toEntity(),
    );
  }

  @override
  Future<List<BoardColumn>> fetchColumns(String id) async =>
      getCachedColumns(id);
  @override
  Future<List<KanbanCard>> fetchCards(String id) async => getCachedCards(id);
  @override
  Future<List<BoardMember>> fetchBoardMembers(String id) async =>
      getCachedMembers(id);
  @override
  Future<List<BoardMember>> getLocalMembers(String id) => fetchBoardMembers(id);
  @override
  Stream<List<BoardColumn>> watchColumns(String id) async* {
    yield getCachedColumns(id);
    await for (final _ in _changes.stream) {
      yield getCachedColumns(id);
    }
  }

  @override
  Stream<List<KanbanCard>> watchCards(String id) async* {
    yield getCachedCards(id);
    await for (final _ in _changes.stream) {
      yield getCachedCards(id);
    }
  }

  @override
  Future<List<BoardLabel>> fetchBoardLabels(String id) async {
    _board(id);
    return _rows(_snapshot, 'labels', (r) => LabelModel.fromMap(r).toEntity());
  }

  @override
  Future<List<BoardLabel>> readCachedBoardLabels(String id) =>
      fetchBoardLabels(id);
  @override
  Future<List<Comment>> getComments(String id) async => _rows(
    await cardDetails(id),
    'comments',
    (r) => CommentModel.fromMap(r).toEntity(),
  );
  @override
  Future<List<ActivityLog>> getActivityLogs(String id) async => _rows(
    await cardDetails(id),
    'activity_logs',
    (r) => ActivityLogModel.fromMap(r).toEntity(),
  );
  @override
  Stream<List<Comment>> watchComments(String id) async* {
    yield await getComments(id);
    await for (final _ in _changes.stream) {
      yield await getComments(id);
    }
  }

  @override
  CommentSubscription? subscribeCardRealtime({
    required String cardId,
    required void Function(Comment) onCommentInserted,
    required void Function(String) onCommentDeleted,
    required void Function(ActivityLog) onActivityLogInserted,
  }) => null;
  @override
  Future<void> unsubscribeCardChannel(CommentSubscription channel) =>
      channel.cancel();
  @override
  Future<BoardInvitation?> getBoardInvitation(String id) async => null;
  @override
  Future<List<BoardInvitation>> getPendingBoardInvitations(String id) async =>
      [];
  Future<T> _denied<T>() async => throw const PermissionFailure(
    'Khách xem bảng không có quyền thay đổi dữ liệu.',
  );
  @override
  Future<List<PositionAssignment>> moveColumnAtIndex({
    required String boardId,
    required String columnId,
    required int index,
  }) => _denied();
  @override
  Future<BoardColumn> createColumn({
    required String boardId,
    required String title,
    double? position,
  }) => _denied();
  @override
  Future<void> updateColumnTitle(String columnId, String newTitle) => _denied();
  @override
  Future<void> setColumnArchived(String columnId, bool isArchived) => _denied();
  @override
  Future<void> updateColumnPosition({
    required String columnId,
    required double newPosition,
  }) => _denied();
  @override
  Future<void> deleteColumn(String columnId) => _denied();
  @override
  Future<List<PositionAssignment>> moveCardAtIndex({
    required String boardId,
    required String cardId,
    required String targetColumnId,
    required int index,
  }) => _denied();
  @override
  Future<KanbanCard> createCard({
    required String boardId,
    required String columnId,
    required String title,
    double? position,
    String? description,
    String? id,
  }) => _denied();
  @override
  Future<void> updateCardPosition({
    required String cardId,
    required String targetColumnId,
    required double newPosition,
  }) => _denied();
  @override
  Future<void> updateCard(KanbanCard card, {KanbanCard? base}) => _denied();
  @override
  Future<void> deleteCard(String cardId) => _denied();
  @override
  Future<BoardLabel> createLabel({
    required String boardId,
    required String name,
    required String colorHex,
  }) => _denied();
  @override
  Future<BoardLabel> updateLabel({
    required String labelId,
    required String name,
    required String colorHex,
  }) => _denied();
  @override
  Future<void> deleteLabel(String labelId) => _denied();
  @override
  Future<void> assignLabelToCard({
    required String cardId,
    required String labelId,
  }) => _denied();
  @override
  Future<void> removeLabelFromCard({
    required String cardId,
    required String labelId,
  }) => _denied();
  @override
  Future<void> inviteMemberByEmail({
    required String boardId,
    required String email,
    String role = 'MEMBER',
  }) => _denied();
  @override
  Future<void> updateBoardMemberRole({
    required String memberId,
    required String role,
  }) => _denied();
  @override
  Future<void> removeBoardMember(String memberId) => _denied();
  @override
  Future<void> respondToBoardInvitation(String id, {required bool accept}) =>
      _denied();
  @override
  Future<Comment> addComment(String cardId, String content) => _denied();
  @override
  Future<Comment> updateComment(String commentId, String content) => _denied();
  @override
  Future<void> deleteComment(String commentId) => _denied();

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _snapshot = {};
    _details.clear();
    _pending.clear();
    await _changes.close();
  }
}

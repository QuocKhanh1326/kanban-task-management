import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/database/delta_sync.dart';
import '../models/board_member_model.dart';
import '../models/board_model.dart';
import '../models/card_model.dart';
import '../models/column_model.dart';
import 'card_remote_data_source.dart';

class MyTasksRemoteDataSource {
  MyTasksRemoteDataSource(this.client);

  final SupabaseClient client;

  Future<List<BoardModel>> getBoards() async =>
      (await fetchSnapshotRows(() => client.from('boards').select()))
          .map(BoardModel.fromMap)
          .toList();

  Future<List<CardModel>> getAssignedCards(
    String accountId,
  ) async => (await fetchSnapshotRows(
    () => client
        .from('cards')
        .select(
          '${CardRemoteDataSourceImpl.selection},assigned_to_me:card_assignees!inner(user_id)',
        )
        .eq('assigned_to_me.user_id', accountId),
  )).map(CardModel.fromMap).toList();

  Future<List<ColumnModel>> getColumns(List<String> boardIds) async {
    if (boardIds.isEmpty) return [];
    return (await fetchSnapshotRows(
      () => client.from('columns').select().inFilter('board_id', boardIds),
    )).map(ColumnModel.fromMap).toList();
  }

  Future<List<BoardMemberModel>> getMembers(List<String> boardIds) async {
    if (boardIds.isEmpty) return [];
    return (await fetchSnapshotRows(
      () => client
          .from('board_members')
          .select(
            'id,board_id,user_id,role,joined_at,profiles(id,email,full_name,avatar_url)',
          )
          .inFilter('board_id', boardIds),
    )).map(BoardMemberModel.fromMap).toList();
  }
}

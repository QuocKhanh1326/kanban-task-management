import 'package:sqflite/sqflite.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/database/delta_sync.dart';
import '../../../../core/database/sync_metadata_local_data_source.dart';
import '../sync/mutation_queue_local_data_source.dart';
import '../sync/mutation_types.dart';
import '../../../comment/data/datasources/comment_local_data_source.dart';
import '../../../comment/data/models/comment_model.dart';
import '../datasources/board_local_data_source.dart';
import '../datasources/card_dependency_local_data_source.dart';
import '../datasources/card_dependency_remote_data_source.dart';
import '../datasources/card_local_data_source.dart';
import '../datasources/card_remote_data_source.dart';
import '../models/board_model.dart';
import '../models/board_member_model.dart';
import '../models/card_dependency_model.dart';
import '../models/card_model.dart';
import '../models/column_model.dart';
import '../models/label_model.dart';

class OfflineCacheReconciler {
  final SupabaseClient client;
  final Database? database;
  OfflineCacheReconciler(this.client, {this.database});

  Future<bool> reconcile({
    Future<bool> Function()? sendPending,
  }) => AppDatabase.inAccount(() async {
    final queue = MutationQueueLocalDataSource(database: database);
    final boards = BoardLocalDataSource(database: database);
    final cards = CardLocalDataSource(database: database);
    final dependencies = CardDependencyLocalDataSource(database: database);
    final comments = CommentLocalDataSource(database: database);
    final boardRead = beginRemoteRead('boards', supersede: false);
    final visible = (await fetchSnapshotRows(
      () => client.from('boards').select(),
    )).map(BoardModel.fromMap).toList();
    if (!boardRead()) return false;
    var complete = true;
    await queue.transaction(() async {
      if (!boardRead()) {
        complete = false;
        return;
      }
      await boards.reconcileBoards(visible);
    });
    if (!complete) return false;
    for (final board in visible) {
      if (sendPending != null && !await sendPending()) return false;
      final cardRead = beginRemoteRead(
        'board_cards_${board.id}',
        supersede: false,
      );
      final columnRead = beginRemoteRead(
        'board_columns_${board.id}',
        supersede: false,
      );
      final columns = (await fetchSnapshotRows(
        () => client.from('columns').select().eq('board_id', board.id),
      )).map(ColumnModel.fromMap).toList();
      final remoteCards = (await fetchSnapshotRows(
        () => client
            .from('cards')
            .select(CardRemoteDataSourceImpl.selection)
            .eq('board_id', board.id),
      )).map(CardModel.fromMap).toList();
      final remoteComments = (await fetchSnapshotRows(
        () => client
            .from('comments')
            .select(
              'id,card_id,user_id,content,created_at,updated_at,profiles(id,email,full_name,avatar_url),cards!inner(board_id)',
            )
            .eq('cards.board_id', board.id),
      )).map(CommentModel.fromMap).toList();
      final labels = (await fetchSnapshotRows(
        () => client.from('labels').select().eq('board_id', board.id),
      )).map(LabelModel.fromMap).toList();
      final members = (await fetchSnapshotRows(
        () => client
            .from('board_members')
            .select(
              'id,board_id,user_id,role,joined_at,profiles(id,email,full_name,avatar_url)',
            )
            .eq('board_id', board.id),
      )).map(BoardMemberModel.fromMap).toList();
      final remoteDependencies = (await fetchSnapshotRows(
        () => client
            .from('card_dependencies')
            .select(CardDependencyRemoteDataSourceImpl.selection)
            .eq('board_id', board.id),
      )).map(CardDependencyModel.fromMap).toList();
      if (!cardRead() || !columnRead()) {
        complete = false;
        continue;
      }
      await queue.transaction(() async {
        if (!cardRead() || !columnRead()) {
          complete = false;
          return;
        }
        final db = await AppDatabase.executor(database, AppDatabase.instance);
        final protected = await queue.protectedEntityIds(
          protectFailedDeletes: false,
        );
        final activeProtected = await queue.protectedEntityIds(
          includeFailed: false,
        );
        final cached = {
          for (final row in await cards.getCards(board.id)) row.id: row,
        };
        final cardIds = remoteCards.map((row) => row.id).toSet();
        final commentIds = remoteComments.map((row) => row.id).toSet();
        final oldComments = await db.rawQuery(
          '''
          SELECT c.id, c.card_id FROM local_comments c
          JOIN local_cards p ON p.id = c.card_id WHERE p.board_id = ?
        ''',
          [board.id],
        );
        for (final row in oldComments) {
          if (!commentIds.contains(row['id']) &&
              !protected.contains(row['id']) &&
              !protected.contains(row['card_id'])) {
            await db.delete(
              AppDatabase.tableComments,
              where: 'id = ?',
              whereArgs: [row['id']],
            );
          }
        }
        await cards.saveColumns(
          board.id,
          columns.where((c) => !protected.contains(c.id)).toList(),
        );
        await cards.saveCards(
          board.id,
          remoteCards
              .where((c) => !protected.contains(c.id))
              .map((c) => c.copyWith(priority: cached[c.id]?.priority))
              .toList(),
        );
        for (final comment in remoteComments) {
          if (!protected.contains(comment.id) &&
              !protected.contains(comment.cardId)) {
            await comments.saveComment(comment);
          }
        }
        for (final id in cached.keys) {
          if (!cardIds.contains(id) &&
              !activeProtected.contains(id) &&
              !await queue.hasMutation(id, MutationType.createCard)) {
            await cards.deleteCard(id);
          }
        }
        final columnIds = columns.map((c) => c.id).toSet();
        for (final column in await cards.getColumns(
          board.id,
          includeArchived: true,
        )) {
          if (columnIds.contains(column.id) ||
              activeProtected.contains(column.id) ||
              await queue.hasMutation(column.id, MutationType.createColumn)) {
            continue;
          }
          final children = await db.query(
            AppDatabase.tableCards,
            where: 'column_id = ?',
            whereArgs: [column.id],
            limit: 1,
          );
          if (children.isEmpty) await cards.deleteColumn(column.id);
        }
        await boards.reconcileLabels(board.id, labels);
        final cachedDeps = await dependencies.getByBoard(board.id);
        final mergedDeps = <String, CardDependencyModel>{};
        for (final dep in remoteDependencies) {
          final edgeKey =
              'dep:${dep.predecessorCardId}:${dep.successorCardId}';
          if (!protected.contains(edgeKey) && !protected.contains(dep.id)) {
            mergedDeps[edgeKey] = dep;
          }
        }
        for (final dep in cachedDeps) {
          final edgeKey =
              'dep:${dep.predecessorCardId}:${dep.successorCardId}';
          if (protected.contains(edgeKey) || protected.contains(dep.id)) {
            mergedDeps[edgeKey] = dep;
          }
        }
        await dependencies.replaceBoardDependencies(
          board.id,
          mergedDeps.values.toList(),
        );
        await db.delete(
          AppDatabase.tableBoardMembers,
          where: 'board_id = ?',
          whereArgs: [board.id],
        );
        await boards.saveMembers(board.id, members);
        await SyncMetadataLocalDataSource(database: database).setLastSyncedAt(
          'board_card_snapshot:${board.id}',
          DateTime.now().toUtc(),
        );
      });
    }
    return complete && boardRead();
  });
}

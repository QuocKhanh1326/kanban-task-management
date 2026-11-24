import '../../../../core/database/app_database.dart';
import '../../../../core/database/delta_sync.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/card_model.dart';

// Giao diện nguồn dữ liệu thao tác với Thẻ công việc qua Supabase PostgREST
abstract class CardRemoteDataSource {
  Future<List<CardModel>> getCards(String boardId, {DateTime? lastSyncedAt});

  Future<List<CardModel>> getCardRelations(String boardId);

  Future<CardModel> createCard({
    required String boardId,
    required String columnId,
    required String title,
    required double position,
    String? description,
    String? id,
  });

  Future<void> updateCardPosition({
    required String cardId,
    required String targetColumnId,
    required double newPosition,
  });

  Future<void> updateCard(CardModel card, {Set<String>? fields});

  Future<void> deleteCard(String cardId);
}

// Triển khai CardRemoteDataSource trực tiếp trên Supabase PostgREST
class CardRemoteDataSourceImpl implements CardRemoteDataSource {
  static const selection = '''
          id, column_id, board_id, title, description, position,
          start_date, due_date, is_completed, cover_url, created_by, created_at, updated_at,
          subtasks(id, card_id, checklist_id, title, is_completed, position, created_at, updated_at),
          card_checklists(id, title),
          comments(id),
          attachments(id),
          card_labels(label:labels(id, board_id, name, color_hex, created_at)),
          card_assignees(id, user_id, assigned_at, profiles(id, email, full_name, avatar_url))
        ''';
  final SupabaseClient client;

  CardRemoteDataSourceImpl({required this.client});

  @override
  Future<List<CardModel>> getCards(
    String boardId, {
    DateTime? lastSyncedAt,
  }) async {
    AppDatabase.checkSession();
    final rows = await fetchDeltaRows(
      () => client.from('cards').select(selection).eq('board_id', boardId),
      lastSyncedAt: lastSyncedAt,
    );
    return rows.map(CardModel.fromMap).toList();
  }

  @override
  Future<List<CardModel>> getCardRelations(String boardId) async {
    AppDatabase.checkSession();
    final rows = await fetchDeltaRows(
      () => client
          .from('cards')
          .select('''
        id, updated_at, comments(id), attachments(id),
        subtasks(id, card_id, checklist_id, title, is_completed, position, created_at, updated_at),
        card_checklists(id, title),
        card_labels(label:labels(id, board_id, name, color_hex, created_at)),
        card_assignees(id, user_id, profiles(id, email, full_name, avatar_url))
      ''')
          .eq('board_id', boardId),
    );
    return rows
        .map(
          (row) => CardModel.fromMap({
            ...row,
            'board_id': boardId,
            'column_id': '',
            'title': '',
          }),
        )
        .toList();
  }

  @override
  Future<CardModel> createCard({
    required String boardId,
    required String columnId,
    required String title,
    required double position,
    String? description,
    String? id,
  }) async {
    AppDatabase.checkSession();
    final currentUserId = client.auth.currentUser?.id;

    final insertData = <String, dynamic>{
      'board_id': boardId,
      'column_id': columnId,
      'title': title.trim(),
      'description': description?.trim(),
      'position': position,
      'created_by': currentUserId,
    };
    if (id != null && id.isNotEmpty) {
      insertData['id'] = id;
    }

    final response = await client.from('cards').insert(insertData).select('''
      id, column_id, board_id, title, description, position,
      start_date, due_date, is_completed, cover_url, created_by, created_at, updated_at
    ''').single();

    return CardModel.fromMap(response);
  }

  @override
  Future<void> updateCardPosition({
    required String cardId,
    required String targetColumnId,
    required double newPosition,
  }) async {
    AppDatabase.checkSession();
    await client
        .from('cards')
        .update({'column_id': targetColumnId, 'position': newPosition})
        .eq('id', cardId)
        .select('id')
        .single();
  }

  @override
  Future<void> updateCard(CardModel card, {Set<String>? fields}) async {
    AppDatabase.checkSession();
    final values = <String, dynamic>{
      'title': card.title.trim(),
      'description': card.description?.trim(),
      'column_id': card.columnId,
      'position': card.position,
      'start_date': card.startDate?.toIso8601String(),
      'due_date': card.dueDate?.toIso8601String(),
      'is_completed': card.isCompleted,
      'cover_url': card.coverUrl,
    };
    if (fields != null) values.removeWhere((key, _) => !fields.contains(key));
    if (values.isEmpty) return;
    await client
        .from('cards')
        .update(values)
        .eq('id', card.id)
        .select('id')
        .single();
  }

  @override
  Future<void> deleteCard(String cardId) async {
    AppDatabase.checkSession();
    await client.from('cards').delete().eq('id', cardId).select('id').single();
  }
}

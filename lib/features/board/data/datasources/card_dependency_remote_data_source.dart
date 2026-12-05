import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/database/app_database.dart';
import '../models/card_dependency_model.dart';

abstract class CardDependencyRemoteDataSource {
  Future<List<CardDependencyModel>> getByBoard(String boardId);

  Future<CardDependencyModel> addDependency({
    required String id,
    required String boardId,
    required String predecessorCardId,
    required String successorCardId,
    String? createdBy,
  });

  Future<void> removeDependency({
    required String predecessorCardId,
    required String successorCardId,
  });
}

class CardDependencyRemoteDataSourceImpl
    implements CardDependencyRemoteDataSource {
  static const String selection =
      'id,board_id,predecessor_card_id,successor_card_id,created_by,created_at';

  final SupabaseClient client;

  CardDependencyRemoteDataSourceImpl({required this.client});

  @override
  Future<List<CardDependencyModel>> getByBoard(String boardId) async {
    AppDatabase.checkSession();
    final response = await client
        .from('card_dependencies')
        .select(selection)
        .eq('board_id', boardId)
        .order('created_at', ascending: true);
    return (response as List<dynamic>)
        .map((row) => CardDependencyModel.fromMap(row as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<CardDependencyModel> addDependency({
    required String id,
    required String boardId,
    required String predecessorCardId,
    required String successorCardId,
    String? createdBy,
  }) async {
    AppDatabase.checkSession();
    final response = await client
        .from('card_dependencies')
        .upsert(
          {
            'id': id,
            'board_id': boardId,
            'predecessor_card_id': predecessorCardId,
            'successor_card_id': successorCardId,
            'created_by': ?createdBy,
          },
          onConflict: 'predecessor_card_id,successor_card_id',
        )
        .select(selection)
        .single();
    return CardDependencyModel.fromMap(response);
  }

  @override
  Future<void> removeDependency({
    required String predecessorCardId,
    required String successorCardId,
  }) async {
    AppDatabase.checkSession();
    await client
        .from('card_dependencies')
        .delete()
        .eq('predecessor_card_id', predecessorCardId)
        .eq('successor_card_id', successorCardId);
  }
}

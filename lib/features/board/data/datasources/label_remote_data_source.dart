import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/database/delta_sync.dart';
import '../models/label_model.dart';

// Giao diện nguồn dữ liệu thao tác với Nhãn phân loại qua Supabase PostgREST
abstract class LabelRemoteDataSource {
  Future<List<LabelModel>> getBoardLabels(String boardId);

  Future<LabelModel> createLabel({
    required String boardId,
    required String name,
    required String colorHex,
  });

  Future<LabelModel> updateLabel({
    required String labelId,
    required String name,
    required String colorHex,
  });

  Future<void> deleteLabel(String labelId);

  Future<void> assignLabelToCard({
    required String cardId,
    required String labelId,
  });

  Future<void> removeLabelFromCard({
    required String cardId,
    required String labelId,
  });
}

// Triển khai LabelRemoteDataSource kết nối trực tiếp Supabase PostgREST
class LabelRemoteDataSourceImpl implements LabelRemoteDataSource {
  final SupabaseClient client;

  LabelRemoteDataSourceImpl({required this.client});

  @override
  Future<List<LabelModel>> getBoardLabels(String boardId) async {
    final response = await fetchSnapshotRows(
      () => client.from('labels').select().eq('board_id', boardId),
    );
    final labels = response.map(LabelModel.fromMap).toList();
    labels.sort((a, b) {
      final date = (a.createdAt ?? DateTime(1970)).compareTo(
        b.createdAt ?? DateTime(1970),
      );
      return date != 0 ? date : a.id.compareTo(b.id);
    });
    return labels;
  }

  @override
  Future<LabelModel> createLabel({
    required String boardId,
    required String name,
    required String colorHex,
  }) async {
    final response = await client
        .from('labels')
        .insert({'board_id': boardId, 'name': name, 'color_hex': colorHex})
        .select()
        .single();

    return LabelModel.fromMap(response);
  }

  @override
  Future<LabelModel> updateLabel({
    required String labelId,
    required String name,
    required String colorHex,
  }) async {
    final response = await client
        .from('labels')
        .update({'name': name, 'color_hex': colorHex})
        .eq('id', labelId)
        .select()
        .single();

    return LabelModel.fromMap(response);
  }

  @override
  Future<void> deleteLabel(String labelId) async {
    await client.from('labels').delete().eq('id', labelId);
  }

  @override
  Future<void> assignLabelToCard({
    required String cardId,
    required String labelId,
  }) async {
    await client.from('card_labels').upsert({
      'card_id': cardId,
      'label_id': labelId,
    });
  }

  @override
  Future<void> removeLabelFromCard({
    required String cardId,
    required String labelId,
  }) async {
    await client
        .from('card_labels')
        .delete()
        .eq('card_id', cardId)
        .eq('label_id', labelId);
  }
}

import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/database/app_database.dart';
import '../sync/pending_mutation_model.dart';
import '../sync/mutation_types.dart';

class OfflineMutationRemoteDataSource {
  final SupabaseClient client;
  OfflineMutationRemoteDataSource(this.client);

  Future<void> send(
    PendingMutationModel mutation,
  ) => AppDatabase.inAccount(() async {
    AppDatabase.checkSession();
    try {
      await _send(mutation);
    } on PostgrestException catch (error) {
      if (!['PGRST301', 'PGRST303', '401'].contains(error.code)) rethrow;
      AppDatabase.checkSession();
      await client.auth.refreshSession();
      AppDatabase.checkSession();
      await _send(mutation);
    }
  });

  Future<void> _send(PendingMutationModel mutation) async {
    final type = mutation.type;
    if (type == null || mutation.payloadMap.isEmpty) {
      throw const FormatException('Lệnh ngoại tuyến không hợp lệ.');
    }
    final account =
        AppDatabase.instance.accountId ?? client.auth.currentUser?.id;
    if (account == null) {
      throw const AuthException('Bạn cần đăng nhập để đồng bộ.');
    }
    final token = client.auth.currentSession?.accessToken;
    Future<T> execute<T>(PostgrestBuilder<T, dynamic, dynamic> query) async {
      AppDatabase.checkSession();
      final authenticated = token == null
          ? query
          : query.setHeader('Authorization', 'Bearer $token');
      final result = await authenticated.timeout(const Duration(seconds: 20));
      AppDatabase.checkSession();
      return result;
    }

    final payload = mutation.payloadMap;
    final table = switch (type) {
      MutationType.createBoard => 'boards',
      MutationType.createLabel => 'labels',
      MutationType.createChecklist ||
      MutationType.updateChecklist ||
      MutationType.deleteChecklist => 'card_checklists',
      MutationType.createCard ||
      MutationType.updateCard ||
      MutationType.moveCard ||
      MutationType.deleteCard => 'cards',
      MutationType.createColumn ||
      MutationType.updateColumn ||
      MutationType.moveColumn ||
      MutationType.deleteColumn => 'columns',
      MutationType.createSubtask ||
      MutationType.updateSubtask ||
      MutationType.deleteSubtask => 'subtasks',
      MutationType.createComment || MutationType.deleteComment => 'comments',
      MutationType.addLabel || MutationType.removeLabel => 'card_labels',
      MutationType.assignUser || MutationType.unassignUser => 'card_assignees',
      MutationType.addCardDependency ||
      MutationType.removeCardDependency => 'card_dependencies',
    };
    final relation =
        type == MutationType.addLabel ||
        type == MutationType.removeLabel ||
        type == MutationType.assignUser ||
        type == MutationType.unassignUser ||
        type == MutationType.addCardDependency ||
        type == MutationType.removeCardDependency;
    final fields = switch (table) {
      'boards' => [
        'title',
        'description',
        'background_color',
        'background_image',
        'is_private',
      ],
      'cards' => [
        'title',
        'description',
        'column_id',
        'position',
        'start_date',
        'due_date',
        'is_completed',
        'cover_url',
      ],
      'columns' => ['title', 'position', 'is_archived'],
      'subtasks' => ['title', 'position', 'is_completed', 'checklist_id'],
      'card_checklists' => ['title'],
      'comments' => ['content'],
      'labels' => ['name', 'color_hex'],
      _ => <String>[],
    };
    final data = <String, dynamic>{
      for (final key in fields)
        if (payload.containsKey(key)) key: payload[key],
    };
    if (data.containsKey('is_completed') ||
        data.containsKey('is_archived') ||
        data.containsKey('is_private')) {
      for (final key in ['is_completed', 'is_archived', 'is_private']) {
        if (!data.containsKey(key)) continue;
        final value = data[key];
        if (value != true && value != false && value != 0 && value != 1) {
          throw const FormatException(
            'Trạng thái trong lệnh ngoại tuyến không hợp lệ.',
          );
        }
        data[key] = value == true || value == 1;
      }
    }
    if (data['position'] is num && !(data['position'] as num).isFinite) {
      throw const FormatException('Vị trí không hợp lệ.');
    }
    String requiredId(String key) {
      final id = payload[key];
      if (id is! String || id.isEmpty) {
        throw const FormatException('Lệnh thiếu định danh liên kết.');
      }
      return id;
    }

    PostgrestFilterBuilder<T> identity<T>(PostgrestFilterBuilder<T> query) {
      if (table == 'card_dependencies') {
        return query
            .eq('predecessor_card_id', requiredId('predecessor_card_id'))
            .eq('successor_card_id', requiredId('successor_card_id'));
      }
      if (relation) {
        return query
            .eq('card_id', requiredId('card_id'))
            .eq(
              table == 'card_labels' ? 'label_id' : 'user_id',
              requiredId(table == 'card_labels' ? 'label_id' : 'user_id'),
            );
      }
      return query.eq('id', mutation.entityId);
    }

    if (type.isDelete ||
        type == MutationType.removeLabel ||
        type == MutationType.unassignUser ||
        type == MutationType.removeCardDependency) {
      final removed = await execute(
        identity(client.from(table).delete()).select('id'),
      );
      if (removed.length == 1) return;
      final remaining = await execute(
        identity(client.from(table).select('id')),
      );
      final parentTable =
          table == 'cards' ||
              table == 'columns' ||
              table == 'card_dependencies'
          ? 'boards'
          : 'cards';
      final parentId =
          payload[parentTable == 'boards' ? 'board_id' : 'card_id'];
      if (remaining.isEmpty && parentId is String) {
        final parent = await execute(
          client
              .from(parentTable)
              .select('id')
              .eq('id', parentId)
              .maybeSingle(),
        );
        if (parent != null) return;
      }
      throw const FormatException(
        'Chưa xác nhận được việc xóa hoặc quyền truy cập dữ liệu.',
      );
    }

    if (relation) {
      if (table == 'card_dependencies') {
        final values = {
          'id': requiredId('id'),
          'board_id': requiredId('board_id'),
          'predecessor_card_id': requiredId('predecessor_card_id'),
          'successor_card_id': requiredId('successor_card_id'),
          'created_by': account,
        };
        final existing = await execute(identity(client.from(table).select('id')));
        if (existing.isNotEmpty) return;
        final inserted = await execute(
          client
              .from(table)
              .upsert(
                values,
                onConflict: 'predecessor_card_id,successor_card_id',
                ignoreDuplicates: true,
              )
              .select('id'),
        );
        if (inserted.isEmpty &&
            (await execute(identity(client.from(table).select('id'))))
                .isEmpty) {
          throw const FormatException('Chưa xác nhận được phụ thuộc vừa gán.');
        }
        return;
      }
      final key = table == 'card_labels' ? 'label_id' : 'user_id';
      final values = {'card_id': requiredId('card_id'), key: requiredId(key)};
      final existing = await execute(identity(client.from(table).select('id')));
      if (existing.isNotEmpty) return;
      final inserted = await execute(
        client
            .from(table)
            .upsert(values, onConflict: 'card_id,$key', ignoreDuplicates: true)
            .select('id'),
      );
      if (inserted.isEmpty &&
          (await execute(identity(client.from(table).select('id')))).isEmpty) {
        throw const FormatException('Chưa xác nhận được quan hệ vừa gán.');
      }
      return;
    }

    if (type == MutationType.createBoard) {
      if (payload['owner_id'] != account ||
          data['title'] is! String ||
          (data['title'] as String).trim().isEmpty) {
        throw const FormatException('Chủ sở hữu hoặc tên bảng không hợp lệ.');
      }
      Future<bool> exists() async {
        final board = await execute(
          client
              .from('boards')
              .select('id,owner_id')
              .eq('id', mutation.entityId)
              .maybeSingle(),
        );
        if (board == null) return false;
        if (board['owner_id'] != account) {
          throw const FormatException(
            'Định danh bảng đã thuộc tài khoản khác.',
          );
        }
        return true;
      }

      if (!(mutation.retryCount > 0 && await exists())) {
        try {
          await execute(
            client
                .from('boards')
                .insert({...data, 'id': mutation.entityId, 'owner_id': account})
                .select('id')
                .single(),
          );
        } on PostgrestException catch (error) {
          if (error.code != '23505' || !await exists()) rethrow;
        }
      }
      Future<Map<String, dynamic>?> membership() => execute(
        client
            .from('board_members')
            .select('user_id,role')
            .eq('board_id', mutation.entityId)
            .eq('user_id', account)
            .maybeSingle(),
      );
      var member = await membership();
      if (member == null) {
        final rows = await execute(
          client
              .from('board_members')
              .upsert(
                {
                  'board_id': mutation.entityId,
                  'user_id': account,
                  'role': 'OWNER',
                },
                onConflict: 'board_id,user_id',
                ignoreDuplicates: true,
              )
              .select('user_id,role'),
        );
        member = rows.isNotEmpty ? rows.single : await membership();
      }
      if (member?['user_id'] != account || member?['role'] != 'OWNER') {
        throw const FormatException(
          'Chưa xác nhận được quyền chủ sở hữu của bảng.',
        );
      }
      return;
    }

    if (type.isCreate) {
      final parentKey =
          table == 'cards' || table == 'columns' || table == 'labels'
          ? 'board_id'
          : 'card_id';
      data[parentKey] = requiredId(parentKey);
      if (table == 'cards') requiredId('column_id');
      final textKey = table == 'comments'
          ? 'content'
          : table == 'labels'
          ? 'name'
          : 'title';
      if (data[textKey] is! String ||
          (table != 'labels' && (data[textKey] as String).trim().isEmpty) ||
          (table == 'labels' &&
              (data['color_hex'] is! String ||
                  (data['color_hex'] as String).isEmpty))) {
        throw const FormatException('Nội dung tạo mới không hợp lệ.');
      }
      Future<bool> alreadyCreated() async {
        final existing = await execute(
          client.from(table).select().eq('id', mutation.entityId).maybeSingle(),
        );
        if (existing != null) {
          if (existing[parentKey] != data[parentKey] ||
              (table == 'cards' && existing['created_by'] != account) ||
              (table == 'comments' && existing['user_id'] != account)) {
            throw const FormatException(
              'Định danh đã tồn tại nhưng không thuộc lệnh đang đồng bộ.',
            );
          }
          return true;
        }
        return false;
      }

      if (mutation.retryCount > 0 && await alreadyCreated()) return;
      data['id'] = mutation.entityId;
      if (table == 'cards') data['created_by'] = account;
      if (table == 'comments') data['user_id'] = account;
      try {
        await execute(client.from(table).insert(data).select('id').single());
      } on PostgrestException catch (error) {
        if (error.code != '23505' || !await alreadyCreated()) rethrow;
      }
      return;
    }

    if (data.isEmpty) return;
    final existing = await execute(
      client
          .from(table)
          .select(data.keys.join(','))
          .eq('id', mutation.entityId)
          .maybeSingle(),
    );
    if (existing == null) {
      throw const FormatException(
        'Dữ liệu đã bị xóa hoặc bạn không còn quyền truy cập.',
      );
    }
    if (data.entries.every((entry) => existing[entry.key] == entry.value)) {
      return;
    }
    AppDatabase.checkSession();
    await execute(
      client
          .from(table)
          .update(data)
          .eq('id', mutation.entityId)
          .select('id')
          .single(),
    );
  }
}

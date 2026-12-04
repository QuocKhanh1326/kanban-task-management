import '../../domain/attachment_file_types.dart';

import 'dart:io';
import 'dart:typed_data';

import '../../../../core/database/app_database.dart';
import '../../../../core/database/delta_sync.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/constants/supabase_constants.dart';
import '../models/attachment_model.dart';

abstract class AttachmentRemoteDataSource {
  Future<String> uploadToStorage({
    required String bucket,
    required String path,
    required File file,
    String? mimeType,
  });

  Future<AttachmentModel> insertAttachmentRecord({
    required String cardId,
    required String fileName,
    required String fileUrl,
    required String fileType,
    required int fileSize,
    String? uploadedBy,
  });

  Future<List<AttachmentModel>> getAttachments(String cardId);

  Future<Uint8List> downloadAttachment(String storagePath);

  Future<String> createSignedUrl({required String path, int expiresIn = 3600});

  Future<String> createCoverSignedUrl({
    required String path,
    int expiresIn = 3600,
  });

  String getCoverPublicUrl(String path);

  Future<void> deleteFromStorage({
    required String bucket,
    required String path,
  });

  Future<void> deleteAttachmentRecord(String attachmentId);

  Future<String?> getCardCover(String cardId);

  Future<bool> clearCardCoverIfCurrent(String cardId, String coverUrl);

  Future<void> updateCardCover({
    required String cardId,
    required String? coverUrl,
  });

  String buildStoragePath({
    required String boardId,
    required String cardId,
    required String fileName,
    DateTime? timestamp,
  });
}

class AttachmentRemoteDataSourceImpl implements AttachmentRemoteDataSource {
  final SupabaseClient client;

  AttachmentRemoteDataSourceImpl({required this.client});

  static String sanitizeFileName(String name) {
    final baseName = name.split(RegExp(r'[/\\]')).last;
    return baseName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
  }

  static String lookupMimeType(String name) => attachmentMimeType(name);

  @override
  String buildStoragePath({
    required String boardId,
    required String cardId,
    required String fileName,
    DateTime? timestamp,
  }) {
    final ts = (timestamp ?? DateTime.now()).millisecondsSinceEpoch;
    final cleanName = sanitizeFileName(fileName);
    return '$boardId/$cardId/${ts}_$cleanName';
  }

  @override
  Future<String> uploadToStorage({
    required String bucket,
    required String path,
    required File file,
    String? mimeType,
  }) async {
    AppDatabase.checkSession();
    final resolvedMime = mimeType ?? lookupMimeType(file.path);
    await client.storage
        .from(bucket)
        .upload(
          path,
          file,
          fileOptions: FileOptions(contentType: resolvedMime, upsert: false),
        );
    return path;
  }

  @override
  Future<AttachmentModel> insertAttachmentRecord({
    required String cardId,
    required String fileName,
    required String fileUrl,
    required String fileType,
    required int fileSize,
    String? uploadedBy,
  }) async {
    AppDatabase.checkSession();
    final currentUserId = uploadedBy ?? client.auth.currentUser?.id;
    if (currentUserId == null) {
      throw const AuthException(
        'Người dùng chưa đăng nhập để thực hiện thao tác.',
      );
    }

    final response = await client
        .from('attachments')
        .insert({
          'card_id': cardId,
          'uploaded_by': currentUserId,
          'file_name': fileName,
          'file_url': fileUrl,
          'file_type': fileType,
          'file_size': fileSize,
        })
        .select()
        .single();

    return AttachmentModel.fromMap(response);
  }

  @override
  Future<List<AttachmentModel>> getAttachments(String cardId) async {
    AppDatabase.checkSession();
    final rows = await fetchSnapshotRows(
      () => client.from('attachments').select().eq('card_id', cardId),
    );
    final items = rows.map(AttachmentModel.fromMap).toList();
    items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return items;
  }

  @override
  Future<Uint8List> downloadAttachment(String storagePath) async {
    AppDatabase.checkSession();
    final bytes = await client.storage
        .from(SupabaseConstants.attachmentsBucket)
        .download(storagePath);
    AppDatabase.checkSession();
    return bytes;
  }

  @override
  Future<String> createSignedUrl({
    required String path,
    int expiresIn = 3600,
  }) async {
    AppDatabase.checkSession();
    return await client.storage
        .from(SupabaseConstants.attachmentsBucket)
        .createSignedUrl(path, expiresIn);
  }

  @override
  Future<String> createCoverSignedUrl({
    required String path,
    int expiresIn = 3600,
  }) async {
    AppDatabase.checkSession();
    return await client.storage
        .from(SupabaseConstants.coversBucket)
        .createSignedUrl(path, expiresIn);
  }

  @override
  String getCoverPublicUrl(String path) {
    return client.storage
        .from(SupabaseConstants.coversBucket)
        .getPublicUrl(path);
  }

  @override
  Future<void> deleteFromStorage({
    required String bucket,
    required String path,
  }) async {
    AppDatabase.checkSession();
    await client.storage.from(bucket).remove([path]);
  }

  @override
  Future<void> deleteAttachmentRecord(String attachmentId) async {
    AppDatabase.checkSession();
    final deleted = await client
        .from('attachments')
        .delete()
        .eq('id', attachmentId)
        .select('id')
        .maybeSingle();
    if (deleted == null) {
      throw const PostgrestException(
        message: 'Không thể xác nhận quyền xóa tệp đính kèm.',
        code: '42501',
      );
    }
  }

  @override
  Future<String?> getCardCover(String cardId) async {
    AppDatabase.checkSession();
    final card = await client
        .from('cards')
        .select('cover_url')
        .eq('id', cardId)
        .single();
    return card['cover_url'] as String?;
  }

  @override
  Future<bool> clearCardCoverIfCurrent(String cardId, String coverUrl) async {
    AppDatabase.checkSession();
    final updated = await client
        .from('cards')
        .update({
          'cover_url': null,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', cardId)
        .eq('cover_url', coverUrl)
        .select('id')
        .maybeSingle();
    return updated != null;
  }

  @override
  Future<void> updateCardCover({
    required String cardId,
    required String? coverUrl,
  }) async {
    AppDatabase.checkSession();
    await client
        .from('cards')
        .update({
          'cover_url': coverUrl,
          'updated_at': DateTime.now().toIso8601String(),
        })
        .eq('id', cardId);
  }
}

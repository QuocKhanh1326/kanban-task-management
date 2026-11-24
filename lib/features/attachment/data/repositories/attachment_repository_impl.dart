import '../../domain/entities/attachment.dart';

import 'dart:io';

import '../../../../core/database/app_database.dart';
import '../../../../core/database/delta_sync.dart';
import '../../../../core/services/network_info_service.dart';
import '../../../../core/services/uuid_service.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/constants/supabase_constants.dart';
import '../../../../core/errors/failures.dart';
import '../../domain/repositories/attachment_repository.dart';
import '../datasources/attachment_remote_data_source.dart';
import '../datasources/attachment_local_data_source.dart';
import '../models/attachment_model.dart';

// Triển khai AttachmentRepository xử lý Storage, CSDL và chuyển đổi lỗi sang Failure
class AttachmentRepositoryImpl implements AttachmentRepository {
  final AttachmentRemoteDataSource remoteDataSource;
  final AttachmentLocalDataSource localDataSource;
  final NetworkInfoService networkInfo;
  final _fileDownloads = <String, Future<File>>{};

  // Giới hạn dung lượng tệp
  static const int maxCoverSizeBytes = 5 * 1024 * 1024; // 5MB
  static const int maxAttachmentSizeBytes = 20 * 1024 * 1024; // 20MB

  AttachmentRepositoryImpl({
    required this.remoteDataSource,
    AttachmentLocalDataSource? localDataSource,
    NetworkInfoService? networkInfo,
  }) : localDataSource = localDataSource ?? AttachmentLocalDataSource(),
       networkInfo = networkInfo ?? NetworkInfoService();

  @override
  Future<Either<Failure, Attachment>> uploadAttachment({
    required String boardId,
    required String cardId,
    required File file,
  }) => AppDatabase.inAccount(() async {
    try {
      // 1. Kiểm tra tính hợp lệ và dung lượng tệp tại máy khách trước khi gọi mạng
      if (!file.existsSync()) {
        return const Left(
          ValidationFailure('Tệp không tồn tại trên thiết bị.'),
        );
      }

      final fileSize = file.lengthSync();
      if (fileSize <= 0) {
        return const Left(
          ValidationFailure('Tệp không hợp lệ hoặc có dung lượng 0 bytes.'),
        );
      }

      if (fileSize > maxAttachmentSizeBytes) {
        return const Left(
          ValidationFailure(
            'Kích thước tệp vượt quá giới hạn 20MB. Vui lòng chọn tệp nhỏ hơn.',
          ),
        );
      }

      final fileName = file.path.split(RegExp(r'[/\\]')).last;
      final fileType = AttachmentRemoteDataSourceImpl.lookupMimeType(fileName);
      final storagePath = remoteDataSource.buildStoragePath(
        boardId: boardId,
        cardId: cardId,
        fileName: fileName,
      );

      // 2. Tải tệp lên bucket attachments (Riêng tư)
      await remoteDataSource.uploadToStorage(
        bucket: SupabaseConstants.attachmentsBucket,
        path: storagePath,
        file: file,
        mimeType: fileType,
      );

      AttachmentModel attachment;
      try {
        attachment = await remoteDataSource.insertAttachmentRecord(
          cardId: cardId,
          fileName: fileName,
          fileUrl: storagePath,
          fileType: fileType,
          fileSize: fileSize,
        );
      } catch (dbError) {
        // Chỉ hoàn tác Storage khi chưa ghi được bản ghi máy chủ.
        try {
          await remoteDataSource.deleteFromStorage(
            bucket: SupabaseConstants.attachmentsBucket,
            path: storagePath,
          );
        } catch (_) {}
        return _handleException(
          dbError,
          'Không thể lưu thông tin tệp đính kèm vào hệ thống.',
        );
      }
      try {
        await localDataSource.saveAttachment(attachment);
        final cached = await localDataSource.fileFor(attachment);
        await cached.parent.create(recursive: true);
        AppDatabase.checkSession();
        await file.copy(cached.path);
        await localDataSource.markFileCached(attachment, cached);
      } catch (error) {
        return _handleException(
          error,
          'Tệp đã tải lên nhưng chưa lưu được bản ngoại tuyến. Hãy tải lại danh sách.',
        );
      }
      return Right(attachment.toEntity());
    } catch (e) {
      return _handleException(
        e,
        'Không thể tải tệp lên. Vui lòng kiểm tra kết nối mạng và thử lại.',
      );
    }
  });

  @override
  Future<Either<Failure, String>> uploadCoverImage({
    required String boardId,
    required String cardId,
    required File imageFile,
  }) async {
    try {
      // 1. Kiểm tra tính hợp lệ và dung lượng ảnh bìa tại máy khách trước khi gọi mạng
      if (!imageFile.existsSync()) {
        return const Left(
          ValidationFailure('Ảnh bìa không tồn tại trên thiết bị.'),
        );
      }

      final fileSize = imageFile.lengthSync();
      if (fileSize <= 0) {
        return const Left(
          ValidationFailure('Ảnh không hợp lệ hoặc có dung lượng 0 bytes.'),
        );
      }

      if (fileSize > maxCoverSizeBytes) {
        return const Left(
          ValidationFailure(
            'Kích thước ảnh bìa vượt quá giới hạn 5MB. Vui lòng chọn ảnh khác.',
          ),
        );
      }

      final fileName = imageFile.path.split(RegExp(r'[/\\]')).last;
      final mimeType = AttachmentRemoteDataSourceImpl.lookupMimeType(fileName);
      final storagePath = remoteDataSource.buildStoragePath(
        boardId: boardId,
        cardId: cardId,
        fileName: fileName,
      );

      // 2. Tải ảnh lên bucket covers (riêng tư)
      await remoteDataSource.uploadToStorage(
        bucket: SupabaseConstants.coversBucket,
        path: storagePath,
        file: imageFile,
        mimeType: mimeType,
      );

      // 3. Sinh liên kết có chữ ký và cập nhật cards.cover_url
      final signedUrl = await remoteDataSource.createCoverSignedUrl(
        path: storagePath,
        expiresIn: 315360000,
      );
      try {
        await remoteDataSource.updateCardCover(
          cardId: cardId,
          coverUrl: signedUrl,
        );
        return Right(signedUrl);
      } catch (dbError) {
        // Hoàn tác: Xóa ảnh vừa tải lên trên Storage nếu cập nhật CSDL thất bại
        try {
          await remoteDataSource.deleteFromStorage(
            bucket: SupabaseConstants.coversBucket,
            path: storagePath,
          );
        } catch (_) {}
        return _handleException(
          dbError,
          'Không thể lưu thông tin ảnh bìa vào thẻ.',
        );
      }
    } catch (e) {
      return _handleException(
        e,
        'Không thể tải ảnh bìa lên. Vui lòng thử lại.',
      );
    }
  }

  @override
  Stream<List<Attachment>> watchAttachments(String cardId) => cacheFirst(
    () async =>
        (await localDataSource.getAttachments(cardId))
            .map((row) => row.toEntity())
            .toList(),
    () async =>
        (await getAttachments(cardId))
            .fold((failure) => throw failure, (items) => items),
  );

  @override
  Future<Either<Failure, File>> getAttachmentFile(
    Attachment attachment,
  ) => AppDatabase.inAccount(() async {
    final visible = await localDataSource.getAttachments(attachment.cardId);
    final item = visible
        .where(
          (item) =>
              item.id == attachment.id && item.fileUrl == attachment.fileUrl,
        )
        .firstOrNull;
    if (item == null) {
      return const Left(
        NotFoundFailure('Tệp không còn khả dụng trên thiết bị.'),
      );
    }
    final file = await localDataSource.fileFor(item);
    if (await localDataSource.isFileCached(item, file)) return Right(file);
    if (!await networkInfo.isConnected) {
      return const Left(
        NotFoundFailure(
          'Nội dung tệp chưa được lưu trên thiết bị. Hãy kết nối mạng để tải lần đầu.',
        ),
      );
    }
    if (item.fileSize <= 0 || item.fileSize > maxAttachmentSizeBytes) {
      return const Left(
        ValidationFailure('Kích thước tệp không hợp lệ hoặc vượt quá 20MB.'),
      );
    }
    final download = _fileDownloads.putIfAbsent(
      file.path,
      () => _downloadFile(item, file),
    );
    try {
      return Right(await download);
    } catch (error) {
      return _handleException(
        error,
        'Không thể lưu nội dung tệp để đọc ngoại tuyến.',
      );
    } finally {
      if (identical(_fileDownloads[file.path], download)) {
        _fileDownloads.remove(file.path);
      }
    }
  });

  Future<File> _downloadFile(AttachmentModel item, File file) async {
    final path = extractStoragePath(
      item.fileUrl,
      bucket: SupabaseConstants.attachmentsBucket,
    );
    final bytes = await remoteDataSource
        .downloadAttachment(path)
        .timeout(const Duration(seconds: 10));
    AppDatabase.checkSession();
    if (bytes.length != item.fileSize) {
      throw const FormatException('Nội dung tệp tải xuống chưa đầy đủ.');
    }
    if (!(await localDataSource.getAttachments(item.cardId))
        .any((row) => row.id == item.id && row.fileUrl == item.fileUrl)) {
      throw const PermissionFailure(
        'Tệp đã bị xóa hoặc bạn không còn quyền truy cập.',
      );
    }
    await file.parent.create(recursive: true);
    final temporary = File('${file.path}.${UuidService.generate()}.part');
    try {
      AppDatabase.checkSession();
      await temporary.writeAsBytes(bytes, flush: true);
      AppDatabase.checkSession();
      await temporary.rename(file.path);
      await localDataSource.markFileCached(item, file);
      return file;
    } finally {
      if (await temporary.exists()) await temporary.delete();
    }
  }

  @override
  Future<Either<Failure, List<Attachment>>> getAttachments(
    String cardId,
  ) => AppDatabase.inAccount(() async {
    try {
      final cached = await localDataSource.getAttachments(cardId);
      if (!await networkInfo.isConnected) {
        if (cached.isNotEmpty || await localDataSource.hasSnapshot(cardId)) {
          return Right(cached.map((row) => row.toEntity()).toList());
        }
        return const Left(
          ServerFailure(
            'Chưa có danh sách tệp trên thiết bị. Hãy kết nối mạng để tải lần đầu.',
          ),
        );
      }
      final current = beginRemoteRead('card_attachments_$cardId');
      try {
        final attachments = await remoteDataSource
            .getAttachments(cardId)
            .timeout(const Duration(seconds: 10));
        await localDataSource.saveSnapshot(
          cardId,
          attachments,
          isCurrent: current,
        );
        return Right(
          (await localDataSource.getAttachments(cardId))
              .map((row) => row.toEntity())
              .toList(),
        );
      } catch (error) {
        final latest = await localDataSource.getAttachments(cardId);
        if (latest.isNotEmpty) {
          return Right(latest.map((row) => row.toEntity()).toList());
        }
        return _handleException(error, 'Không thể tải danh sách tệp đính kèm.');
      }
    } catch (e) {
      return _handleException(e, 'Không thể đọc dữ liệu tệp trên thiết bị.');
    }
  });

  @override
  Future<Either<Failure, String>> getSignedUrl(
    String storagePath, {
    int expiresIn = 3600,
  }) async {
    try {
      if (!await networkInfo.isConnected) {
        return const Left(
          ServerFailure(
            'Không thể tạo liên kết khi mất mạng. Tệp đã tải vẫn có thể xem trên thiết bị.',
          ),
        );
      }
      final signedUrl = await remoteDataSource
          .createSignedUrl(path: storagePath, expiresIn: expiresIn)
          .timeout(const Duration(seconds: 10));
      return Right(signedUrl);
    } catch (e) {
      return _handleException(e, 'Không thể tạo liên kết tải tệp.');
    }
  }

  @override
  Future<Either<Failure, bool>> deleteAttachment({
    required String attachmentId,
    required String storagePath,
    required String cardId,
  }) => AppDatabase.inAccount(() async {
    try {
      final path = extractStoragePath(
        storagePath,
        bucket: SupabaseConstants.attachmentsBucket,
      );
      await remoteDataSource.deleteAttachmentRecord(attachmentId);
      String? clearedCover;
      // Giữ nội dung trên Storage nếu chưa xác nhận thẻ đã gỡ liên kết.
      try {
        final cover = await remoteDataSource.getCardCover(cardId);
        var canDeleteFile = cover == null || !_isAttachmentCover(cover, path);
        if (!canDeleteFile &&
            await remoteDataSource.clearCardCoverIfCurrent(cardId, cover)) {
          clearedCover = cover;
          canDeleteFile = true;
        }
        if (canDeleteFile) {
          await remoteDataSource.deleteFromStorage(
            bucket: SupabaseConstants.attachmentsBucket,
            path: path,
          );
        }
      } catch (_) {}
      await localDataSource.deleteAttachment(
        attachmentId,
        cardId: cardId,
        clearedCover: clearedCover,
      );
      return Right(clearedCover != null);
    } catch (e) {
      return _handleException(
        e,
        'Không thể xóa tệp đính kèm. Vui lòng thử lại sau.',
      );
    }
  });

  static bool _isAttachmentCover(String cover, String path) {
    final uri = Uri.tryParse(cover);
    if (uri == null || path.isEmpty) return false;
    if (!uri.hasScheme) return extractStoragePath(cover) == path;
    final parts = uri.pathSegments;
    return parts.length > 5 &&
        parts[0] == 'storage' &&
        parts[1] == 'v1' &&
        parts[2] == 'object' &&
        parts[4] == SupabaseConstants.attachmentsBucket &&
        parts.skip(5).join('/') == path;
  }

  // Tiện ích bóc tách đường dẫn tương đối trên Storage nếu đầu vào là URL đầy đủ
  static String extractStoragePath(String pathOrUrl, {String? bucket}) {
    final trimmed = pathOrUrl.trim();
    if (trimmed.isEmpty) return '';
    if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
      return trimmed.split('?').first;
    }

    final uri = Uri.tryParse(trimmed);
    if (uri == null) return trimmed.split('?').first;

    final segments = uri.pathSegments;
    int bucketIdx = -1;
    if (bucket != null) {
      bucketIdx = segments.indexOf(bucket);
    }
    // Nếu không tìm thấy bucket chỉ định, tự động tìm covers hoặc attachments
    if (bucketIdx == -1) {
      bucketIdx = segments.indexOf(SupabaseConstants.coversBucket);
      if (bucketIdx == -1) {
        bucketIdx = segments.indexOf(SupabaseConstants.attachmentsBucket);
      }
    }

    if (bucketIdx != -1 && bucketIdx < segments.length - 1) {
      return segments.sublist(bucketIdx + 1).join('/');
    }

    return trimmed.split('?').first;
  }

  @override
  Future<Either<Failure, void>> removeCoverImage({
    required String cardId,
    required String coverPath,
  }) async {
    try {
      final cleanPath = extractStoragePath(
        coverPath,
        bucket: SupabaseConstants.coversBucket,
      );
      if (cleanPath.isNotEmpty) {
        try {
          await remoteDataSource.deleteFromStorage(
            bucket: SupabaseConstants.coversBucket,
            path: cleanPath,
          );
        } catch (_) {}
      }

      await remoteDataSource.updateCardCover(cardId: cardId, coverUrl: null);
      return const Right(null);
    } catch (e) {
      return _handleException(e, 'Không thể gỡ ảnh bìa khỏi thẻ.');
    }
  }

  @override
  Future<Either<Failure, void>> setCoverUrl({
    required String cardId,
    required String coverUrl,
  }) async {
    try {
      await remoteDataSource.updateCardCover(
        cardId: cardId,
        coverUrl: coverUrl,
      );
      return const Right(null);
    } catch (e) {
      return _handleException(e, 'Không thể cập nhật ảnh bìa.');
    }
  }

  // Chuyển đổi các loại ngoại lệ thành Failure tương ứng
  Either<Failure, T> _handleException<T>(Object error, String defaultMessage) {
    if (error is PostgrestException) {
      if (error.code == '42501') {
        return const Left(
          PermissionFailure('Bạn không có quyền thực hiện thao tác này.'),
        );
      }
      return Left(ServerFailure(error.message));
    }

    if (error is StorageException) {
      final message = error.message.toLowerCase();
      final statusCode = error.statusCode;
      if (statusCode == '403' ||
          message.contains('403') ||
          message.contains('forbidden') ||
          message.contains('unauthorized') ||
          message.contains('row-level security')) {
        return const Left(
          PermissionFailure('Bạn không có quyền truy cập tệp đính kèm này.'),
        );
      }
      if (statusCode == '404' ||
          message.contains('not found') ||
          message.contains('404')) {
        return const Left(
          NotFoundFailure('Không tìm thấy tệp đính kèm trên hệ thống lưu trữ.'),
        );
      }
      return Left(ServerFailure(error.message));
    }

    if (error is AuthException) {
      return Left(AuthFailure(error.message));
    }

    if (error is Failure) {
      return Left(error);
    }

    return Left(ServerFailure(defaultMessage));
  }
}

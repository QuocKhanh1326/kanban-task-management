import 'dart:async';
import 'dart:io';

import '../../../../core/errors/failures.dart';
import '../../../attachment/domain/entities/attachment.dart';
import '../../../attachment/domain/repositories/attachment_repository.dart';
import '../../../attachment/data/models/attachment_model.dart';
import 'public_board_reader.dart';

/// Tệp khách xem chỉ lưu tạm trong lượt mở, không cập nhật SQLite của thành viên.
class PublicBoardAttachments implements AttachmentRepository {
  PublicBoardAttachments(this.reader);
  final PublicBoardReader reader;
  Future<Directory>? _directory;
  final _files = <String, Future<Either<Failure, File>>>{};
  bool _closed = false;

  @override
  Future<Either<Failure, List<Attachment>>> getAttachments(
    String cardId,
  ) async {
    try {
      final data = await reader.cardDetails(cardId);
      return Right(
        ((data['attachments'] as List?) ?? [])
            .map(
              (r) =>
                  AttachmentModel.fromMap(Map<String, dynamic>.from(r))
                      .toEntity(),
            )
            .toList(),
      );
    } on Failure catch (e) {
      return Left(e);
    } catch (_) {
      return const Left(ServerFailure('Không thể tải tệp đính kèm.'));
    }
  }

  @override
  Stream<List<Attachment>> watchAttachments(String cardId) async* {
    final result = await getAttachments(cardId);
    yield result.fold((e) => throw e, (items) => items);
  }

  @override
  Future<Either<Failure, File>> getAttachmentFile(Attachment attachment) =>
      _files.putIfAbsent(attachment.id, () => _download(attachment));

  Future<Either<Failure, File>> _download(Attachment attachment) async {
    try {
      await reader.verifyAccess();
      final allowed = await getAttachments(attachment.cardId);
      if (!allowed.rightOrNull!.any(
        (a) => a.id == attachment.id && a.fileUrl == attachment.fileUrl,
      )) {
        throw const PermissionFailure();
      }
      if (_closed) throw const PermissionFailure();
      final bytes = await reader.client.storage
          .from('attachments')
          .download(attachment.fileUrl)
          .timeout(const Duration(seconds: 20));
      reader.checkSession();
      if (_closed) throw const PermissionFailure();
      final directory = await (_directory ??= Directory.systemTemp.createTemp(
        'public_board_',
      ));
      final extension =
          RegExp(r'\.[a-zA-Z0-9]{1,10}$')
              .firstMatch(attachment.fileName)
              ?.group(0) ??
          '';
      final file = File('${directory.path}/${attachment.id}$extension');
      await file.writeAsBytes(bytes, flush: true);
      if (_closed) {
        await file.delete();
        throw const PermissionFailure();
      }
      return Right(file);
    } on Failure catch (e) {
      return Left(e);
    } catch (_) {
      return const Left(ServerFailure('Không thể mở tệp đính kèm.'));
    }
  }

  @override
  Future<Either<Failure, String>> getSignedUrl(
    String storagePath, {
    int expiresIn = 3600,
  }) async {
    // Khách tải tệp qua bộ kiểm tra quyền, không giữ URL ký dài hạn.
    return const Left(
      PermissionFailure('Vui lòng mở tệp từ danh sách đính kèm.'),
    );
  }

  Future<Either<Failure, T>> _denied<T>() async => const Left(
    PermissionFailure('Khách xem bảng không có quyền thay đổi dữ liệu.'),
  );
  @override
  Future<Either<Failure, Attachment>> uploadAttachment({
    required String boardId,
    required String cardId,
    required File file,
  }) => _denied();
  @override
  Future<Either<Failure, String>> uploadCoverImage({
    required String boardId,
    required String cardId,
    required File imageFile,
  }) => _denied();
  @override
  Future<Either<Failure, bool>> deleteAttachment({
    required String attachmentId,
    required String storagePath,
    required String cardId,
  }) => _denied();
  @override
  Future<Either<Failure, void>> removeCoverImage({
    required String cardId,
    required String coverPath,
  }) => _denied();
  @override
  Future<Either<Failure, void>> setCoverUrl({
    required String cardId,
    required String coverUrl,
  }) => _denied();

  Future<void> dispose() async {
    _closed = true;
    _files.clear();
    final directory = await _directory;
    if (directory != null && await directory.exists()) {
      await directory.delete(recursive: true);
    }
  }
}

import 'dart:io';

import '../../../../core/errors/failures.dart';
import '../../../../core/utils/either.dart';
import '../entities/attachment.dart';

export '../../../../core/utils/either.dart';

abstract class AttachmentRepository {
  Future<Either<Failure, Attachment>> uploadAttachment({
    required String boardId,
    required String cardId,
    required File file,
  });

  Future<Either<Failure, String>> uploadCoverImage({
    required String boardId,
    required String cardId,
    required File imageFile,
  });

  Future<Either<Failure, List<Attachment>>> getAttachments(String cardId);

  Stream<List<Attachment>> watchAttachments(String cardId);

  Future<Either<Failure, File>> getAttachmentFile(Attachment attachment);

  Future<Either<Failure, String>> getSignedUrl(
    String storagePath, {
    int expiresIn = 3600,
  });

  Future<Either<Failure, bool>> deleteAttachment({
    required String attachmentId,
    required String storagePath,
    required String cardId,
  });

  Future<Either<Failure, void>> removeCoverImage({
    required String cardId,
    required String coverPath,
  });

  Future<Either<Failure, void>> setCoverUrl({
    required String cardId,
    required String coverUrl,
  });
}

import 'dart:io';

import '../../../../core/errors/failures.dart';
import '../../../../core/utils/either.dart';
import '../entities/attachment.dart';

export '../../../../core/utils/either.dart';

// Giao diện kho lưu trữ quản lý Tệp đính kèm và Ảnh bìa (AttachmentRepository)
abstract class AttachmentRepository {
  // Tải lên tệp đính kèm vào bucket attachments và ghi bản ghi CSDL
  Future<Either<Failure, Attachment>> uploadAttachment({
    required String boardId,
    required String cardId,
    required File file,
  });

  // Tải lên ảnh bìa vào bucket covers và cập nhật cards.cover_url
  Future<Either<Failure, String>> uploadCoverImage({
    required String boardId,
    required String cardId,
    required File imageFile,
  });

  // Lấy danh sách tệp đính kèm theo card_id
  Future<Either<Failure, List<Attachment>>> getAttachments(String cardId);

  Stream<List<Attachment>> watchAttachments(String cardId);

  Future<Either<Failure, File>> getAttachmentFile(Attachment attachment);

  // Sinh Signed URL có thời hạn bảo mật để xem và tải tệp (mặc định 3600 giây, hỗ trợ dài hạn cho ảnh bìa)
  Future<Either<Failure, String>> getSignedUrl(
    String storagePath, {
    int expiresIn = 3600,
  });

  // Xóa tệp đính kèm. Kết quả đúng khi ảnh bìa cũng đã được gỡ.
  Future<Either<Failure, bool>> deleteAttachment({
    required String attachmentId,
    required String storagePath,
    required String cardId,
  });

  // Gỡ ảnh bìa khỏi thẻ và xóa tệp trên Storage covers nếu có
  Future<Either<Failure, void>> removeCoverImage({
    required String cardId,
    required String coverPath,
  });

  // Đặt một URL ảnh (từ attachments hoặc link) làm ảnh bìa cho thẻ
  Future<Either<Failure, void>> setCoverUrl({
    required String cardId,
    required String coverUrl,
  });
}

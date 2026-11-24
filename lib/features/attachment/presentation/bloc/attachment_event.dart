import 'dart:io';

import 'package:flutter/foundation.dart';

// Lớp cơ sở cho toàn bộ sự kiện quản lý Tệp đính kèm và Ảnh bìa (AttachmentEvent)
@immutable
abstract class AttachmentEvent {
  const AttachmentEvent();
}

// Sự kiện yêu cầu tải lên tệp đính kèm vào thẻ
class UploadAttachmentEvent extends AttachmentEvent {
  final String boardId;
  final String cardId;
  final File file;

  const UploadAttachmentEvent({
    required this.boardId,
    required this.cardId,
    required this.file,
  });

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is UploadAttachmentEvent &&
        other.boardId == boardId &&
        other.cardId == cardId &&
        other.file.path == file.path;
  }

  @override
  int get hashCode => Object.hash(boardId, cardId, file.path);
}

// Sự kiện yêu cầu tải lên và đặt ảnh bìa cho thẻ
class UploadCoverImageEvent extends AttachmentEvent {
  final String boardId;
  final String cardId;
  final File imageFile;

  const UploadCoverImageEvent({
    required this.boardId,
    required this.cardId,
    required this.imageFile,
  });

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is UploadCoverImageEvent &&
        other.boardId == boardId &&
        other.cardId == cardId &&
        other.imageFile.path == imageFile.path;
  }

  @override
  int get hashCode => Object.hash(boardId, cardId, imageFile.path);
}

// Sự kiện yêu cầu nạp danh sách tệp đính kèm theo mã thẻ
class LoadAttachmentsEvent extends AttachmentEvent {
  final String cardId;

  final bool silent;
  const LoadAttachmentsEvent(this.cardId, {this.silent = false});

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is LoadAttachmentsEvent &&
        other.cardId == cardId &&
        other.silent == silent;
  }

  @override
  int get hashCode => Object.hash(cardId, silent);
}

// Sự kiện yêu cầu xóa tệp đính kèm khỏi kho lưu trữ và cơ sở dữ liệu
class DeleteAttachmentEvent extends AttachmentEvent {
  final String attachmentId;
  final String storagePath;
  final String? cardId;

  const DeleteAttachmentEvent({
    required this.attachmentId,
    required this.storagePath,
    this.cardId,
  });

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is DeleteAttachmentEvent &&
        other.attachmentId == attachmentId &&
        other.storagePath == storagePath &&
        other.cardId == cardId;
  }

  @override
  int get hashCode => Object.hash(attachmentId, storagePath, cardId);
}

// Sự kiện đặt một đường dẫn ảnh có sẵn làm ảnh bìa cho thẻ
class SetAsCoverEvent extends AttachmentEvent {
  final String cardId;
  final String coverUrl;

  const SetAsCoverEvent({required this.cardId, required this.coverUrl});

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is SetAsCoverEvent &&
        other.cardId == cardId &&
        other.coverUrl == coverUrl;
  }

  @override
  int get hashCode => Object.hash(cardId, coverUrl);
}

// Sự kiện gỡ ảnh bìa khỏi thẻ và xóa trên kho lưu trữ
class RemoveCoverEvent extends AttachmentEvent {
  final String cardId;
  final String coverPath;

  const RemoveCoverEvent({required this.cardId, required this.coverPath});

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is RemoveCoverEvent &&
        other.cardId == cardId &&
        other.coverPath == coverPath;
  }

  @override
  int get hashCode => Object.hash(cardId, coverPath);
}

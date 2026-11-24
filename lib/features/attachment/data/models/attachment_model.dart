import '../../domain/entities/attachment.dart';

import 'package:flutter/foundation.dart';

// Mô hình dữ liệu Tệp đính kèm (Attachment) tương thích bảng public.attachments
@immutable
class AttachmentModel {
  final String id;
  final String cardId;
  final String uploadedBy;
  final String fileName;
  final String fileUrl; // Đường dẫn trên Storage hoặc URL
  final String fileType; // Định dạng MIME của tệp
  final int fileSize; // Dung lượng tính theo byte
  final DateTime createdAt;

  const AttachmentModel({
    required this.id,
    required this.cardId,
    required this.uploadedBy,
    required this.fileName,
    required this.fileUrl,
    required this.fileType,
    required this.fileSize,
    required this.createdAt,
  });

  // Chuyển đổi từ Map JSON của Supabase PostgREST
  factory AttachmentModel.fromMap(Map<String, dynamic> map) {
    return AttachmentModel(
      id: map['id'] as String? ?? '',
      cardId: map['card_id'] as String? ?? '',
      uploadedBy:
          map['uploaded_by'] as String? ?? map['uploader_id'] as String? ?? '',
      fileName: map['file_name'] as String? ?? '',
      fileUrl: map['file_url'] as String? ?? map['file_path'] as String? ?? '',
      fileType:
          map['file_type'] as String? ?? map['mime_type'] as String? ?? '',
      fileSize: (map['file_size'] as num?)?.toInt() ?? 0,
      createdAt: map['created_at'] != null
          ? DateTime.tryParse(map['created_at'] as String) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  // Chuyển đổi sang Map JSON để INSERT hoặc UPDATE vào Supabase
  Map<String, dynamic> toMap() {
    return {
      if (id.isNotEmpty) 'id': id,
      'card_id': cardId,
      'uploaded_by': uploadedBy,
      'file_name': fileName,
      'file_url': fileUrl,
      'file_type': fileType,
      'file_size': fileSize,
      'created_at': createdAt.toIso8601String(),
    };
  }

  // Chuyển đổi sang Map để lưu trữ vào SQLite cục bộ (local_attachments)
  Map<String, dynamic> toLocalMap() {
    return {
      'id': id,
      'card_id': cardId,
      'uploaded_by': uploadedBy,
      'file_name': fileName,
      'file_size': fileSize,
      'file_type': fileType,
      'file_url': fileUrl,
      'created_at': createdAt.toIso8601String(),
    };
  }

  // Khởi tạo từ Map đọc từ SQLite cục bộ (local_attachments)
  factory AttachmentModel.fromLocalMap(Map<String, dynamic> map) {
    return AttachmentModel(
      id: map['id'] as String? ?? '',
      cardId: map['card_id'] as String? ?? '',
      uploadedBy:
          map['uploaded_by'] as String? ?? map['uploader_id'] as String? ?? '',
      fileName: map['file_name'] as String? ?? '',
      fileUrl: map['file_url'] as String? ?? map['file_path'] as String? ?? '',
      fileType:
          map['file_type'] as String? ?? map['mime_type'] as String? ?? '',
      fileSize: (map['file_size'] as num?)?.toInt() ?? 0,
      createdAt: map['created_at'] != null
          ? (DateTime.tryParse(map['created_at'] as String) ?? DateTime.now())
          : DateTime.now(),
    );
  }

  // Bản sao cập nhật linh hoạt
  AttachmentModel copyWith({
    String? id,
    String? cardId,
    String? uploadedBy,
    String? fileName,
    String? fileUrl,
    String? fileType,
    int? fileSize,
    DateTime? createdAt,
  }) {
    return AttachmentModel(
      id: id ?? this.id,
      cardId: cardId ?? this.cardId,
      uploadedBy: uploadedBy ?? this.uploadedBy,
      fileName: fileName ?? this.fileName,
      fileUrl: fileUrl ?? this.fileUrl,
      fileType: fileType ?? this.fileType,
      fileSize: fileSize ?? this.fileSize,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  String get formattedSize => toEntity().formattedSize;
  bool get isImage => toEntity().isImage;
  bool get isPdf => toEntity().isPdf;
  bool get isDocument => toEntity().isDocument;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AttachmentModel &&
        other.id == id &&
        other.cardId == cardId &&
        other.uploadedBy == uploadedBy &&
        other.fileName == fileName &&
        other.fileUrl == fileUrl &&
        other.fileType == fileType &&
        other.fileSize == fileSize &&
        other.createdAt == createdAt;
  }

  @override
  int get hashCode => Object.hash(
    id,
    cardId,
    uploadedBy,
    fileName,
    fileUrl,
    fileType,
    fileSize,
    createdAt,
  );

  @override
  String toString() {
    return 'AttachmentModel(id: $id, cardId: $cardId, fileName: $fileName, fileSize: $fileSize)';
  }

  Attachment toEntity() => Attachment(
    id: id,
    cardId: cardId,
    uploadedBy: uploadedBy,
    fileName: fileName,
    fileUrl: fileUrl,
    fileType: fileType,
    fileSize: fileSize,
    createdAt: createdAt,
  );

  factory AttachmentModel.fromEntity(Attachment attachment) => AttachmentModel(
    id: attachment.id,
    cardId: attachment.cardId,
    uploadedBy: attachment.uploadedBy,
    fileName: attachment.fileName,
    fileUrl: attachment.fileUrl,
    fileType: attachment.fileType,
    fileSize: attachment.fileSize,
    createdAt: attachment.createdAt,
  );
}

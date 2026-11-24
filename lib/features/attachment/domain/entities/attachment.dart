/// Thông tin tệp đính kèm dùng trong nghiệp vụ và giao diện.
class Attachment {
  final String id;
  final String cardId;
  final String uploadedBy;
  final String fileName;
  final String fileUrl; // Đường dẫn trên Storage hoặc URL
  final String fileType; // Định dạng MIME của tệp
  final int fileSize; // Dung lượng tính theo byte
  final DateTime createdAt;

  const Attachment({
    required this.id,
    required this.cardId,
    required this.uploadedBy,
    required this.fileName,
    required this.fileUrl,
    required this.fileType,
    required this.fileSize,
    required this.createdAt,
  });

  // Bản sao cập nhật linh hoạt
  Attachment copyWith({
    String? id,
    String? cardId,
    String? uploadedBy,
    String? fileName,
    String? fileUrl,
    String? fileType,
    int? fileSize,
    DateTime? createdAt,
  }) {
    return Attachment(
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

  // Tiện ích tính toán dung lượng hiển thị
  String get formattedSize {
    if (fileSize < 1024) return '$fileSize B';
    if (fileSize < 1024 * 1024) {
      return '${(fileSize / 1024).toStringAsFixed(1)} KB';
    }
    return '${(fileSize / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  // Kiểm tra loại tệp có phải là hình ảnh
  bool get isImage {
    final lowerType = fileType.toLowerCase();
    final lowerName = fileName.toLowerCase();
    return lowerType.startsWith('image/') ||
        lowerName.endsWith('.jpg') ||
        lowerName.endsWith('.jpeg') ||
        lowerName.endsWith('.png') ||
        lowerName.endsWith('.webp') ||
        lowerName.endsWith('.gif');
  }

  // Kiểm tra loại tệp có phải là PDF
  bool get isPdf {
    final lowerType = fileType.toLowerCase();
    final lowerName = fileName.toLowerCase();
    return lowerType == 'application/pdf' || lowerName.endsWith('.pdf');
  }

  // Kiểm tra loại tệp có phải là tài liệu văn phòng
  bool get isDocument {
    if (isPdf) return true;
    final lowerName = fileName.toLowerCase();
    return lowerName.endsWith('.doc') ||
        lowerName.endsWith('.docx') ||
        lowerName.endsWith('.xls') ||
        lowerName.endsWith('.xlsx') ||
        lowerName.endsWith('.txt');
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Attachment &&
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
    return 'Attachment(id: $id, cardId: $cardId, fileName: $fileName, fileSize: $fileSize)';
  }
}

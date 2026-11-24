import 'package:flutter/foundation.dart';

import '../../domain/entities/attachment.dart';

// Lớp cơ sở cho toàn bộ trạng thái của phân hệ Tệp đính kèm và Ảnh bìa (AttachmentState)
@immutable
abstract class AttachmentState {
  const AttachmentState();
}

// Trạng thái khởi tạo ban đầu
class AttachmentInitial extends AttachmentState {
  const AttachmentInitial();

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is AttachmentInitial;

  @override
  int get hashCode => runtimeType.hashCode;
}

// Trạng thái đang thực thi tác vụ xử lý tệp hoặc trao đổi dữ liệu với máy chủ
class AttachmentLoading extends AttachmentState {
  const AttachmentLoading();

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is AttachmentLoading;

  @override
  int get hashCode => runtimeType.hashCode;
}

// Trạng thái biểu thị tiến độ tải tệp lên kho lưu trữ (từ 0.0 đến 1.0)
class AttachmentProgress extends AttachmentState {
  final double progress;

  const AttachmentProgress(this.progress);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AttachmentProgress && other.progress == progress;
  }

  @override
  int get hashCode => progress.hashCode;
}

// Trạng thái đã nạp thành công danh sách tệp đính kèm và thông tin ảnh bìa
class AttachmentLoaded extends AttachmentState {
  final List<Attachment> attachments;
  final String? coverUrl;

  const AttachmentLoaded(this.attachments, {this.coverUrl});

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AttachmentLoaded &&
        listEquals(other.attachments, attachments) &&
        other.coverUrl == coverUrl;
  }

  @override
  int get hashCode => Object.hash(Object.hashAll(attachments), coverUrl);
}

// Trạng thái cập nhật ảnh bìa thành công
class AttachmentCoverUpdated extends AttachmentState {
  final String coverUrl;

  const AttachmentCoverUpdated(this.coverUrl);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AttachmentCoverUpdated && other.coverUrl == coverUrl;
  }

  @override
  int get hashCode => coverUrl.hashCode;
}

// Trạng thái phát sinh lỗi với chuỗi thông báo lỗi tiếng Việt có dấu chuẩn xác
class AttachmentFailureState extends AttachmentState {
  final String message;

  const AttachmentFailureState(this.message);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AttachmentFailureState && other.message == message;
  }

  @override
  int get hashCode => message.hashCode;
}

import 'dart:convert';

class ActivityLog {
  final String id;
  final String boardId;
  final String? cardId;
  final String userId;
  final String actionType;
  final Object? details;
  final DateTime createdAt;
  final String? userName;
  final String? userAvatar;
  final String? userEmail;

  const ActivityLog({
    required this.id,
    required this.boardId,
    this.cardId,
    required this.userId,
    required this.actionType,
    this.details,
    required this.createdAt,
    this.userName,
    this.userAvatar,
    this.userEmail,
  });

  // Truy xuất dữ liệu chi tiết dưới dạng Map an toàn
  Map<String, dynamic>? get parsedDetailsMap {
    if (details is Map) {
      return Map<String, dynamic>.from(details as Map);
    } else if (details is String && (details as String).isNotEmpty) {
      try {
        final decoded = jsonDecode(details as String);
        if (decoded is Map) {
          return Map<String, dynamic>.from(decoded);
        }
      } catch (_) {}
    }
    return null;
  }

  // Phương thức tạo chuỗi mô tả tiếng Việt có dấu cho các hành động
  String getFormattedDescription() {
    final actor = userName?.isNotEmpty == true ? userName! : 'Người dùng';
    final detailsMap = parsedDetailsMap;

    switch (actionType) {
      case 'CARD_CREATED':
        final colTitle = detailsMap?['column_title']?.toString();
        if (colTitle != null && colTitle.isNotEmpty) {
          return '$actor đã thêm thẻ này vào danh sách $colTitle';
        }
        final title = detailsMap?['card_title'] ?? detailsMap?['title'];
        if (title != null && title.toString().isNotEmpty) {
          return '$actor đã tạo thẻ "$title"';
        }
        return '$actor đã tạo thẻ này';

      case 'CARD_MOVED':
        final fromCol =
            detailsMap?['from_column'] ?? detailsMap?['source_column'];
        final toCol =
            detailsMap?['to_column'] ??
            detailsMap?['target_column'] ??
            detailsMap?['column_name'];

        if (fromCol != null &&
            toCol != null &&
            fromCol.toString().isNotEmpty &&
            toCol.toString().isNotEmpty) {
          return '$actor đã di chuyển thẻ này từ danh sách $fromCol sang $toCol';
        } else if (toCol != null && toCol.toString().isNotEmpty) {
          return '$actor đã di chuyển thẻ này sang danh sách $toCol';
        }
        return '$actor đã di chuyển thẻ này';

      case 'CARD_COMPLETED':
        return '$actor đã đánh dấu hoàn thành thẻ này';

      case 'CARD_REOPENED':
        return '$actor đã đánh dấu chưa hoàn thành thẻ này';

      case 'ATTACHMENT_ADDED':
        final fileName = detailsMap?['file_name']?.toString() ?? 'tập tin';
        return '$actor đã đính kèm tập tin $fileName vào thẻ này';

      case 'ATTACHMENT_DELETED':
        final fileName = detailsMap?['file_name']?.toString() ?? 'tập tin';
        return '$actor đã xoá tập tin đính kèm $fileName khỏi thẻ này';

      case 'SUBTASK_ADDED':
        final subtaskTitle =
            detailsMap?['subtask_title']?.toString() ?? 'mục công việc';
        return '$actor đã thêm việc cần làm $subtaskTitle vào thẻ này';

      case 'SUBTASK_COMPLETED':
        final subtaskTitle =
            detailsMap?['subtask_title']?.toString() ?? 'mục công việc';
        return '$actor đã hoàn thành việc cần làm $subtaskTitle trên thẻ này';

      case 'SUBTASK_REOPENED':
        final subtaskTitle =
            detailsMap?['subtask_title']?.toString() ?? 'mục công việc';
        return '$actor đã mở lại việc cần làm $subtaskTitle trên thẻ này';

      case 'SUBTASK_DELETED':
        final subtaskTitle =
            detailsMap?['subtask_title']?.toString() ?? 'mục công việc';
        return '$actor đã xoá việc cần làm $subtaskTitle khỏi thẻ này';

      case 'ASSIGNEE_ADDED':
        final assigneeName =
            detailsMap?['assignee_name']?.toString() ?? 'thành viên';
        return '$actor đã thêm $assigneeName vào thẻ này';

      case 'ASSIGNEE_REMOVED':
        final assigneeName =
            detailsMap?['assignee_name']?.toString() ?? 'thành viên';
        return '$actor đã gỡ $assigneeName khỏi thẻ này';

      case 'DUE_DATE_SET':
        return '$actor đã đặt ngày hết hạn cho thẻ này';

      case 'DUE_DATE_REMOVED':
        return '$actor đã xoá ngày hết hạn khỏi thẻ này';

      case 'START_DATE_SET':
        return '$actor đã đặt ngày bắt đầu cho thẻ này';

      case 'START_DATE_REMOVED':
        return '$actor đã xoá ngày bắt đầu khỏi thẻ này';

      case 'TITLE_UPDATED':
        final newTitle = detailsMap?['new_title']?.toString() ?? '';
        if (newTitle.isNotEmpty) {
          return '$actor đã đổi tiêu đề thẻ thành $newTitle';
        }
        return '$actor đã cập nhật tiêu đề thẻ này';

      case 'DESCRIPTION_UPDATED':
        return '$actor đã cập nhật mô tả của thẻ này';

      case 'COVER_UPDATED':
        return '$actor đã cập nhật ảnh bìa cho thẻ này';

      case 'COVER_REMOVED':
        return '$actor đã xoá ảnh bìa khỏi thẻ này';

      case 'LABEL_ADDED':
        final labelName = detailsMap?['label_name']?.toString() ?? 'nhãn';
        return '$actor đã gắn nhãn $labelName vào thẻ này';

      case 'LABEL_REMOVED':
        final labelName = detailsMap?['label_name']?.toString() ?? 'nhãn';
        return '$actor đã gỡ nhãn $labelName khỏi thẻ này';

      default:
        if (details is String && (details as String).isNotEmpty) {
          return '$actor: $details';
        }
        return '$actor đã thực hiện hành động $actionType';
    }
  }

  // Thuộc tính tiện ích truy cập mô tả hoạt động
  String get actionDescription => getFormattedDescription();

  // Bản sao cập nhật linh hoạt
  ActivityLog copyWith({
    String? id,
    String? boardId,
    String? cardId,
    String? userId,
    String? actionType,
    Object? details,
    DateTime? createdAt,
    String? userName,
    String? userAvatar,
    String? userEmail,
  }) {
    return ActivityLog(
      id: id ?? this.id,
      boardId: boardId ?? this.boardId,
      cardId: cardId ?? this.cardId,
      userId: userId ?? this.userId,
      actionType: actionType ?? this.actionType,
      details: details ?? this.details,
      createdAt: createdAt ?? this.createdAt,
      userName: userName ?? this.userName,
      userAvatar: userAvatar ?? this.userAvatar,
      userEmail: userEmail ?? this.userEmail,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ActivityLog &&
        other.id == id &&
        other.boardId == boardId &&
        other.cardId == cardId &&
        other.userId == userId &&
        other.actionType == actionType &&
        other.createdAt == createdAt &&
        other.userName == userName &&
        other.userAvatar == userAvatar &&
        other.userEmail == userEmail;
  }

  @override
  int get hashCode => Object.hash(
    id,
    boardId,
    cardId,
    userId,
    actionType,
    createdAt,
    userName,
    userAvatar,
    userEmail,
  );
}

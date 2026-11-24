import '../../domain/entities/activity_log.dart';

import 'dart:convert';

// Mô hình dữ liệu Nhật ký hoạt động (ActivityLogModel) ánh xạ bảng public.activity_logs
class ActivityLogModel {
  final String id;
  final String boardId;
  final String? cardId;
  final String userId;
  final String actionType;
  final dynamic details;
  final DateTime createdAt;
  final String? userName;
  final String? userAvatar;
  final String? userEmail;

  const ActivityLogModel({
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

  // Chuyển đổi từ dữ liệu Map của Supabase PostgREST
  factory ActivityLogModel.fromMap(Map<String, dynamic> map) {
    final profile =
        map['profiles'] as Map<String, dynamic>? ??
        map['profile'] as Map<String, dynamic>?;

    final name =
        profile?['full_name'] as String? ??
        map['user_name'] as String? ??
        map['name'] as String? ??
        profile?['email'] as String? ??
        map['user_email'] as String?;

    final avatar =
        profile?['avatar_url'] as String? ??
        map['user_avatar'] as String? ??
        map['avatar'] as String?;

    final email =
        profile?['email'] as String? ??
        map['user_email'] as String? ??
        map['email'] as String?;

    dynamic parsedDetails = map['details'];
    if (parsedDetails is String && parsedDetails.isNotEmpty) {
      try {
        parsedDetails = jsonDecode(parsedDetails);
      } catch (_) {
        // Giữ nguyên chuỗi nếu không phải JSON hợp lệ
      }
    }

    DateTime parsedCreatedAt;
    if (map['created_at'] != null) {
      parsedCreatedAt =
          DateTime.tryParse(map['created_at'].toString()) ?? DateTime.now();
    } else {
      parsedCreatedAt = DateTime.now();
    }

    return ActivityLogModel(
      id: map['id']?.toString() ?? '',
      boardId: map['board_id']?.toString() ?? '',
      cardId: map['card_id']?.toString(),
      userId: map['user_id']?.toString() ?? '',
      actionType: map['action_type']?.toString() ?? '',
      details: parsedDetails,
      createdAt: parsedCreatedAt,
      userName: name,
      userAvatar: avatar,
      userEmail: email,
    );
  }

  // Chuyển đổi sang Map JSON để lưu trữ vào Supabase
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'board_id': boardId,
      if (cardId != null) 'card_id': cardId,
      'user_id': userId,
      'action_type': actionType,
      if (details != null)
        'details': details is Map ? jsonEncode(details) : details.toString(),
      'created_at': createdAt.toIso8601String(),
    };
  }

  Map<String, dynamic>? get parsedDetailsMap => toEntity().parsedDetailsMap;
  String getFormattedDescription() => toEntity().getFormattedDescription();
  String get actionDescription => toEntity().actionDescription;

  // Bản sao cập nhật linh hoạt
  ActivityLogModel copyWith({
    String? id,
    String? boardId,
    String? cardId,
    String? userId,
    String? actionType,
    dynamic details,
    DateTime? createdAt,
    String? userName,
    String? userAvatar,
    String? userEmail,
  }) {
    return ActivityLogModel(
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
    return other is ActivityLogModel &&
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
  ActivityLog toEntity() => ActivityLog(
    id: id,
    boardId: boardId,
    cardId: cardId,
    userId: userId,
    actionType: actionType,
    details: details,
    createdAt: createdAt,
    userName: userName,
    userAvatar: userAvatar,
    userEmail: userEmail,
  );
  factory ActivityLogModel.fromEntity(ActivityLog entity) => ActivityLogModel(
    id: entity.id,
    boardId: entity.boardId,
    cardId: entity.cardId,
    userId: entity.userId,
    actionType: entity.actionType,
    details: entity.details,
    createdAt: entity.createdAt,
    userName: entity.userName,
    userAvatar: entity.userAvatar,
    userEmail: entity.userEmail,
  );
}

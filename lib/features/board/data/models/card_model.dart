import 'dart:convert';

import '../../domain/entities/kanban_card.dart';
import '../../domain/entities/card_subtask.dart';
import '../../domain/entities/card_assignee.dart';

import 'package:flutter/foundation.dart';

import 'label_model.dart';
import 'subtask_model.dart';

// Mô hình dữ liệu Thẻ công việc (Card) tương thích bảng public.cards
class CardModel {
  final String id;
  final String columnId;
  final String boardId;
  final String title;
  final String? description;
  final double position;
  final DateTime? startDate;
  final DateTime? dueDate;
  final bool isCompleted;
  final String? coverUrl;
  final String? createdBy;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final int subtasksCount;
  final int completedSubtasksCount;
  final int commentsCount;
  final int attachmentsCount;
  final List<LabelModel> labels;
  final List<SubtaskModel> subtasks;
  final List<CardChecklist> checklists;
  final List<Map<String, dynamic>> assignees;
  final String? priority;

  const CardModel({
    required this.id,
    required this.columnId,
    required this.boardId,
    required this.title,
    this.description,
    required this.position,
    this.startDate,
    this.dueDate,
    this.isCompleted = false,
    this.coverUrl,
    this.createdBy,
    this.createdAt,
    this.updatedAt,
    this.subtasksCount = 0,
    this.completedSubtasksCount = 0,
    this.commentsCount = 0,
    this.attachmentsCount = 0,
    this.labels = const [],
    this.subtasks = const [],
    this.checklists = const [],
    this.assignees = const [],
    this.priority = 'MEDIUM',
  });

  // Chuyển đổi từ Map JSON của Supabase PostgREST (hỗ trợ nested relations)
  factory CardModel.fromMap(Map<String, dynamic> map) {
    final subtasksList = map['subtasks'] as List<dynamic>?;
    final commentsList = map['comments'] as List<dynamic>?;
    final attachmentsList = map['attachments'] as List<dynamic>?;
    final rawCardLabels = map['card_labels'] as List<dynamic>?;

    int completedCount = 0;
    if (subtasksList != null) {
      completedCount = subtasksList
          .where((s) => (s as Map<String, dynamic>)['is_completed'] == true)
          .length;
    }

    final List<SubtaskModel> parsedSubtasks = [];
    if (subtasksList != null) {
      for (final item in subtasksList) {
        if (item is Map<String, dynamic> && item['title'] != null) {
          parsedSubtasks.add(SubtaskModel.fromMap(item));
        }
      }
      parsedSubtasks.sort((a, b) => a.position.compareTo(b.position));
    }

    final List<LabelModel> parsedLabels = [];
    if (rawCardLabels != null) {
      for (final item in rawCardLabels) {
        if (item is Map<String, dynamic>) {
          if (item['label'] is Map<String, dynamic>) {
            parsedLabels.add(
              LabelModel.fromMap(item['label'] as Map<String, dynamic>),
            );
          } else if (item['name'] != null) {
            parsedLabels.add(LabelModel.fromMap(item));
          }
        }
      }
    } else if (map['labels'] is List) {
      for (final item in (map['labels'] as List)) {
        if (item is Map<String, dynamic>) {
          parsedLabels.add(LabelModel.fromMap(item));
        }
      }
    }

    final List<Map<String, dynamic>> parsedAssignees = [];
    final rawCardAssignees = map['card_assignees'] as List<dynamic>?;
    if (rawCardAssignees != null) {
      for (final item in rawCardAssignees) {
        if (item is Map<String, dynamic>) {
          final profile = item['profiles'] as Map<String, dynamic>?;
          final userId =
              item['user_id'] as String? ?? profile?['id'] as String?;
          if (userId != null) {
            parsedAssignees.add({
              'id': userId,
              'name':
                  profile?['full_name'] as String? ??
                  profile?['email'] as String? ??
                  'Thành viên',
              'avatar': profile?['avatar_url'] as String? ?? '',
            });
          }
        }
      }
    } else if (map['assignees'] is List) {
      for (final item in (map['assignees'] as List)) {
        if (item is Map<String, dynamic>) {
          parsedAssignees.add(Map<String, dynamic>.from(item));
        }
      }
    }

    return CardModel(
      id: map['id'] as String,
      columnId: map['column_id'] as String,
      boardId: map['board_id'] as String,
      title: map['title'] as String,
      description: map['description'] as String?,
      position: (map['position'] as num?)?.toDouble() ?? 65536.0,
      startDate: map['start_date'] != null
          ? DateTime.tryParse(map['start_date'] as String)
          : null,
      dueDate: map['due_date'] != null
          ? DateTime.tryParse(map['due_date'] as String)
          : null,
      isCompleted: map['is_completed'] as bool? ?? false,
      coverUrl: map['cover_url'] as String?,
      createdBy: map['created_by'] as String?,
      createdAt: map['created_at'] != null
          ? DateTime.tryParse(map['created_at'] as String)
          : null,
      updatedAt: map['updated_at'] != null
          ? DateTime.tryParse(map['updated_at'] as String)
          : null,
      subtasksCount: parsedSubtasks.isNotEmpty
          ? parsedSubtasks.length
          : (subtasksList?.length ?? 0),
      completedSubtasksCount: parsedSubtasks.isNotEmpty
          ? parsedSubtasks.where((s) => s.isCompleted).length
          : completedCount,
      commentsCount: commentsList?.length ?? 0,
      attachmentsCount: attachmentsList?.length ?? 0,
      labels: parsedLabels,
      subtasks: parsedSubtasks,
      checklists: _readChecklists(map['card_checklists']),
      assignees: parsedAssignees,
      priority: map['priority'] as String? ?? 'MEDIUM',
    );
  }

  // Chuyển đổi sang Map JSON để INSERT hoặc UPDATE vào Supabase
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'column_id': columnId,
      'board_id': boardId,
      'title': title,
      'description': description,
      'position': position,
      'start_date': startDate?.toIso8601String(),
      'due_date': dueDate?.toIso8601String(),
      'is_completed': isCompleted,
      'cover_url': coverUrl,
      'created_by': createdBy,
      'priority': priority,
    };
  }

  // Chuyển đổi sang Map để lưu trữ vào SQLite cục bộ (local_cards)
  // Các quan hệ con được lưu ở các bảng riêng.
  Map<String, dynamic> toLocalMap() {
    return {
      'id': id,
      'column_id': columnId,
      'board_id': boardId,
      'title': title,
      'description': description,
      'position': position,
      'priority': priority ?? 'MEDIUM',
      'start_date': startDate?.toIso8601String(),
      'due_date': dueDate?.toIso8601String(),
      'is_completed': isCompleted ? 1 : 0,
      'comments_count': commentsCount,
      'attachments_count': attachmentsCount,
      'checklists_json': checklists.isEmpty
          ? null
          : jsonEncode([
              for (final list in checklists)
                {'id': list.id, 'title': list.title},
            ]),
      'cover_url': coverUrl,
      'created_by': createdBy,
      'created_at': createdAt?.toIso8601String(),
      'updated_at': updatedAt?.toIso8601String(),
    };
  }

  // Khởi tạo từ Map đọc từ SQLite cục bộ (local_cards)
  factory CardModel.fromLocalMap(Map<String, dynamic> map) {
    return CardModel(
      id: map['id'] as String,
      columnId: map['column_id'] as String? ?? '',
      boardId: map['board_id'] as String? ?? '',
      title: map['title'] as String? ?? '',
      description: map['description'] as String?,
      position: (map['position'] as num?)?.toDouble() ?? 65536.0,
      startDate: map['start_date'] != null
          ? DateTime.tryParse(map['start_date'] as String)
          : null,
      dueDate: map['due_date'] != null
          ? DateTime.tryParse(map['due_date'] as String)
          : null,
      isCompleted: (map['is_completed'] == 1 || map['is_completed'] == true),
      coverUrl: map['cover_url'] as String?,
      createdBy: map['created_by'] as String?,
      createdAt: map['created_at'] != null
          ? DateTime.tryParse(map['created_at'] as String)
          : null,
      updatedAt: map['updated_at'] != null
          ? DateTime.tryParse(map['updated_at'] as String)
          : null,
      subtasksCount: (map['subtasks_count'] as int?) ?? 0,
      completedSubtasksCount: (map['completed_subtasks_count'] as int?) ?? 0,
      commentsCount: (map['comments_count'] as int?) ?? 0,
      attachmentsCount: (map['attachments_count'] as int?) ?? 0,
      checklists: _readChecklists(
        jsonDecode(map['checklists_json'] as String? ?? '[]'),
      ),
      priority: map['priority'] as String? ?? 'MEDIUM',
    );
  }

  static List<CardChecklist> _readChecklists(Object? raw) => <CardChecklist>[
    if (raw is List)
      for (final row in raw.whereType<Map>())
        if (row['id'] is String && row['title'] is String)
          (id: row['id'] as String, title: row['title'] as String),
  ]..sort((a, b) => a.id.compareTo(b.id));

  CardModel applyEdits(CardModel edited, {required CardModel base}) =>
      CardModel.fromEntity(
        toEntity().applyEdits(edited.toEntity(), base: base.toEntity()),
      );

  // Bản sao cập nhật linh hoạt (Cần thiết cho Optimistic UI update khi kéo thả thẻ)
  CardModel copyWith({
    String? id,
    String? columnId,
    String? boardId,
    String? title,
    String? description,
    bool clearDescription = false,
    double? position,
    DateTime? startDate,
    bool clearStartDate = false,
    DateTime? dueDate,
    bool clearDueDate = false,
    bool? isCompleted,
    String? coverUrl,
    bool clearCoverUrl = false,
    String? createdBy,
    DateTime? createdAt,
    DateTime? updatedAt,
    int? subtasksCount,
    int? completedSubtasksCount,
    int? commentsCount,
    int? attachmentsCount,
    List<LabelModel>? labels,
    List<SubtaskModel>? subtasks,
    List<CardChecklist>? checklists,
    List<Map<String, dynamic>>? assignees,
    String? priority,
  }) {
    return CardModel(
      id: id ?? this.id,
      columnId: columnId ?? this.columnId,
      boardId: boardId ?? this.boardId,
      title: title ?? this.title,
      description: clearDescription ? null : (description ?? this.description),
      position: position ?? this.position,
      startDate: clearStartDate ? null : (startDate ?? this.startDate),
      dueDate: clearDueDate ? null : (dueDate ?? this.dueDate),
      isCompleted: isCompleted ?? this.isCompleted,
      coverUrl: clearCoverUrl ? null : (coverUrl ?? this.coverUrl),
      createdBy: createdBy ?? this.createdBy,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      subtasksCount: subtasksCount ?? this.subtasksCount,
      completedSubtasksCount:
          completedSubtasksCount ?? this.completedSubtasksCount,
      commentsCount: commentsCount ?? this.commentsCount,
      attachmentsCount: attachmentsCount ?? this.attachmentsCount,
      labels: labels ?? this.labels,
      subtasks: subtasks ?? this.subtasks,
      checklists: checklists ?? this.checklists,
      assignees: assignees ?? this.assignees,
      priority: priority ?? this.priority,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is CardModel &&
        other.id == id &&
        other.columnId == columnId &&
        other.boardId == boardId &&
        other.title == title &&
        other.description == description &&
        other.position == position &&
        other.startDate == startDate &&
        other.dueDate == dueDate &&
        other.isCompleted == isCompleted &&
        other.coverUrl == coverUrl &&
        other.subtasksCount == subtasksCount &&
        other.completedSubtasksCount == completedSubtasksCount &&
        other.commentsCount == commentsCount &&
        other.attachmentsCount == attachmentsCount &&
        listEquals(other.labels, labels) &&
        listEquals(other.subtasks, subtasks) &&
        listEquals(other.checklists, checklists) &&
        listEquals(other.assignees, assignees) &&
        other.priority == priority;
  }

  @override
  int get hashCode => Object.hash(
    id,
    columnId,
    boardId,
    title,
    description,
    position,
    startDate,
    dueDate,
    isCompleted,
    coverUrl,
    subtasksCount,
    completedSubtasksCount,
    commentsCount,
    attachmentsCount,
    Object.hashAll(labels),
    Object.hashAll(subtasks),
    Object.hashAll(checklists),
    Object.hashAll(assignees),
    priority,
  );

  KanbanCard toEntity() => KanbanCard(
    id: id,
    columnId: columnId,
    boardId: boardId,
    title: title,
    description: description,
    position: position,
    startDate: startDate,
    dueDate: dueDate,
    isCompleted: isCompleted,
    coverUrl: coverUrl,
    createdBy: createdBy,
    createdAt: createdAt,
    updatedAt: updatedAt,
    subtasksCount: subtasksCount,
    completedSubtasksCount: completedSubtasksCount,
    commentsCount: commentsCount,
    attachmentsCount: attachmentsCount,
    priority: priority,
    labels: labels.map((label) => label.toEntity()).toList(),
    subtasks: subtasks.map((task) => task.toEntity()).toList(),
    checklists: checklists,
    assignees: assignees
        .map(
          (member) => CardAssignee(
            id: (member['id'] ?? member['user_id']) as String? ?? '',
            name: (member['name'] ?? member['full_name']) as String? ?? '',
            avatar: (member['avatar'] ?? member['avatar_url']) as String? ?? '',
          ),
        )
        .toList(),
  );

  factory CardModel.fromEntity(KanbanCard card) => CardModel(
    id: card.id,
    columnId: card.columnId,
    boardId: card.boardId,
    title: card.title,
    description: card.description,
    position: card.position,
    startDate: card.startDate,
    dueDate: card.dueDate,
    isCompleted: card.isCompleted,
    coverUrl: card.coverUrl,
    createdBy: card.createdBy,
    createdAt: card.createdAt,
    updatedAt: card.updatedAt,
    subtasksCount: card.subtasksCount,
    completedSubtasksCount: card.completedSubtasksCount,
    commentsCount: card.commentsCount,
    attachmentsCount: card.attachmentsCount,
    priority: card.priority,
    labels: card.labels.map(LabelModel.fromEntity).toList(),
    subtasks: card.subtasks.map(SubtaskModel.fromEntity).toList(),
    checklists: card.checklists,
    assignees: card.assignees
        .map(
          (member) => <String, dynamic>{
            'id': member.id,
            'name': member.name,
            'avatar': member.avatar,
          },
        )
        .toList(),
  );
}

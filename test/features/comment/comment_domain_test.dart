import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:taks_management_kanban/features/comment/domain/entities/comment.dart';
import 'package:taks_management_kanban/features/comment/domain/entities/activity_log.dart';
import 'package:taks_management_kanban/features/comment/domain/repositories/comment_repository.dart';
import 'package:taks_management_kanban/features/comment/data/models/comment_model.dart';
import 'package:taks_management_kanban/features/comment/data/models/activity_log_model.dart';

void main() {
  test('Caller bình luận/tệp không nhập SDK hoặc triển khai data', () {
    for (final path in [
      'lib/features/board/presentation/screens/card_detail_screen.dart',
      'lib/features/board/presentation/widgets/card_discussion_panel.dart',
      'lib/features/board/presentation/widgets/card_discussion_feed.dart',
      'lib/features/board/presentation/widgets/card_cover_banner_widget.dart',
      'lib/features/comment/presentation/bloc/comment_bloc.dart',
      'lib/features/attachment/presentation/bloc/attachment_bloc.dart',
      'lib/features/attachment/presentation/widgets/attachment_section_widget.dart',
    ]) {
      final source = File(path).readAsStringSync();
      for (final forbidden in [
        'supabase_flutter',
        'data/repositories/',
        'data/datasources/',
        'RealtimeChannel',
      ]) {
        expect(source, isNot(contains(forbidden)), reason: path);
      }
    }
  });
  test('Bình luận và nhật ký giữ đủ metadata khi chuyển DTO hai chiều', () {
    final time = DateTime.utc(2026, 10, 29);
    final comment = Comment(
      id: 'c',
      cardId: 'card',
      userId: 'u',
      content: '@Khánh chào',
      createdAt: time,
      updatedAt: time,
      userName: 'Khánh',
      userAvatar: 'ảnh',
      userEmail: 'a@b.c',
    );
    expect(CommentModel.fromEntity(comment).toEntity(), comment);
    expect(CommentModel.fromEntity(comment).toMap()['content'], '@Khánh chào');
    final log = ActivityLog(
      id: 'l',
      boardId: 'b',
      cardId: 'card',
      userId: 'u',
      actionType: 'TITLE_UPDATED',
      details: {'new_title': 'Tên mới'},
      createdAt: time,
      userName: 'Khánh',
      userAvatar: 'ảnh',
      userEmail: 'a@b.c',
    );
    final restored = ActivityLogModel.fromEntity(log).toEntity();
    expect(restored, log);
    expect(restored.parsedDetailsMap, {'new_title': 'Tên mới'});
    expect(
      restored.actionDescription,
      'Khánh đã đổi tiêu đề thẻ thành Tên mới',
    );
  });
  test('Hủy đăng ký đồng thời chỉ đóng nguồn một lần', () async {
    var calls = 0;
    final subscription = CommentSubscription(() async {
      calls++;
    });
    await Future.wait([subscription.cancel(), subscription.cancel()]);
    expect(calls, 1);
  });
  test('Domain bình luận không phụ thuộc SDK hoặc DTO', () {
    for (final file in Directory(
      'lib/features/comment/domain',
    ).listSync(recursive: true).whereType<File>()) {
      final source = file.readAsStringSync();
      for (final forbidden in [
        'data/',
        'supabase_flutter',
        'RealtimeChannel',
        'package:flutter/',
      ]) {
        expect(source, isNot(contains(forbidden)), reason: file.path);
      }
    }
  });
}

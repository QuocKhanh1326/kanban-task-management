import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:taks_management_kanban/features/comment/presentation/bloc/comment_bloc.dart';
import 'package:taks_management_kanban/features/comment/presentation/bloc/comment_state.dart';
import 'package:taks_management_kanban/features/comment/domain/entities/comment.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/card_discussion_feed.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board_member.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/card_mention_picker.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/card_comment_content.dart';

class _CommentBloc extends Mock implements CommentBloc {}

void main() {
  testWidgets('Avatar phiên Google chỉ bù ảnh thiếu của chính tác giả', (
    tester,
  ) async {
    final comments = [
      for (final entry in [
        ('own-null', 'me', null),
        ('own-empty', 'me', '  '),
        ('own-profile', 'me', 'https://example.test/profile.png'),
        ('other', 'other', null),
      ])
        Comment(
          id: entry.$1,
          cardId: 'card',
          userId: entry.$2,
          content: 'Chào',
          createdAt: DateTime.utc(2026, 10, 29),
          userName: 'Nguyễn Quốc Khánh',
          userAvatar: entry.$3,
        ),
    ];
    final displayed = <String, String?>{};
    Future<void> show(
      String? account, [
      String avatar = 'https://example.test/google.png',
    ]) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CardDiscussionFeed(
            state: CommentLoaded(comments: comments, activityLogs: const []),
            bloc: _CommentBloc(),
            permissionMembers: const [],
            currentUserId: account,
            currentUserAvatar: avatar,
            commentBuilder: (comment, _, _) {
              displayed[comment.id] = comment.userAvatar;
              return Text(comment.id);
            },
            activityBuilder: (_) => const SizedBox.shrink(),
          ),
        ),
      ),
    );
    await show('me');
    expect(displayed['own-null'], 'https://example.test/google.png');
    expect(displayed['own-empty'], 'https://example.test/google.png');
    expect(displayed['own-profile'], 'https://example.test/profile.png');
    expect(displayed['other'], isNull);
    expect(comments.first.userAvatar, isNull);
    await show(null);
    expect(displayed['own-null'], isNull);
    await show('other');
    expect(displayed['own-null'], isNull);
    expect(displayed['other'], 'https://example.test/google.png');
    await show('me', 'avatars/me/new-image');
    expect(displayed['own-profile'], 'avatars/me/new-image');
    expect(displayed['other'], isNull);
  });

  testWidgets('Gợi ý nhắc tên lọc theo tên và trả đúng thành viên', (
    tester,
  ) async {
    const member = BoardMember(
      id: 'm',
      boardId: 'b',
      userId: 'u',
      role: 'MEMBER',
      fullName: 'Nguyễn Khánh',
    );
    BoardMember? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CardMentionPicker(
            members: const [member],
            query: 'khánh',
            onSelect: (value) => selected = value,
            onClose: () {},
          ),
        ),
      ),
    );
    await tester.tap(find.text('Nguyễn Khánh'));
    expect(selected?.userId, 'u');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CardMentionPicker(
            members: const [member],
            query: 'không tồn tại',
            onSelect: (_) {},
            onClose: () {},
          ),
        ),
      ),
    );
    expect(find.text('Không tìm thấy thành viên phù hợp'), findsOneWidget);
  });

  testWidgets('Nội dung bình luận giữ đầy đủ tên nhắc có khoảng trắng', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CardCommentContent(
            text: 'Chào @Nguyễn Khánh và @An',
            members: [
              BoardMember(
                id: 'm',
                boardId: 'b',
                userId: 'u',
                role: 'MEMBER',
                fullName: 'Nguyễn Khánh',
              ),
            ],
          ),
        ),
      ),
    );
    final rich = tester
        .widgetList<RichText>(find.byType(RichText))
        .firstWhere((w) => w.text.toPlainText().contains('Chào'));
    expect(rich.text.toPlainText(), 'Chào @Nguyễn Khánh và @An');
    final spans = (rich.text as TextSpan).children!.cast<TextSpan>();
    expect(spans.where((s) => s.text == '@Nguyễn Khánh'), hasLength(1));
  });
}

import 'package:flutter/material.dart';

import '../../domain/entities/board_member.dart';

class CardCommentContent extends StatelessWidget {
  final String text;
  final List<BoardMember> members;
  const CardCommentContent({
    super.key,
    required this.text,
    required this.members,
  });
  @override
  Widget build(BuildContext context) {
    final memberNames =
        members.map((m) => m.name.trim()).where((n) => n.isNotEmpty).toList()
          ..sort((a, b) => b.length.compareTo(a.length));

    String pattern;
    if (memberNames.isNotEmpty) {
      final escaped = memberNames.map(RegExp.escape).join('|');
      pattern = '@(?:$escaped|[\\p{L}0-9_]+)';
    } else {
      pattern = r'@[\p{L}0-9_]+';
    }

    final regex = RegExp(pattern, unicode: true);
    final matches = regex.allMatches(text);

    if (matches.isEmpty) {
      return Text(
        text,
        style: TextStyle(
          color: Theme.of(context).colorScheme.onSurface,
          fontSize: 12,
          height: 1.3,
        ),
      );
    }

    final List<InlineSpan> spans = [];
    int lastIndex = 0;

    for (final match in matches) {
      if (match.start > lastIndex) {
        spans.add(
          TextSpan(
            text: text.substring(lastIndex, match.start),
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurface,
              fontSize: 12,
              height: 1.3,
            ),
          ),
        );
      }

      spans.add(
        TextSpan(
          text: match.group(0),
          style: TextStyle(
            color: Theme.of(context).colorScheme.primary,
            fontWeight: FontWeight.w600,
            fontSize: 12,
            height: 1.3,
          ),
        ),
      );

      lastIndex = match.end;
    }

    if (lastIndex < text.length) {
      spans.add(
        TextSpan(
          text: text.substring(lastIndex),
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurface,
            fontSize: 12,
            height: 1.3,
          ),
        ),
      );
    }

    return RichText(text: TextSpan(children: spans));
  }
}

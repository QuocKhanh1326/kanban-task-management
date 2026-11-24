import 'package:flutter/material.dart';

import '../../../comment/domain/entities/activity_log.dart';

class CardActivityText extends StatelessWidget {
  final ActivityLog log;
  const CardActivityText({super.key, required this.log});
  @override
  Widget build(BuildContext context) {
    final actor = log.userName?.isNotEmpty == true
        ? log.userName!
        : 'Người dùng';
    final detailsMap = log.parsedDetailsMap;

    final boldStyle = TextStyle(
      color: Theme.of(context).colorScheme.onSurface,
      fontSize: 12.5,
      fontWeight: FontWeight.bold,
      height: 1.35,
    );
    final normalStyle = TextStyle(
      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.85),
      fontSize: 12.5,
      fontWeight: FontWeight.normal,
      height: 1.35,
    );

    final List<InlineSpan> spans = [TextSpan(text: actor, style: boldStyle)];

    switch (log.actionType) {
      case 'ATTACHMENT_ADDED':
        final fileName = detailsMap?['file_name']?.toString() ?? 'tập tin';
        spans.addAll([
          TextSpan(text: ' đã đính kèm tập tin ', style: normalStyle),
          TextSpan(text: fileName, style: boldStyle),
          TextSpan(text: ' vào thẻ này', style: normalStyle),
        ]);
        break;

      case 'ATTACHMENT_DELETED':
        final fileName = detailsMap?['file_name']?.toString() ?? 'tập tin';
        spans.addAll([
          TextSpan(text: ' đã xoá tập tin đính kèm ', style: normalStyle),
          TextSpan(text: fileName, style: boldStyle),
          TextSpan(text: ' khỏi thẻ này', style: normalStyle),
        ]);
        break;

      case 'CARD_CREATED':
        final colTitle = detailsMap?['column_title']?.toString();
        if (colTitle != null && colTitle.isNotEmpty) {
          spans.addAll([
            TextSpan(
              text: ' đã thêm thẻ này vào danh sách ',
              style: normalStyle,
            ),
            TextSpan(text: colTitle, style: boldStyle),
          ]);
        } else {
          final title = detailsMap?['card_title'] ?? detailsMap?['title'];
          if (title != null && title.toString().isNotEmpty) {
            spans.addAll([
              TextSpan(text: ' đã tạo thẻ ', style: normalStyle),
              TextSpan(text: title.toString(), style: boldStyle),
            ]);
          } else {
            spans.add(TextSpan(text: ' đã tạo thẻ này', style: normalStyle));
          }
        }
        break;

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
          spans.addAll([
            TextSpan(
              text: ' đã di chuyển thẻ này từ danh sách ',
              style: normalStyle,
            ),
            TextSpan(text: fromCol.toString(), style: boldStyle),
            TextSpan(text: ' sang ', style: normalStyle),
            TextSpan(text: toCol.toString(), style: boldStyle),
          ]);
        } else if (toCol != null && toCol.toString().isNotEmpty) {
          spans.addAll([
            TextSpan(
              text: ' đã di chuyển thẻ này sang danh sách ',
              style: normalStyle,
            ),
            TextSpan(text: toCol.toString(), style: boldStyle),
          ]);
        } else {
          spans.add(
            TextSpan(text: ' đã di chuyển thẻ này', style: normalStyle),
          );
        }
        break;

      case 'CARD_COMPLETED':
        spans.add(
          TextSpan(text: ' đã đánh dấu hoàn thành thẻ này', style: normalStyle),
        );
        break;

      case 'CARD_REOPENED':
        spans.add(
          TextSpan(
            text: ' đã đánh dấu chưa hoàn thành thẻ này',
            style: normalStyle,
          ),
        );
        break;

      case 'SUBTASK_ADDED':
        final subtaskTitle =
            detailsMap?['subtask_title']?.toString() ?? 'mục công việc';
        spans.addAll([
          TextSpan(text: ' đã thêm việc cần làm ', style: normalStyle),
          TextSpan(text: subtaskTitle, style: boldStyle),
          TextSpan(text: ' vào thẻ này', style: normalStyle),
        ]);
        break;

      case 'SUBTASK_COMPLETED':
        final subtaskTitle =
            detailsMap?['subtask_title']?.toString() ?? 'mục công việc';
        spans.addAll([
          TextSpan(text: ' đã hoàn thành việc cần làm ', style: normalStyle),
          TextSpan(text: subtaskTitle, style: boldStyle),
          TextSpan(text: ' trên thẻ này', style: normalStyle),
        ]);
        break;

      case 'SUBTASK_REOPENED':
        final subtaskTitle =
            detailsMap?['subtask_title']?.toString() ?? 'mục công việc';
        spans.addAll([
          TextSpan(text: ' đã mở lại việc cần làm ', style: normalStyle),
          TextSpan(text: subtaskTitle, style: boldStyle),
          TextSpan(text: ' trên thẻ này', style: normalStyle),
        ]);
        break;

      case 'SUBTASK_DELETED':
        final subtaskTitle =
            detailsMap?['subtask_title']?.toString() ?? 'mục công việc';
        spans.addAll([
          TextSpan(text: ' đã xoá việc cần làm ', style: normalStyle),
          TextSpan(text: subtaskTitle, style: boldStyle),
          TextSpan(text: ' khỏi thẻ này', style: normalStyle),
        ]);
        break;

      case 'ASSIGNEE_ADDED':
        final assigneeName =
            detailsMap?['assignee_name']?.toString() ?? 'thành viên';
        spans.addAll([
          TextSpan(text: ' đã thêm ', style: normalStyle),
          TextSpan(text: assigneeName, style: boldStyle),
          TextSpan(text: ' vào thẻ này', style: normalStyle),
        ]);
        break;

      case 'ASSIGNEE_REMOVED':
        final assigneeName =
            detailsMap?['assignee_name']?.toString() ?? 'thành viên';
        spans.addAll([
          TextSpan(text: ' đã gỡ ', style: normalStyle),
          TextSpan(text: assigneeName, style: boldStyle),
          TextSpan(text: ' khỏi thẻ này', style: normalStyle),
        ]);
        break;

      case 'DUE_DATE_SET':
        spans.add(
          TextSpan(
            text: ' đã đặt ngày hết hạn cho thẻ này',
            style: normalStyle,
          ),
        );
        break;

      case 'DUE_DATE_REMOVED':
        spans.add(
          TextSpan(
            text: ' đã xoá ngày hết hạn khỏi thẻ này',
            style: normalStyle,
          ),
        );
        break;

      case 'START_DATE_SET':
        spans.add(
          TextSpan(
            text: ' đã đặt ngày bắt đầu cho thẻ này',
            style: normalStyle,
          ),
        );
        break;

      case 'START_DATE_REMOVED':
        spans.add(
          TextSpan(
            text: ' đã xoá ngày bắt đầu khỏi thẻ này',
            style: normalStyle,
          ),
        );
        break;

      case 'TITLE_UPDATED':
        final newTitle = detailsMap?['new_title']?.toString();
        if (newTitle != null && newTitle.isNotEmpty) {
          spans.addAll([
            TextSpan(text: ' đã đổi tiêu đề thẻ thành ', style: normalStyle),
            TextSpan(text: newTitle, style: boldStyle),
          ]);
        } else {
          spans.add(
            TextSpan(text: ' đã cập nhật tiêu đề thẻ này', style: normalStyle),
          );
        }
        break;

      case 'DESCRIPTION_UPDATED':
        spans.add(
          TextSpan(text: ' đã cập nhật mô tả của thẻ này', style: normalStyle),
        );
        break;

      case 'COVER_UPDATED':
        spans.add(
          TextSpan(
            text: ' đã cập nhật ảnh bìa cho thẻ này',
            style: normalStyle,
          ),
        );
        break;

      case 'COVER_REMOVED':
        spans.add(
          TextSpan(text: ' đã gỡ ảnh bìa khỏi thẻ này', style: normalStyle),
        );
        break;

      case 'LABEL_ADDED':
        final labelName = detailsMap?['label_name']?.toString() ?? 'nhãn';
        spans.addAll([
          TextSpan(text: ' đã gắn nhãn ', style: normalStyle),
          TextSpan(text: labelName, style: boldStyle),
          TextSpan(text: ' vào thẻ này', style: normalStyle),
        ]);
        break;

      case 'LABEL_REMOVED':
        final labelName = detailsMap?['label_name']?.toString() ?? 'nhãn';
        spans.addAll([
          TextSpan(text: ' đã gỡ nhãn ', style: normalStyle),
          TextSpan(text: labelName, style: boldStyle),
          TextSpan(text: ' khỏi thẻ này', style: normalStyle),
        ]);
        break;

      default:
        final desc = log.getFormattedDescription();
        final remainder = desc.startsWith(actor)
            ? desc.substring(actor.length)
            : ' $desc';
        spans.add(TextSpan(text: remainder, style: normalStyle));
    }

    return RichText(text: TextSpan(children: spans));
  }
}

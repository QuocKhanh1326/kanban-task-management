import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../domain/entities/kanban_card.dart';
import '../../domain/timeline/timeline_layout_calculator.dart';

pw.Widget buildPdfHeader({
  required String boardTitle,
  required String rangeText,
  required String exportedAt,
  required String? exportedBy,
  required int total,
  required int completionRate,
  required int inProgress,
  required int conflicts,
  required PdfColor borderGrey,
  required PdfColor slate900,
  required PdfColor slate600,
}) {
  final metaParts = [
    'Phạm vi: $rangeText',
    'Ngày xuất: $exportedAt',
    if (exportedBy != null && exportedBy.trim().isNotEmpty)
      'Người xuất: $exportedBy',
  ];
  return pw.Container(
    padding: const pw.EdgeInsets.only(bottom: 10),
    decoration: pw.BoxDecoration(
      border: pw.Border(bottom: pw.BorderSide(color: slate900, width: 1.5)),
    ),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.end,
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                'BÁO CÁO TIẾN ĐỘ CÔNG VIỆC · KBOARD',
                style: pw.TextStyle(
                  fontSize: 8.5,
                  fontWeight: pw.FontWeight.bold,
                  color: slate600,
                ),
              ),
              pw.SizedBox(height: 3),
              pw.Text(
                'Bảng: $boardTitle',
                style: pw.TextStyle(
                  fontSize: 15,
                  fontWeight: pw.FontWeight.bold,
                  color: slate900,
                ),
              ),
              pw.SizedBox(height: 2),
              pw.Text(
                metaParts.join('  |  '),
                style: pw.TextStyle(fontSize: 8.5, color: slate600),
              ),
            ],
          ),
        ),
        pw.SizedBox(width: 12),
        pw.Table(
          border: pw.TableBorder.all(color: borderGrey, width: 0.7),
          children: [
            pw.TableRow(
              children: [
                _kpiCell('Tổng việc', '$total', slate900, slate600),
                _kpiCell('Hoàn thành', '$completionRate%', slate900, slate600),
                _kpiCell('Đang làm', '$inProgress', slate900, slate600),
                _kpiCell(
                  'Xung đột',
                  '$conflicts',
                  conflicts > 0 ? PdfColor.fromHex('#B91C1C') : slate900,
                  slate600,
                ),
              ],
            ),
          ],
        ),
      ],
    ),
  );
}

pw.Widget _kpiCell(
  String label,
  String value,
  PdfColor valueColor,
  PdfColor labelColor,
) {
  return pw.Container(
    width: 56,
    padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
    alignment: pw.Alignment.center,
    child: pw.Column(
      children: [
        pw.Text(
          value,
          style: pw.TextStyle(
            fontSize: 11,
            fontWeight: pw.FontWeight.bold,
            color: valueColor,
          ),
        ),
        pw.Text(label, style: pw.TextStyle(fontSize: 7.5, color: labelColor)),
      ],
    ),
  );
}

pw.Widget buildPdfGanttBlock({
  required TimelineLayoutResult layout,
  required DateTime today,
  required PdfColor borderGrey,
  required PdfColor slate900,
  required PdfColor slate600,
  required PdfColor headerBg,
}) {
  const labelColW = 165.0;
  const chartW = 620.0;
  final totalDays = layout.totalDays.clamp(1, 365);
  final dayStep = totalDays > 24 ? (totalDays / 12).ceil() : 1;
  final todayDay = DateTime(today.year, today.month, today.day);
  final todayOffset = todayDay.difference(layout.rangeStart).inDays;

  return pw.Container(
    decoration: pw.BoxDecoration(
      border: pw.Border.all(color: borderGrey, width: 0.7),
    ),
    child: pw.Column(
      children: [
        pw.Container(
          decoration: pw.BoxDecoration(
            color: headerBg,
            border: pw.Border(
              bottom: pw.BorderSide(color: borderGrey, width: 0.7),
            ),
          ),
          child: pw.Row(
            children: [
              pw.Container(
                width: labelColW,
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 5,
                ),
                decoration: pw.BoxDecoration(
                  border: pw.Border(
                    right: pw.BorderSide(color: borderGrey, width: 0.7),
                  ),
                ),
                child: pw.Text(
                  'Công việc',
                  style: pw.TextStyle(
                    fontSize: 8.5,
                    fontWeight: pw.FontWeight.bold,
                    color: slate900,
                  ),
                ),
              ),
              pw.SizedBox(
                width: chartW,
                height: 20,
                child: pw.Stack(
                  children: [
                    for (var d = 0; d < totalDays; d += dayStep)
                      pw.Positioned(
                        left: (d / totalDays) * chartW + 2,
                        top: 5,
                        child: pw.Text(
                          fmtShortDate(
                            layout.rangeStart.add(Duration(days: d)),
                          ),
                          style: pw.TextStyle(fontSize: 7.5, color: slate600),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        for (final item in layout.items)
          pw.Container(
            height: 20,
            decoration: pw.BoxDecoration(
              border: pw.Border(
                bottom: pw.BorderSide(color: borderGrey, width: 0.4),
              ),
            ),
            child: pw.Row(
              children: [
                pw.Container(
                  width: labelColW,
                  height: 20,
                  padding: const pw.EdgeInsets.symmetric(horizontal: 6),
                  alignment: pw.Alignment.centerLeft,
                  decoration: pw.BoxDecoration(
                    border: pw.Border(
                      right: pw.BorderSide(color: borderGrey, width: 0.7),
                    ),
                  ),
                  child: pw.Text(
                    item.card.title,
                    maxLines: 1,
                    style: pw.TextStyle(fontSize: 8, color: slate900),
                  ),
                ),
                pw.SizedBox(
                  width: chartW,
                  height: 20,
                  child: pw.Stack(
                    children: [
                      if (todayOffset >= 0 && todayOffset < totalDays)
                        pw.Positioned(
                          left: ((todayOffset + 0.5) / totalDays) * chartW,
                          top: 0,
                          bottom: 0,
                          child: pw.Container(
                            width: 1,
                            color: PdfColor.fromHex('#DC2626'),
                          ),
                        ),
                      pw.Positioned(
                        left:
                            (item.startDate
                                        .difference(layout.rangeStart)
                                        .inDays /
                                    totalDays) *
                                chartW +
                            1,
                        top: 4,
                        child: pw.Container(
                          width:
                              ((item.durationDays / totalDays) * chartW - 2)
                                  .clamp(8.0, chartW),
                          height: 12,
                          color: _statusBarColor(item.status),
                          padding: const pw.EdgeInsets.symmetric(horizontal: 4),
                          alignment: pw.Alignment.centerLeft,
                          child: pw.Text(
                            '${fmtShortDate(item.startDate)} - ${fmtShortDate(item.endDate)}',
                            maxLines: 1,
                            style: pw.TextStyle(
                              fontSize: 6.8,
                              color: PdfColors.white,
                              fontWeight: pw.FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

pw.Widget buildPdfSummaryTable({
  required List<({String phase, KanbanCard card, TimelineBarStatus status})>
      rows,
  required Map<String, String> memberById,
  required Map<String, List<String>> predsByCard,
  required PdfColor borderGrey,
  required PdfColor slate900,
  required PdfColor slate600,
  required PdfColor headerBg,
}) {
  return pw.Table(
    border: pw.TableBorder.all(color: borderGrey, width: 0.7),
    columnWidths: const {
      0: pw.FlexColumnWidth(1.2),
      1: pw.FlexColumnWidth(2.2),
      2: pw.FlexColumnWidth(1.2),
      3: pw.FlexColumnWidth(0.9),
      4: pw.FlexColumnWidth(0.9),
      5: pw.FlexColumnWidth(1.8),
      6: pw.FlexColumnWidth(1.1),
    },
    children: [
      pw.TableRow(
        decoration: pw.BoxDecoration(color: headerBg),
        children: [
          _th('Giai đoạn', slate900),
          _th('Tên công việc', slate900),
          _th('Phụ trách', slate900),
          _th('Bắt đầu', slate900),
          _th('Hạn chót', slate900),
          _th('Phụ thuộc trước', slate900),
          _th('Trạng thái', slate900),
        ],
      ),
      for (final row in rows)
        pw.TableRow(
          children: [
            _td(row.phase, slate600),
            _td(row.card.title, slate900, bold: true),
            _td(_formatAssignees(row.card, memberById), slate600),
            _td(
              row.card.startDate != null ? fmtFullDate(row.card.startDate!) : '-',
              slate600,
            ),
            _td(
              row.card.dueDate != null ? fmtFullDate(row.card.dueDate!) : '-',
              slate600,
            ),
            _td(
              (predsByCard[row.card.id] ?? const []).isEmpty
                  ? 'Không có'
                  : predsByCard[row.card.id]!.join(', '),
              slate600,
            ),
            _td(
              _statusLabel(row.status),
              _statusTextColor(row.status),
              bold: true,
            ),
          ],
        ),
    ],
  );
}

pw.Widget _th(String text, PdfColor color) => pw.Padding(
  padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
  child: pw.Text(
    text,
    style: pw.TextStyle(
      fontSize: 8,
      fontWeight: pw.FontWeight.bold,
      color: color,
    ),
  ),
);

pw.Widget _td(String text, PdfColor color, {bool bold = false}) => pw.Padding(
  padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
  child: pw.Text(
    text,
    style: pw.TextStyle(
      fontSize: 8,
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
      color: color,
    ),
  ),
);

String _formatAssignees(KanbanCard card, Map<String, String> memberById) {
  if (card.assignees.isEmpty) return 'Chưa phân công';
  return card.assignees
      .map((a) {
        final name = a.name.trim();
        if (name.isNotEmpty) return name;
        return memberById[a.id] ?? 'Thành viên';
      })
      .join(', ');
}

PdfColor _statusBarColor(TimelineBarStatus status) => switch (status) {
  TimelineBarStatus.completed => PdfColor.fromHex('#059669'),
  TimelineBarStatus.conflict => PdfColor.fromHex('#DC2626'),
  TimelineBarStatus.overdue => PdfColor.fromHex('#D97706'),
  TimelineBarStatus.inProgress => PdfColor.fromHex('#4F46E5'),
};

PdfColor _statusTextColor(TimelineBarStatus status) => switch (status) {
  TimelineBarStatus.completed => PdfColor.fromHex('#047857'),
  TimelineBarStatus.conflict => PdfColor.fromHex('#B91C1C'),
  TimelineBarStatus.overdue => PdfColor.fromHex('#B45309'),
  TimelineBarStatus.inProgress => PdfColor.fromHex('#334155'),
};

String _statusLabel(TimelineBarStatus status) => switch (status) {
  TimelineBarStatus.completed => 'Hoàn thành',
  TimelineBarStatus.conflict => 'Xung đột lịch',
  TimelineBarStatus.overdue => 'Quá hạn',
  TimelineBarStatus.inProgress => 'Đang thực hiện',
};

String fmtFullDate(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

String fmtShortDate(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';

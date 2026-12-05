import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../domain/entities/board.dart';
import '../../domain/entities/board_column.dart';
import '../../domain/entities/board_member.dart';
import '../../domain/entities/card_dependency.dart';
import '../../domain/entities/kanban_card.dart';
import '../../domain/timeline/timeline_layout_calculator.dart';
import 'timeline_pdf_sections.dart';

class TimelinePdfExporter {
  const TimelinePdfExporter._();

  static Future<Uint8List> buildPdfBytes({
    required Board board,
    required List<BoardColumn> columns,
    required List<KanbanCard> cards,
    required List<CardDependency> dependencies,
    required List<BoardMember> members,
    String? exportedBy,
    DateTime? today,
    pw.Font? regularFont,
    pw.Font? boldFont,
  }) async {
    final regular =
        regularFont ??
        pw.Font.ttf(await rootBundle.load('assets/fonts/Inter-Regular.ttf'));
    final bold =
        boldFont ??
        pw.Font.ttf(await rootBundle.load('assets/fonts/Inter-Bold.ttf'));

    final now = today ?? DateTime.now();
    final layout = TimelineLayoutCalculator.build(
      columns: columns,
      cards: cards,
      dependencies: dependencies,
      today: now,
    );

    final activeCardsCount = layout.items.length + layout.unscheduledCards.length;
    final completedCount = [
      ...layout.items.map((item) => item.card),
      ...layout.unscheduledCards,
    ].where((c) => c.isCompleted).length;
    final completionRate = activeCardsCount == 0
        ? 0
        : ((completedCount * 100) / activeCardsCount).round();
    final inProgressCount = activeCardsCount - completedCount;
    final conflictCount = layout.conflictCardIds.length;

    final colById = {for (final c in columns) c.id: c.title};
    final memberById = {for (final m in members) m.userId: m.name};
    final cardById = {for (final c in cards) c.id: c};
    final predsByCard = <String, List<String>>{};
    for (final dep in dependencies) {
      final pred = cardById[dep.predecessorCardId];
      if (pred != null) {
        predsByCard.putIfAbsent(dep.successorCardId, () => []).add(pred.title);
      }
    }

    final tableCards = [
      ...layout.items.map((item) => (
        phase: item.columnTitle,
        card: item.card,
        status: item.status,
      )),
      ...layout.unscheduledCards.map((card) => (
        phase: colById[card.columnId] ?? 'Không rõ',
        card: card,
        status: card.isCompleted
            ? TimelineBarStatus.completed
            : TimelineBarStatus.inProgress,
      )),
    ];

    final doc = pw.Document(
      theme: pw.ThemeData.withFont(base: regular, bold: bold),
    );

    final borderGrey = PdfColor.fromHex('#CBD5E1');
    final slate900 = PdfColor.fromHex('#0F172A');
    final slate600 = PdfColor.fromHex('#475569');
    final slate100 = PdfColor.fromHex('#F8FAFC');

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.all(24),
        footer: (ctx) => pw.Container(
          padding: const pw.EdgeInsets.only(top: 8),
          decoration: pw.BoxDecoration(
            border: pw.Border(top: pw.BorderSide(color: borderGrey, width: 0.7)),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'Xuất từ ứng dụng quản lý công việc KBoard',
                style: pw.TextStyle(fontSize: 8.5, color: slate600),
              ),
              pw.Text(
                'Trang ${ctx.pageNumber} / ${ctx.pagesCount}',
                style: pw.TextStyle(fontSize: 8.5, color: slate600),
              ),
            ],
          ),
        ),
        build: (ctx) => [
          buildPdfHeader(
            boardTitle: board.title,
            rangeText:
                '${fmtFullDate(layout.rangeStart)} - ${fmtFullDate(layout.rangeEnd)}',
            exportedAt: fmtFullDate(now),
            exportedBy: exportedBy,
            total: activeCardsCount,
            completionRate: completionRate,
            inProgress: inProgressCount,
            conflicts: conflictCount,
            borderGrey: borderGrey,
            slate900: slate900,
            slate600: slate600,
          ),
          pw.SizedBox(height: 14),
          pw.Text(
            '1. Biểu đồ tiến độ công việc',
            style: pw.TextStyle(
              fontSize: 10,
              fontWeight: pw.FontWeight.bold,
              color: slate900,
            ),
          ),
          pw.SizedBox(height: 6),
          if (layout.items.isEmpty)
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: borderGrey, width: 0.7),
              ),
              child: pw.Text(
                'Chưa có công việc nào được gán ngày bắt đầu hoặc hạn chót.',
                style: pw.TextStyle(fontSize: 9, color: slate600),
              ),
            )
          else
            buildPdfGanttBlock(
              layout: layout,
              today: now,
              borderGrey: borderGrey,
              slate900: slate900,
              slate600: slate600,
              headerBg: slate100,
            ),
          pw.SizedBox(height: 14),
          pw.Text(
            '2. Bảng tổng hợp công việc và quan hệ phụ thuộc',
            style: pw.TextStyle(
              fontSize: 10,
              fontWeight: pw.FontWeight.bold,
              color: slate900,
            ),
          ),
          pw.SizedBox(height: 6),
          if (tableCards.isEmpty)
            pw.Text(
              'Bảng chưa có công việc nào.',
              style: pw.TextStyle(fontSize: 9, color: slate600),
            )
          else
            buildPdfSummaryTable(
              rows: tableCards,
              memberById: memberById,
              predsByCard: predsByCard,
              borderGrey: borderGrey,
              slate900: slate900,
              slate600: slate600,
              headerBg: slate100,
            ),
        ],
      ),
    );

    return doc.save();
  }

  static String _stripVietnameseAccents(String input) {
    const groups = [
      ('a', 'àáảãạăằắẳẵặâầấẩẫậ'),
      ('e', 'èéẻẽẹêềếểễệ'),
      ('i', 'ìíỉĩị'),
      ('o', 'òóỏõọôồốổỗộơờớởỡợ'),
      ('u', 'ùúủũụưừứửữự'),
      ('y', 'ỳýỷỹỵ'),
      ('d', 'đ'),
    ];
    final buffer = StringBuffer();
    for (final rune in input.toLowerCase().runes) {
      if (rune >= 0x0300 && rune <= 0x036F) continue;
      final ch = String.fromCharCode(rune);
      var mapped = ch;
      for (final (asciiChar, accentedChars) in groups) {
        if (accentedChars.contains(ch)) {
          mapped = asciiChar;
          break;
        }
      }
      buffer.write(mapped);
    }
    return buffer.toString();
  }

  static String buildFileName(Board board, {DateTime? now}) {
    final normalized = _stripVietnameseAccents(board.title.trim())
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    final slug = normalized.length > 48
        ? normalized.substring(0, 48).replaceFirst(RegExp(r'-+$'), '')
        : normalized;
    final date = now ?? DateTime.now();
    final ymd =
        '${date.year}${date.month.toString().padLeft(2, '0')}${date.day.toString().padLeft(2, '0')}';
    return slug.isEmpty
        ? 'kboard-tiendo-$ymd.pdf'
        : 'kboard-tiendo-$slug-$ymd.pdf';
  }

  static Future<({Uint8List bytes, String fileName, Uri? savedUri})>
  exportAndSave({
    required Board board,
    required List<BoardColumn> columns,
    required List<KanbanCard> cards,
    required List<CardDependency> dependencies,
    required List<BoardMember> members,
    String? exportedBy,
  }) async {
    final bytes = await buildPdfBytes(
      board: board,
      columns: columns,
      cards: cards,
      dependencies: dependencies,
      members: members,
      exportedBy: exportedBy,
    );
    final fileName = buildFileName(board);
    final savedUri = await FilePicker.saveFile(
      fileName: fileName,
      bytes: bytes,
      mimeType: 'application/pdf',
      dialogTitle: 'Lưu báo cáo tiến độ PDF',
    );
    return (bytes: bytes, fileName: fileName, savedUri: savedUri);
  }

  static Future<void> shareBytes(Uint8List bytes, String fileName) {
    return Printing.sharePdf(bytes: bytes, filename: fileName);
  }

  static Future<void> exportAndShare({
    required Board board,
    required List<BoardColumn> columns,
    required List<KanbanCard> cards,
    required List<CardDependency> dependencies,
    required List<BoardMember> members,
    String? exportedBy,
  }) async {
    final bytes = await buildPdfBytes(
      board: board,
      columns: columns,
      cards: cards,
      dependencies: dependencies,
      members: members,
      exportedBy: exportedBy,
    );
    await shareBytes(bytes, buildFileName(board));
  }
}

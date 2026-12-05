import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../domain/entities/card_dependency.dart';
import '../../domain/timeline/timeline_layout_calculator.dart';

class TimelineDependencyPainter extends CustomPainter {
  final List<TimelineItem> items;
  final List<CardDependency> dependencies;
  final Set<String> conflictCardIds;
  final DateTime rangeStart;
  final double dayWidth;
  final double rowHeight;
  final Color normalColor;
  final Color conflictColor;

  const TimelineDependencyPainter({
    required this.items,
    required this.dependencies,
    required this.conflictCardIds,
    required this.rangeStart,
    required this.dayWidth,
    required this.rowHeight,
    required this.normalColor,
    required this.conflictColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final indexByCard = <String, int>{
      for (var i = 0; i < items.length; i++) items[i].card.id: i,
    };

    for (final dep in dependencies) {
      final predIdx = indexByCard[dep.predecessorCardId];
      final succIdx = indexByCard[dep.successorCardId];
      if (predIdx == null || succIdx == null) continue;

      final pred = items[predIdx];
      final succ = items[succIdx];
      final isConflict =
          succ.startDate.isBefore(pred.endDate) &&
          conflictCardIds.contains(succ.card.id);

      final predEndCol = pred.endDate.difference(rangeStart).inDays + 1;
      final succStartCol = succ.startDate.difference(rangeStart).inDays;

      final x1 = (predEndCol * dayWidth - 4).clamp(4.0, size.width);
      final y1 = predIdx * rowHeight + rowHeight / 2;
      final x2 = (succStartCol * dayWidth + 4).clamp(4.0, size.width);
      final y2 = succIdx * rowHeight + rowHeight / 2;

      final paint = Paint()
        ..color = isConflict ? conflictColor : normalColor
        ..strokeWidth = isConflict ? 1.8 : 1.3
        ..style = PaintingStyle.stroke;

      final path = Path()..moveTo(x1, y1);
      final midX = x1 + 10;
      if (succStartCol >= predEndCol) {
        path
          ..lineTo(midX, y1)
          ..lineTo(midX, y2)
          ..lineTo(x2, y2);
      } else {
        final detourY = y1 + (y2 >= y1 ? rowHeight * 0.42 : -rowHeight * 0.42);
        path
          ..lineTo(midX, y1)
          ..lineTo(midX, detourY)
          ..lineTo(x2 - 10, detourY)
          ..lineTo(x2 - 10, y2)
          ..lineTo(x2, y2);
      }

      if (isConflict) {
        _drawDashedPath(canvas, path, paint);
      } else {
        canvas.drawPath(path, paint);
      }

      _drawArrowHead(canvas, Offset(x2, y2), paint.color);
    }
  }

  void _drawDashedPath(Canvas canvas, Path path, Paint paint) {
    for (final ui.PathMetric metric in path.computeMetrics()) {
      double distance = 0;
      while (distance < metric.length) {
        final next = (distance + 5).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance += 8;
      }
    }
  }

  void _drawArrowHead(Canvas canvas, Offset tip, Color color) {
    final arrowPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    final path = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(tip.dx - 6, tip.dy - 3.5)
      ..lineTo(tip.dx - 6, tip.dy + 3.5)
      ..close();
    canvas.drawPath(path, arrowPaint);
  }

  @override
  bool shouldRepaint(covariant TimelineDependencyPainter oldDelegate) {
    return oldDelegate.items != items ||
        oldDelegate.dependencies != dependencies ||
        oldDelegate.dayWidth != dayWidth ||
        oldDelegate.rangeStart != rangeStart ||
        oldDelegate.normalColor != normalColor ||
        oldDelegate.conflictColor != conflictColor;
  }
}

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

class KanbanLogoPaths {
  static Path getWhitePath() {
    return Path()
      ..moveTo(40, 32)
      ..lineTo(105, 32)
      ..lineTo(105, 152)
      ..lineTo(224, 32)
      ..lineTo(300, 32)
      ..lineTo(158, 177)
      ..lineTo(305, 328)
      ..lineTo(222, 328)
      ..lineTo(105, 207)
      ..lineTo(105, 328)
      ..lineTo(40, 328)
      ..lineTo(40, 205)
      ..lineTo(105, 139)
      ..lineTo(40, 139)
      ..close();
  }

  static Path getBluePath() {
    return Path()
      ..moveTo(40, 166)
      ..lineTo(134, 71)
      ..lineTo(201, 71)
      ..lineTo(107, 166)
      ..lineTo(107, 198)
      ..lineTo(40, 265)
      ..close();
  }

  static Path getDetailPath() {
    return Path()
      ..moveTo(119, 202)
      ..lineTo(162, 158)
      ..lineTo(205, 202)
      ..lineTo(162, 246)
      ..close();
  }
}

class KanbanLogo extends StatelessWidget {
  final double size;

  // Giữ tham số để tương thích với các chỗ đang sử dụng.
  // Bản web không có bloom nên painter không thêm quầng sáng.
  final bool showGlow;

  const KanbanLogo({super.key, this.size = 72.0, this.showGlow = false});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size * (360.0 / 320.0),
      child: CustomPaint(
        painter: KanbanLogoPainter(
          progress: 1.0,
          showGlow: showGlow,
          brightness: Theme.of(context).brightness,
        ),
      ),
    );
  }
}

class KanbanLogoPainter extends CustomPainter {
  /// Tiến trình tuyến tính của phần giới thiệu: 0..1.
  ///
  /// Với phần giới thiệu 6 giây:
  /// - Viền trắng: 0,60s -> 2,16s.
  /// - Viền xanh: 1,26s -> 2,58s.
  /// - Viền kim cương: 1,80s -> 2,76s.
  /// - Khối trắng: 1,92s -> 3,00s.
  /// - Khối xanh: 2,34s -> 3,30s.
  /// - Khối kim cương: 2,64s -> 3,48s.
  final double progress;

  // Giữ API cũ; không thêm glow để khớp bản web.
  final bool showGlow;

  final Brightness brightness;

  KanbanLogoPainter({
    required this.progress,
    this.showGlow = false,
    this.brightness = Brightness.dark,
  });

  static const double _viewBoxWidth = 320.0;
  static const double _viewBoxHeight = 360.0;

  static final Path _whitePath = KanbanLogoPaths.getWhitePath();

  static final Path _bluePath = KanbanLogoPaths.getBluePath();

  static final Path _detailPath = KanbanLogoPaths.getDetailPath();

  // Tương ứng SVG:
  // x1="80" y1="32" x2="280" y2="328"
  static final ui.Shader _whiteShader = ui.Gradient.linear(
    const Offset(80, 32),
    const Offset(280, 328),
    const [Color(0xFFFFFFFF), Color(0xFFD9DAE2)],
    const [0.0, 1.0],
  );

  static final ui.Shader _blackShader = ui.Gradient.linear(
    const Offset(80, 32),
    const Offset(280, 328),
    const [Colors.black, Colors.black],
  );

  // Tương ứng SVG:
  // x1="40" y1="140" x2="205" y2="200"
  static final ui.Shader _blueShader = ui.Gradient.linear(
    const Offset(40, 140),
    const Offset(205, 200),
    const [Color(0xFF79DEFF), Color(0xFF399BFF), Color(0xFF1460EF)],
    const [0.0, 0.5, 1.0],
  );

  double _clamp01(double value) {
    return value.clamp(0.0, 1.0).toDouble();
  }

  double _interval(
    double time,
    double begin,
    double end, {
    Curve curve = Curves.linear,
  }) {
    final localTime = _clamp01((time - begin) / (end - begin));

    return curve.transform(localTime);
  }

  Paint _fillPaint(ui.Shader shader, double opacity) {
    return Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.fill
      ..shader = shader
      ..colorFilter = ColorFilter.mode(
        Colors.white.withValues(alpha: _clamp01(opacity)),
        BlendMode.modulate,
      );
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) {
      return;
    }

    final time = _clamp01(progress);

    // Giữ nguyên viewBox 320x360 của SVG web.
    // Không crop sát bounding box của chữ.
    final scale = math.min(
      size.width / _viewBoxWidth,
      size.height / _viewBoxHeight,
    );

    final dx = (size.width - _viewBoxWidth * scale) / 2;

    final dy = (size.height - _viewBoxHeight * scale) / 2;

    canvas.save();
    canvas.translate(dx, dy);
    canvas.scale(scale);

    // CSS animation-timing-function: ease-in-out.
    final whiteFillProgress = _interval(
      time,
      0.32,
      0.50,
      curve: Curves.easeInOut,
    );

    final blueFillProgress = _interval(
      time,
      0.39,
      0.55,
      curve: Curves.easeInOut,
    );

    final detailFillProgress = _interval(
      time,
      0.44,
      0.58,
      curve: Curves.easeInOut,
    );

    // Viền được vẽ trước phần fill, giống thứ tự SVG.
    _paintConstruction(canvas, time);

    // Thân trắng: mở từ dưới lên + tăng opacity.
    if (whiteFillProgress > 0.0) {
      // CSS clip-path áp dụng trên viewBox 320x360,
      // không chỉ trên bounding box của path.
      final revealTop = _viewBoxHeight * (1.0 - whiteFillProgress);

      canvas.save();

      canvas.clipRect(
        Rect.fromLTRB(0, revealTop, _viewBoxWidth, _viewBoxHeight),
      );

      canvas.drawPath(
        _whitePath,
        _fillPaint(
          brightness == Brightness.light ? _blackShader : _whiteShader,
          whiteFillProgress,
        ),
      );

      canvas.restore();
    }

    // Ruy băng xanh:
    // translate(-12, 12) -> translate(0, 0).
    if (blueFillProgress > 0.0) {
      final remaining = 1.0 - blueFillProgress;

      canvas.save();

      canvas.translate(-12.0 * remaining, 12.0 * remaining);

      canvas.drawPath(_bluePath, _fillPaint(_blueShader, blueFillProgress));

      canvas.restore();
    }

    // Kim cương:
    // translate(-8, 8) -> translate(0, 0).
    if (detailFillProgress > 0.0) {
      final remaining = 1.0 - detailFillProgress;

      canvas.save();

      canvas.translate(-8.0 * remaining, 8.0 * remaining);

      canvas.drawPath(_detailPath, _fillPaint(_blueShader, detailFillProgress));

      canvas.restore();
    }

    canvas.restore();
  }

  void _paintConstruction(Canvas canvas, double time) {
    // CSS: opacity .65 tới 43%, sau đó về 0 ở 56%.
    final traceOpacity = 0.65 * (1.0 - _interval(time, 0.43, 0.56));

    if (traceOpacity <= 0.0) {
      return;
    }

    final tracePaint = Paint()
      ..isAntiAlias = true
      ..color =
          (brightness == Brightness.light
                  ? Colors.black
                  : const Color(0xFFB8C8DF))
              .withValues(alpha: traceOpacity)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..strokeCap = StrokeCap.butt
      ..strokeJoin = StrokeJoin.miter;

    final whiteTraceProgress = _interval(
      time,
      0.10,
      0.36,
      curve: Curves.easeInOut,
    );

    final blueTraceProgress = _interval(
      time,
      0.21,
      0.43,
      curve: Curves.easeInOut,
    );

    final detailTraceProgress = _interval(
      time,
      0.30,
      0.46,
      curve: Curves.easeInOut,
    );

    _drawTracedPath(canvas, _whitePath, whiteTraceProgress, tracePaint);

    _drawTracedPath(canvas, _bluePath, blueTraceProgress, tracePaint);

    _drawTracedPath(canvas, _detailPath, detailTraceProgress, tracePaint);
  }

  void _drawTracedPath(Canvas canvas, Path path, double progress, Paint paint) {
    final value = _clamp01(progress);

    if (value <= 0.0) {
      return;
    }

    if (value >= 1.0) {
      canvas.drawPath(path, paint);
      return;
    }

    final metrics = path.computeMetrics().toList();

    final totalLength = metrics.fold<double>(
      0.0,
      (total, metric) => total + metric.length,
    );

    var remainingLength = totalLength * value;

    for (final metric in metrics) {
      if (remainingLength <= 0.0) {
        break;
      }

      final length = math.min(remainingLength, metric.length);

      canvas.drawPath(metric.extractPath(0.0, length), paint);

      remainingLength -= length;
    }
  }

  @override
  bool shouldRepaint(covariant KanbanLogoPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.brightness != brightness;
  }
}

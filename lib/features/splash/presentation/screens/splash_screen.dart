import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/constants/app_version.dart';
import '../../../../core/widgets/kanban_logo.dart';
import '../../../../core/theme/app_typography.dart';

class SplashScreen extends StatefulWidget {
  static const Duration defaultDuration = Duration(milliseconds: 7200);

  final Duration totalDuration;
  final Future<void> Function() waitUntilReady;
  final WidgetBuilder destinationBuilder;

  const SplashScreen({
    super.key,
    this.totalDuration = defaultDuration,
    required this.waitUntilReady,
    required this.destinationBuilder,
  });

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  // Mặc định: 6 giây giới thiệu và 1,2 giây chuyển nền.
  static const double _introEnd = 5 / 6;

  Color get _darkBackground => Theme.of(context).brightness == Brightness.dark
      ? const Color(0xFF101014)
      : Theme.of(context).colorScheme.surfaceContainerHigh;
  Color get _loginBackground => Theme.of(context).scaffoldBackgroundColor;

  // Chỉ hiện nội dung trang mới sau khi logo đã biến mất.
  static const Duration _pageRevealDuration = Duration(milliseconds: 550);

  late final AnimationController _controller;

  bool _navigationStarted = false;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: widget.totalDuration,
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(_runSplash());
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  double _clamp01(double value) {
    return value.clamp(0.0, 1.0).toDouble();
  }

  double _progress(
    double time,
    double begin,
    double end, {
    Curve curve = Curves.linear,
  }) {
    final progress = _clamp01((time - begin) / (end - begin));

    return curve.transform(progress);
  }

  double _mix(double begin, double end, double progress) {
    return begin + (end - begin) * progress;
  }

  Future<void> _waitUntilReady() async {
    try {
      await widget.waitUntilReady();
    } catch (_) {
      // Màn hình đích tiếp tục xử lý trạng thái chuẩn bị của ứng dụng.
    }
  }

  // Nạp trước các biến thể font Inter cần thiết vào RAM để tránh hiện tượng giật chữ khi vào LoginScreen
  void _preloadFonts() {
    AppTypography.preload();
  }

  Future<void> _runSplash() async {
    final readyFuture = _waitUntilReady();
    _preloadFonts();

    final totalMilliseconds = widget.totalDuration.inMilliseconds;

    final introMilliseconds = (totalMilliseconds * _introEnd).round();

    final introDuration = Duration(milliseconds: introMilliseconds);

    final exitDuration = Duration(
      milliseconds: totalMilliseconds - introMilliseconds,
    );

    try {
      // 1. Vẽ logo, thu nhỏ, nhấc lên và hiện tên.
      await _controller
          .animateTo(_introEnd, duration: introDuration, curve: Curves.linear)
          .orCancel;

      // Chờ ứng dụng sẵn sàng trước khi chuyển cảnh
      await readyFuture;

      if (!mounted || _navigationStarted) {
        return;
      }

      _navigationStarted = true;

      // 2. Tên trượt xuống, logo hạ về giữa rồi nở và mờ.
      // Nền chuyển tối -> xám -> sáng.
      // Chưa điều hướng, nên nội dung Login chưa xuất hiện.
      await _controller
          .animateTo(1.0, duration: exitDuration, curve: Curves.linear)
          .orCancel;

      if (!mounted) {
        return;
      }

      // Đảm bảo khung hình cuối với nền sáng đã được vẽ
      // trước khi bắt đầu hiện nội dung trang tiếp theo.
      await WidgetsBinding.instance.endOfFrame;

      if (!mounted) {
        return;
      }

      // 3. Logo đã biến mất hoàn toàn.
      // Bây giờ mới fade nội dung trang tiếp theo vào.
      unawaited(
        Navigator.of(context).pushReplacement<void, void>(
          PageRouteBuilder<void>(
            transitionDuration: _pageRevealDuration,
            pageBuilder: (context, animation, secondaryAnimation) {
              return widget.destinationBuilder(context);
            },
            transitionsBuilder:
                (context, animation, secondaryAnimation, child) {
                  final contentOpacity = animation.drive(
                    CurveTween(
                      curve: const Interval(0.12, 1.0, curve: Curves.easeOut),
                    ),
                  );

                  final contentPosition = animation.drive(
                    Tween<Offset>(
                      begin: const Offset(0, 0.015),
                      end: Offset.zero,
                    ).chain(
                      CurveTween(
                        curve: const Interval(
                          0.12,
                          1.0,
                          curve: Curves.easeOutCubic,
                        ),
                      ),
                    ),
                  );

                  // Nền sáng luôn hiện đầy đủ.
                  // Chỉ trang đích fade/slide nhẹ phía trên nền.
                  return ColoredBox(
                    color: Theme.of(context).scaffoldBackgroundColor,
                    child: FadeTransition(
                      opacity: contentOpacity,
                      child: SlideTransition(
                        position: contentPosition,
                        child: child,
                      ),
                    ),
                  );
                },
          ),
        ),
      );
    } on TickerCanceled {
      // Widget đã bị gỡ khỏi cây trong lúc animation chạy.
    }
  }

  // Logo tăng kích thước liên tục trong chuyển cảnh.
  double _exitScale(double time) {
    if (time <= 0.20) {
      return _mix(0.70, 0.74, _progress(time, 0.0, 0.20));
    }

    if (time <= 0.35) {
      return _mix(0.74, 0.85, _progress(time, 0.20, 0.35));
    }

    if (time <= 0.55) {
      return _mix(0.85, 1.02, _progress(time, 0.35, 0.55));
    }

    if (time <= 0.75) {
      return _mix(1.02, 1.60, _progress(time, 0.55, 0.75));
    }

    return _mix(1.60, 2.10, _progress(time, 0.75, 0.95));
  }

  double _exitLogoOpacity(double time) {
    if (time <= 0.35) {
      return 1.0;
    }

    if (time <= 0.55) {
      return _mix(1.0, 0.9, _progress(time, 0.35, 0.55));
    }

    if (time <= 0.75) {
      return _mix(0.9, 0.55, _progress(time, 0.55, 0.75));
    }

    return _mix(0.55, 0.0, _progress(time, 0.75, 0.95));
  }

  // Nền chuyển riêng, không fade cả màn hình sang Login.
  Color _exitBackground(double time) {
    if (time <= 0.45) {
      return _darkBackground;
    }

    return Color.lerp(
      _darkBackground,
      _loginBackground,
      _progress(time, 0.45, 0.95),
    )!;
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final time = _controller.value;

        final introTime = _clamp01(time / _introEnd);

        final exitTime = _clamp01((time - _introEnd) / (1.0 - _introEnd));

        final isExiting = time >= _introEnd;

        final logoProgress = introTime;

        final settleProgress = _progress(
          introTime,
          0.56,
          0.77,
          curve: Curves.easeOutCubic,
        );

        double logoY = _mix(0.0, -40.0, settleProgress);

        double logoScale = _mix(1.0, 0.70, settleProgress);

        double logoOpacity = 1.0;

        final wordmarkEnterProgress = _progress(
          introTime,
          0.66,
          0.86,
          curve: Curves.easeOutCubic,
        );

        double wordmarkY = _mix(10.0, 0.0, wordmarkEnterProgress);

        double wordmarkOpacity = wordmarkEnterProgress;

        if (isExiting) {
          // Tên trượt xuống và biến mất trong 300 ms đầu của đoạn chuyển cảnh mặc định.
          final wordmarkExitProgress = _progress(
            exitTime,
            0.0,
            0.25,
            curve: Curves.easeInOutCubic,
          );

          wordmarkY = _mix(0.0, 32.0, wordmarkExitProgress);

          wordmarkOpacity = 1.0 - wordmarkExitProgress;

          // Logo hạ về giữa, đồng thời bắt đầu lớn nhẹ.
          if (exitTime <= 0.20) {
            logoY = _mix(-40.0, -10.0, _progress(exitTime, 0.0, 0.20));
          } else {
            logoY = _mix(-10.0, 0.0, _progress(exitTime, 0.20, 0.35));
          }

          logoScale = _exitScale(exitTime);
          logoOpacity = _exitLogoOpacity(exitTime);
        }

        final backgroundColor = isExiting
            ? _exitBackground(exitTime)
            : _darkBackground;

        return Scaffold(
          backgroundColor: backgroundColor,
          body: ClipRect(
            child: SizedBox.expand(
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Center(
                    child: SizedBox(
                      width: 260,
                      height: 280,
                      child: Stack(
                        clipBehavior: Clip.none,
                        alignment: Alignment.center,
                        children: [
                          Opacity(
                            opacity: _clamp01(logoOpacity),
                            child: Transform.translate(
                              offset: Offset(0, logoY),
                              child: Transform.scale(
                                scale: logoScale,
                                alignment: Alignment.center,
                                child: SizedBox(
                                  width: 176,
                                  height: 198,
                                  child: CustomPaint(
                                    painter: KanbanLogoPainter(
                                      progress: logoProgress,
                                      brightness: Theme.of(context).brightness,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),

                          Positioned(
                            top: 188,
                            left: 0,
                            right: 0,
                            child: Transform.translate(
                              offset: Offset(0, wordmarkY),
                              child: Opacity(
                                opacity: _clamp01(wordmarkOpacity),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'KBoard',
                                      textAlign: TextAlign.center,
                                      style: GoogleFonts.inter(
                                        fontSize: 28,
                                        fontWeight: FontWeight.w600,
                                        letterSpacing: -1.0,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurface,
                                      ),
                                    ),
                                    const SizedBox(height: 11),
                                    Text(
                                      'Quản lý công việc',
                                      textAlign: TextAlign.center,
                                      style: GoogleFonts.inter(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w400,
                                        letterSpacing: 1.1,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  Positioned(
                    bottom: 24,
                    child: Opacity(
                      opacity: _clamp01(wordmarkOpacity),
                      child: Text(
                        'Phiên bản $kAppVersion',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.inter(
                          fontSize: 11,
                          fontWeight: FontWeight.w400,
                          letterSpacing: 0.5,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

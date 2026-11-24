import 'package:flutter/material.dart';

Route<T> shortSlideRoute<T>(BuildContext context, WidgetBuilder builder) {
  if (Theme.of(context).platform != TargetPlatform.android) {
    return MaterialPageRoute<T>(builder: builder);
  }
  final duration = MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : const Duration(milliseconds: 180);
  return PageRouteBuilder<T>(
    transitionDuration: duration,
    reverseTransitionDuration: duration,
    pageBuilder: (context, _, _) => builder(context),
    transitionsBuilder: (_, animation, _, child) => SlideTransition(
      position: animation.drive(
        Tween(
          begin: const Offset(0.06, 0),
          end: Offset.zero,
        ).chain(CurveTween(curve: Curves.easeOutCubic)),
      ),
      child: child,
    ),
  );
}

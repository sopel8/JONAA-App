import 'package:flutter/material.dart';

/// Animated ring showing progress towards the daily goal.
class ProgressRing extends StatelessWidget {
  const ProgressRing({
    super.key,
    required this.progress,
    required this.center,
    this.size = 200,
  });

  /// 0.0 – 1.0 (values above 1 show a full ring).
  final double progress;
  final Widget center;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return SizedBox.square(
      dimension: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: progress.clamp(0.0, 1.0).toDouble()),
        duration: const Duration(milliseconds: 600),
        curve: Curves.easeOutCubic,
        builder: (context, value, child) => Stack(
          fit: StackFit.expand,
          children: [
            CircularProgressIndicator(
              value: value,
              strokeWidth: 14,
              strokeCap: StrokeCap.round,
              backgroundColor: c.surfaceContainerHighest,
            ),
            Center(child: child),
          ],
        ),
        child: center,
      ),
    );
  }
}

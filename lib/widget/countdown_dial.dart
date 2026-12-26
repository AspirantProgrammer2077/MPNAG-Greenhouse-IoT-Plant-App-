import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'describe.dart';
import 'pump_status.dart';

/// A timer dial for the pump: time left in the current phase.
class CountdownDial extends StatelessWidget {
  const CountdownDial({super.key, required this.status});

  final PumpStatus status;

  static const _size = 220.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final countdown = status.countdown;
    return Semantics(
      label: countdown == null
          ? status.title
          : '${status.title} ${describeDuration(countdown)}',
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: _size,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: status.progress ?? 0),
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 400),
          curve: Curves.easeOutCubic,
          builder: (context, progress, child) => CustomPaint(
            painter: _DialPainter(
              progress: progress,
              track: scheme.surfaceContainerHighest,
              fill: status.running
                  ? GreenhouseColors.of(context).watering
                  : scheme.primary,
            ),
            child: child,
          ),
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  status.title,
                  textAlign: TextAlign.center,
                  style: countdown == null
                      ? theme.textTheme.titleLarge
                      : theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                ),
                if (countdown != null)
                  FittedBox(
                    child: Text(
                      describeCountdown(countdown),
                      style: theme.textTheme.displayMedium?.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DialPainter extends CustomPainter {
  _DialPainter({
    required this.progress,
    required this.track,
    required this.fill,
  });

  final double progress;
  final Color track;
  final Color fill;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 12.0;
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, math.pi * 2, false, paint..color = track);
    if (progress > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        math.pi * 2 * progress,
        false,
        paint..color = fill,
      );
    }
  }

  @override
  bool shouldRepaint(_DialPainter old) =>
      old.progress != progress || old.track != track || old.fill != fill;
}

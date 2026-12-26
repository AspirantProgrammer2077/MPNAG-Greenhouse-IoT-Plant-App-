import 'package:flutter/material.dart';

import 'describe.dart';

/// A large reading with a scale showing where it sits in the comfort range.
class ReadingMeter extends StatelessWidget {
  const ReadingMeter({
    super.key,
    required this.label,
    required this.value,
    required this.unit,
    required this.color,
    required this.scale,
    required this.comfort,
    required this.format,
  });

  final String label;

  /// Null while the sensor gives no reading.
  final double? value;
  final String unit;
  final Color color;

  /// Ends of the drawn scale, in the same unit as [value].
  final ({double min, double max}) scale;
  final ({double min, double max}) comfort;
  final String Function(double value) format;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final shown = value == null ? '––' : format(value!);
    final range =
        '${comfort.min.round()} to '
        '${withUnit('${comfort.max.round()}', unit)}';
    return Semantics(
      label: value == null
          ? '$label: no reading'
          : '$label: ${withUnit(shown, unit)}. Comfort range $range.',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              Flexible(child: Text(label, style: theme.textTheme.labelLarge)),
            ],
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text.rich(
              TextSpan(
                text: shown,
                children: [
                  TextSpan(
                    text: ' $unit',
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              style: theme.textTheme.displayMedium,
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 16,
            width: double.infinity,
            child: CustomPaint(
              painter: _ScalePainter(
                value: value,
                scale: scale,
                comfort: comfort,
                track: scheme.surfaceContainerHighest,
                zone: color.withValues(alpha: 0.32),
                marker: color,
                ring: scheme.surfaceContainerLowest,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Comfort $range',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _ScalePainter extends CustomPainter {
  _ScalePainter({
    required this.value,
    required this.scale,
    required this.comfort,
    required this.track,
    required this.zone,
    required this.marker,
    required this.ring,
  });

  final double? value;
  final ({double min, double max}) scale;
  final ({double min, double max}) comfort;
  final Color track, zone, marker, ring;

  @override
  void paint(Canvas canvas, Size size) {
    const radius = 7.0;
    final middle = size.height / 2;
    double at(double v) =>
        radius +
        ((v - scale.min) / (scale.max - scale.min)).clamp(0.0, 1.0) *
            (size.width - radius * 2);
    void bar(double from, double to, Color color) => canvas.drawRRect(
      RRect.fromLTRBR(
        from,
        middle - 3,
        to,
        middle + 3,
        const Radius.circular(3),
      ),
      Paint()..color = color,
    );
    bar(0, size.width, track);
    bar(at(comfort.min), at(comfort.max), zone);
    if (value case final value?) {
      final center = Offset(at(value), middle);
      canvas
        ..drawCircle(center, radius + 1, Paint()..color = ring)
        ..drawCircle(center, radius - 1, Paint()..color = marker);
    }
  }

  @override
  bool shouldRepaint(_ScalePainter old) =>
      old.value != value ||
      old.scale != scale ||
      old.comfort != comfort ||
      old.marker != marker ||
      old.track != track;
}

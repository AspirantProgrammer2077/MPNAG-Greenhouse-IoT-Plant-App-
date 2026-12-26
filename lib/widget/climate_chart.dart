import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'describe.dart';

typedef ChartPoint = ({DateTime time, double value});

/// One measurement over time, with its comfort range shaded behind it.
class ClimateChart extends StatelessWidget {
  const ClimateChart({
    super.key,
    required this.name,
    required this.points,
    required this.color,
    required this.unit,
    required this.comfort,
    required this.maxGap,
    this.height = 200,
  });

  /// What is plotted, for screen readers.
  final String name;
  final List<ChartPoint> points;
  final Color color;
  final String unit;
  final ({double min, double max}) comfort;

  /// Longer silences than this are drawn as a break in the line.
  final Duration maxGap;
  final double height;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    if (points.length < 2) {
      return SizedBox(
        height: height,
        child: Center(
          child: Text(
            'The chart appears after a few readings.',
            style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ),
      );
    }

    final start = points.first.time;
    final span = points.last.time.difference(start);
    // Minutes since midnight, so axis labels land on round clock times.
    final midnight = DateTime(start.year, start.month, start.day);
    double x(DateTime time) => time.difference(midnight).inMilliseconds / 60000;
    DateTime timeAt(double x) =>
        midnight.add(Duration(milliseconds: (x * 60000).round()));

    final spots = <FlSpot>[];
    for (var i = 0; i < points.length; i++) {
      if (i > 0 && points[i].time.difference(points[i - 1].time) > maxGap) {
        spots.add(FlSpot.nullSpot);
      }
      spots.add(FlSpot(x(points[i].time), points[i].value));
    }

    final low = points.map((point) => point.value).reduce(math.min);
    final high = points.map((point) => point.value).reduce(math.max);
    final step = _niceStep(math.max(high - low, 2) / 3);
    final minY = ((low - step * 0.25) / step).floor() * step;
    final maxY = ((high + step * 0.25) / step).ceil() * step;

    final axis = text.labelSmall!.copyWith(
      color: scheme.onSurfaceVariant,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final labelStep = _timeStep(span);
    final timeFormat = span > const Duration(days: 2)
        ? DateFormat.E()
        : span > const Duration(minutes: 30)
        ? DateFormat.j()
        : DateFormat.jm();
    final tooltipTime = span > const Duration(days: 2)
        ? DateFormat('EEE d MMM, ').add_j()
        : DateFormat.jm();

    return Semantics(
      label:
          '$name chart. Lowest ${low.toStringAsFixed(1)}$unit, '
          'highest ${high.toStringAsFixed(1)}$unit, '
          'latest ${points.last.value.toStringAsFixed(1)}$unit.',
      child: ExcludeSemantics(
        child: SizedBox(
          height: height,
          child: LineChart(
            duration: Duration.zero,
            LineChartData(
              minX: x(start),
              maxX: x(points.last.time),
              minY: minY,
              maxY: maxY,
              rangeAnnotations: RangeAnnotations(
                horizontalRangeAnnotations: [
                  if (comfort.max > minY && comfort.min < maxY)
                    HorizontalRangeAnnotation(
                      y1: math.max(comfort.min, minY),
                      y2: math.min(comfort.max, maxY),
                      color: scheme.surfaceContainer,
                    ),
                ],
              ),
              gridData: FlGridData(
                drawVerticalLine: false,
                horizontalInterval: step,
                getDrawingHorizontalLine: (_) =>
                    FlLine(color: scheme.outlineVariant, strokeWidth: 1),
              ),
              borderData: FlBorderData(show: false),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(),
                leftTitles: const AxisTitles(),
                rightTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    interval: step,
                    reservedSize: 44,
                    getTitlesWidget: (value, meta) => SideTitleWidget(
                      meta: meta,
                      child: Text(
                        '${value.toStringAsFixed(step < 1 ? 1 : 0)}'
                        '${unit.substring(0, 1)}',
                        style: axis,
                      ),
                    ),
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    interval: labelStep.inMinutes.toDouble(),
                    reservedSize: 28,
                    minIncluded: false,
                    maxIncluded: false,
                    getTitlesWidget: (value, meta) => SideTitleWidget(
                      meta: meta,
                      child: Text(
                        timeFormat.format(timeAt(value)),
                        style: axis,
                      ),
                    ),
                  ),
                ),
              ),
              lineTouchData: LineTouchData(
                touchSpotThreshold: 40,
                getTouchedSpotIndicator: (_, indexes) => [
                  for (final _ in indexes)
                    TouchedSpotIndicatorData(
                      FlLine(color: scheme.outline, strokeWidth: 1),
                      FlDotData(getDotPainter: (_, _, _, _) => _dot(scheme)),
                    ),
                ],
                touchTooltipData: LineTouchTooltipData(
                  fitInsideHorizontally: true,
                  fitInsideVertically: true,
                  getTooltipColor: (_) => scheme.inverseSurface,
                  tooltipBorderRadius: BorderRadius.circular(8),
                  getTooltipItems: (touched) => [
                    for (final spot in touched)
                      LineTooltipItem(
                        '${withUnit(spot.y.toStringAsFixed(1), unit)}\n',
                        text.labelLarge!.copyWith(
                          color: scheme.onInverseSurface,
                        ),
                        children: [
                          TextSpan(
                            text: tooltipTime.format(timeAt(spot.x)),
                            style: text.labelSmall!.copyWith(
                              color: scheme.onInverseSurface.withValues(
                                alpha: 0.8,
                              ),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
              lineBarsData: [
                LineChartBarData(
                  spots: spots,
                  color: color,
                  barWidth: 2,
                  isStrokeCapRound: true,
                  isStrokeJoinRound: true,
                  dotData: FlDotData(
                    checkToShowDot: (spot, bar) => spot == bar.spots.last,
                    getDotPainter: (_, _, _, _) => _dot(scheme),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  FlDotPainter _dot(ColorScheme scheme) => FlDotCirclePainter(
    radius: 4.5,
    color: color,
    strokeWidth: 2,
    strokeColor: scheme.surfaceContainerLowest,
  );

  static double _niceStep(double rough) {
    for (final step in const [0.5, 1.0, 2.0, 5.0, 10.0, 20.0]) {
      if (step >= rough) return step;
    }
    return 50;
  }

  static Duration _timeStep(Duration span) {
    for (final step in const [
      Duration(minutes: 1),
      Duration(minutes: 2),
      Duration(minutes: 5),
      Duration(minutes: 15),
      Duration(hours: 1),
      Duration(hours: 3),
      Duration(hours: 6),
      Duration(days: 1),
    ]) {
      if (span.inSeconds / step.inSeconds <= 5) return step;
    }
    return span > const Duration(days: 8)
        ? const Duration(days: 2)
        : const Duration(days: 1);
  }
}

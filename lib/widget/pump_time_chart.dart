import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../theme/app_theme.dart';
import 'describe.dart';

/// Total pump time per day, as columns.
class PumpTimeChart extends StatelessWidget {
  const PumpTimeChart({super.key, required this.days});

  final List<({DateTime day, Duration pumpTime, int runs})> days;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = GreenhouseColors.of(context).watering;
    final longest = days.map((day) => day.pumpTime.inSeconds).fold(0, math.max);
    final label = theme.textTheme.labelSmall!.copyWith(
      color: scheme.onSurfaceVariant,
    );

    return Semantics(
      label:
          'Pump time per day. ${days.map((day) => '${DateFormat.EEEE().format(day.day)}: '
              '${describeDuration(day.pumpTime)}').join('. ')}',
      child: ExcludeSemantics(
        child: SizedBox(
          height: 180,
          child: BarChart(
            duration: Duration.zero,
            BarChartData(
              maxY: math.max(longest, 1) * 1.18,
              gridData: const FlGridData(show: false),
              borderData: FlBorderData(
                show: true,
                border: Border(
                  bottom: BorderSide(color: scheme.outlineVariant),
                ),
              ),
              titlesData: FlTitlesData(
                leftTitles: const AxisTitles(),
                rightTitles: const AxisTitles(),
                topTitles: const AxisTitles(),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 44,
                    getTitlesWidget: (value, meta) {
                      final day = days[value.toInt()];
                      final today = value.toInt() == days.length - 1;
                      return SideTitleWidget(
                        meta: meta,
                        child: Text.rich(
                          TextSpan(
                            text: '${_short(day.pumpTime)}\n',
                            style: label.copyWith(
                              color: scheme.onSurface,
                              fontWeight: FontWeight.w600,
                            ),
                            children: [
                              TextSpan(
                                text: today
                                    ? 'Today'
                                    : DateFormat.E().format(day.day),
                                style: label,
                              ),
                            ],
                          ),
                          textAlign: TextAlign.center,
                        ),
                      );
                    },
                  ),
                ),
              ),
              barTouchData: BarTouchData(
                touchExtraThreshold: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 24,
                ),
                touchTooltipData: BarTouchTooltipData(
                  fitInsideHorizontally: true,
                  fitInsideVertically: true,
                  getTooltipColor: (_) => scheme.inverseSurface,
                  tooltipBorderRadius: BorderRadius.circular(8),
                  getTooltipItem: (_, index, _, _) => BarTooltipItem(
                    '${describeDuration(days[index].pumpTime)}\n',
                    theme.textTheme.labelLarge!.copyWith(
                      color: scheme.onInverseSurface,
                    ),
                    children: [
                      TextSpan(
                        text: days[index].runs == 1
                            ? '1 watering'
                            : '${days[index].runs} waterings',
                        style: theme.textTheme.labelSmall!.copyWith(
                          color: scheme.onInverseSurface.withValues(alpha: 0.8),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              barGroups: [
                for (final (index, day) in days.indexed)
                  BarChartGroupData(
                    x: index,
                    barRods: [
                      BarChartRodData(
                        toY: day.pumpTime.inSeconds.toDouble(),
                        width: 22,
                        color: color,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(4),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Minutes and seconds, short enough to sit under a column.
  static String _short(Duration time) =>
      time == Duration.zero ? '0' : describeCountdown(time);
}

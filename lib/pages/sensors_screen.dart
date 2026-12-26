import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/activity.dart';
import '../state/greenhouse_controller.dart';
import '../state/settings_controller.dart';
import '../theme/app_theme.dart';
import '../widget/climate_chart.dart';
import '../widget/common.dart';
import '../widget/describe.dart';

enum _Range {
  live('Live', Duration(minutes: 5), Duration(seconds: 15)),
  day('24 hours', Duration(hours: 24), Duration(minutes: 30)),
  week('7 days', Duration(days: 7), Duration(hours: 3));

  const _Range(this.label, this.span, this.maxGap);

  final String label;
  final Duration span;
  final Duration maxGap;
}

/// Temperature and humidity over time, as charts or as a table.
class SensorsScreen extends StatefulWidget {
  const SensorsScreen({super.key});

  @override
  State<SensorsScreen> createState() => _SensorsScreenState();
}

class _SensorsScreenState extends State<SensorsScreen> {
  var _range = _Range.day;
  var _table = false;

  @override
  Widget build(BuildContext context) {
    final greenhouse = context.watch<GreenhouseController>();
    final settings = context.watch<SettingsController>();
    final colors = GreenhouseColors.of(context);
    final comfort = settings.comfort;
    final samples = _samples(greenhouse);
    double shown(double celsius) => settings.displayTemperature(celsius);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Climate'),
        actions: [
          IconButton(
            tooltip: _table ? 'Show charts' : 'Show as a table',
            onPressed: () => setState(() => _table = !_table),
            icon: Icon(_table ? Icons.show_chart : Icons.table_rows_outlined),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: PageBody(
        maxWidth: 1160,
        children: [
          SegmentedButton<_Range>(
            showSelectedIcon: false,
            segments: [
              for (final range in _Range.values)
                ButtonSegment(value: range, label: Text(range.label)),
            ],
            selected: {_range},
            onSelectionChanged: (value) => setState(() => _range = value.first),
          ),
          if (samples.isEmpty)
            EmptyState(
              icon: Icons.show_chart,
              title: _range == _Range.live && !greenhouse.isConnected
                  ? 'Not connected'
                  : 'No readings yet',
              message:
                  'Readings are recorded while the app is connected to '
                  'the greenhouse.',
            )
          else if (_table) ...[
            const SizedBox(height: 20),
            _ReadingsTable(samples: samples, range: _range),
          ] else
            SideBySide(
              first: _Measurement(
                title: 'Temperature',
                values: [
                  for (final sample in samples)
                    (time: sample.time, value: shown(sample.temperature)),
                ],
                color: colors.temperature,
                unit: settings.temperatureUnit,
                comfort: (
                  min: shown(comfort.minTemperature),
                  max: shown(comfort.maxTemperature),
                ),
                maxGap: _range.maxGap,
              ),
              second: _Measurement(
                title: 'Humidity',
                values: [
                  for (final sample in samples)
                    (time: sample.time, value: sample.humidity),
                ],
                color: colors.humidity,
                unit: '%',
                comfort: (min: comfort.minHumidity, max: comfort.maxHumidity),
                maxGap: _range.maxGap,
              ),
            ),
        ],
      ),
    );
  }

  List<ClimateSample> _samples(GreenhouseController greenhouse) {
    switch (_range) {
      case _Range.live:
        return [
          for (final data in greenhouse.live)
            if (!data.sensorFault)
              ClimateSample(
                time: data.timestamp,
                temperature: data.temperatureCelsius!,
                humidity: data.humidityPercent!,
              ),
        ];
      case _Range.day:
        return greenhouse.samplesFor(_range.span);
      case _Range.week:
        return _hourly(greenhouse.samplesFor(_range.span));
    }
  }

  /// Averages by hour: a week of five-minute samples is more than a phone
  /// screen can show.
  static List<ClimateSample> _hourly(List<ClimateSample> samples) {
    final hours = <DateTime, List<ClimateSample>>{};
    for (final sample in samples) {
      final time = sample.time;
      final hour = DateTime(time.year, time.month, time.day, time.hour);
      (hours[hour] ??= []).add(sample);
    }
    return [
      for (final MapEntry(key: hour, value: group) in hours.entries)
        ClimateSample(
          time: hour,
          temperature:
              group.fold(0.0, (sum, s) => sum + s.temperature) / group.length,
          humidity:
              group.fold(0.0, (sum, s) => sum + s.humidity) / group.length,
        ),
    ];
  }
}

class _Measurement extends StatelessWidget {
  const _Measurement({
    required this.title,
    required this.values,
    required this.color,
    required this.unit,
    required this.comfort,
    required this.maxGap,
  });

  final String title;
  final List<ChartPoint> values;
  final Color color;
  final String unit;
  final ({double min, double max}) comfort;
  final Duration maxGap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final numbers = values.map((point) => point.value);
    final average = numbers.reduce((a, b) => a + b) / values.length;

    Widget figure(String label, double value) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              withUnit(value.toStringAsFixed(1), unit),
              style: theme.textTheme.titleLarge,
            ),
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(title),
        Panel(
          padding: const EdgeInsets.fromLTRB(20, 18, 8, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  figure('Now', values.last.value),
                  figure('Lowest', numbers.reduce(math.min)),
                  figure('Average', average),
                  figure('Highest', numbers.reduce(math.max)),
                ],
              ),
              const SizedBox(height: 18),
              ClimateChart(
                name: title,
                points: values,
                color: color,
                unit: unit,
                comfort: comfort,
                maxGap: maxGap,
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Container(
                    width: 16,
                    height: 12,
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'Comfort range, ${comfort.min.round()} to '
                      '${withUnit('${comfort.max.round()}', unit)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ReadingsTable extends StatelessWidget {
  const _ReadingsTable({required this.samples, required this.range});

  final List<ClimateSample> samples;
  final _Range range;

  static const _rows = 48;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    final theme = Theme.of(context);
    final format = range == _Range.week
        ? DateFormat('EEE, ').add_j()
        : DateFormat.jms();
    final time = range == _Range.day ? DateFormat.jm() : format;
    // Newest first, thinned evenly so the table stays scannable.
    final every = math.max(1, (samples.length / _rows).ceil());
    final rows = [
      for (var i = samples.length - 1; i >= 0; i -= every) samples[i],
    ];
    final number = theme.textTheme.bodyMedium?.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    TableRow row(List<Widget> cells, {bool last = false}) => TableRow(
      decoration: last
          ? null
          : BoxDecoration(
              border: Border(
                bottom: BorderSide(color: theme.colorScheme.outlineVariant),
              ),
            ),
      children: [
        for (final (index, cell) in cells.indexed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 11),
            child: Align(
              alignment: index == 0
                  ? AlignmentDirectional.centerStart
                  : AlignmentDirectional.centerEnd,
              child: cell,
            ),
          ),
      ],
    );

    return Panel(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      child: Table(
        columnWidths: const {0: FlexColumnWidth(1.3)},
        children: [
          row([
            Text('Time', style: theme.textTheme.labelMedium),
            Text('Temperature', style: theme.textTheme.labelMedium),
            Text('Humidity', style: theme.textTheme.labelMedium),
          ]),
          for (final (index, sample) in rows.indexed)
            row([
              Text(time.format(sample.time), style: number),
              Text(
                '${settings.displayTemperature(sample.temperature).toStringAsFixed(1)}'
                ' ${settings.temperatureUnit}',
                style: number,
              ),
              Text('${sample.humidity.toStringAsFixed(1)}%', style: number),
            ], last: index == rows.length - 1),
        ],
      ),
    );
  }
}

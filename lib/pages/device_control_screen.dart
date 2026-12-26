import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/sensor_data.dart';
import '../state/greenhouse_controller.dart';
import '../widget/common.dart';
import '../widget/countdown_dial.dart';
import '../widget/describe.dart';
import '../widget/pump_status.dart';
import '../widget/pump_time_chart.dart';
import 'connection_screen.dart';

/// Everything about the pump: run it, schedule it, and see what it did.
class DeviceControlScreen extends StatelessWidget {
  const DeviceControlScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final greenhouse = context.watch<GreenhouseController>();
    final days = greenhouse.pumpTimePerDay(7);
    final hasHistory = days.any((day) => day.runs > 0);
    final history = hasHistory
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SectionTitle('Pump time per day'),
              Panel(child: PumpTimeChart(days: days)),
            ],
          )
        : const SizedBox.shrink();
    return Scaffold(
      appBar: AppBar(title: const Text('Watering')),
      body: greenhouse.isConnected
          ? PageBody(
              maxWidth: 1160,
              children: [
                SideBySide(
                  firstTitle: 'Pump',
                  first: const _Pump(),
                  second: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [const _Schedule(), history],
                  ),
                ),
              ],
            )
          : PageBody(
              children: [
                EmptyState(
                  icon: Icons.water_drop_outlined,
                  title: 'Not connected',
                  message:
                      'Connect to the greenhouse to run the pump or '
                      'change its schedule.',
                  action: FilledButton(
                    onPressed: () => ConnectionScreen.open(context),
                    child: const Text('Connect'),
                  ),
                ),
                history,
              ],
            ),
    );
  }
}

class _Pump extends StatefulWidget {
  const _Pump();

  @override
  State<_Pump> createState() => _PumpState();
}

class _PumpState extends State<_Pump> {
  static const _lengths = [
    Duration(seconds: 15),
    Duration(seconds: 30),
    Duration(minutes: 1),
    Duration(minutes: 2),
  ];

  var _length = _lengths[1];

  @override
  Widget build(BuildContext context) {
    final greenhouse = context.watch<GreenhouseController>();
    final theme = Theme.of(context);
    final status = PumpStatus.of(greenhouse);
    final data = greenhouse.latest;
    final paused =
        data != null &&
        data.manualMode &&
        !data.relayActive &&
        greenhouse.manualRun == null;
    final enabled = greenhouse.canControl;

    return Panel(
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(child: CountdownDial(status: status)),
          const SizedBox(height: 20),
          Text(
            status.detail,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 24),
          if (status.running)
            FilledButton.icon(
              onPressed: enabled
                  ? () => runCommand(context, greenhouse.stopWatering)
                  : null,
              icon: const Icon(Icons.stop_rounded),
              label: const Text('Stop watering'),
            )
          else ...[
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final length in _lengths)
                  ChoiceChip(
                    label: Text(describeDuration(length)),
                    showCheckmark: false,
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                    selected: _length == length,
                    onSelected: enabled
                        ? (_) => setState(() => _length = length)
                        : null,
                  ),
              ],
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: enabled
                  ? () =>
                        runCommand(context, () => greenhouse.waterNow(_length))
                  : null,
              icon: const Icon(Icons.water_drop),
              label: Text('Water for ${describeDuration(_length)}'),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: enabled
                  ? () => runCommand(
                      context,
                      paused
                          ? greenhouse.resumeSchedule
                          : greenhouse.pauseSchedule,
                    )
                  : null,
              child: Text(
                paused ? 'Resume the schedule' : 'Pause the schedule',
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Schedule extends StatefulWidget {
  const _Schedule();

  @override
  State<_Schedule> createState() => _ScheduleState();
}

class _ScheduleState extends State<_Schedule> {
  /// Interval steps in seconds, from bench testing to once a day.
  static const _intervals = [
    30, 60, 120, 300, 600, 900, 1800, 3600, //
    7200, 10800, 14400, 21600, 28800, 43200, 86400,
  ];
  static const _minDuration = 5;
  static const _maxDuration = 120;

  /// Null until the user changes something, so the form follows the device.
  WateringSchedule? _draft;
  bool _saving = false;

  Future<void> _save(WateringSchedule draft) async {
    final greenhouse = context.read<GreenhouseController>();
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    WateringSchedule? result;
    final sent = await runCommand(
      context,
      () async => result = await greenhouse.applySchedule(draft),
    );
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (sent) _draft = null;
    });
    if (!sent) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            result == draft
                ? 'Schedule saved on the controller.'
                : 'The controller did not accept that schedule and kept its own.',
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final greenhouse = context.watch<GreenhouseController>();
    final reported = greenhouse.reportedSchedule;
    if (reported == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final schedule = _draft ?? reported;
    final changed = _draft != null && _draft != reported;
    final enabled = greenhouse.canControl && !_saving;

    // The device may use an interval that is not one of the steps.
    var step = _intervals.length - 1;
    for (var i = 0; i < _intervals.length; i++) {
      if (_intervals[i] >= schedule.intervalSeconds) {
        step = i;
        break;
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Schedule'),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _LabelledSlider(
                label: 'Water every',
                value: describeDuration(
                  Duration(seconds: schedule.intervalSeconds),
                ),
                position: step.toDouble(),
                max: _intervals.length - 1,
                divisions: _intervals.length - 1,
                onChanged: enabled
                    ? (value) => setState(
                        () => _draft = schedule.copyWith(
                          intervalSeconds: _intervals[value.round()],
                        ),
                      )
                    : null,
              ),
              const SizedBox(height: 12),
              _LabelledSlider(
                label: 'Run the pump for',
                value: describeDuration(
                  Duration(seconds: schedule.durationSeconds),
                ),
                position: schedule.durationSeconds
                    .clamp(_minDuration, _maxDuration)
                    .toDouble(),
                min: _minDuration,
                max: _maxDuration,
                divisions: (_maxDuration - _minDuration) ~/ 5,
                onChanged: enabled
                    ? (value) => setState(
                        () => _draft = schedule.copyWith(
                          durationSeconds: value.round(),
                        ),
                      )
                    : null,
              ),
              const SizedBox(height: 8),
              Text(
                'Adds up to about '
                '${describeRoughly(schedule.pumpTimePerDay)} of pump time '
                'a day.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      onPressed: changed && enabled
                          ? () => _save(schedule)
                          : null,
                      child: Text(_saving ? 'Saving' : 'Save schedule'),
                    ),
                  ),
                  if (changed && !_saving) ...[
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: () => setState(() => _draft = null),
                      child: const Text('Undo'),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LabelledSlider extends StatelessWidget {
  const _LabelledSlider({
    required this.label,
    required this.value,
    required this.position,
    required this.max,
    required this.divisions,
    required this.onChanged,
    this.min = 0,
  });

  final String label;
  final String value;
  final double position;
  final int min;
  final int max;
  final int divisions;
  final ValueChanged<double>? onChanged;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      children: [
        Row(
          children: [
            Expanded(child: Text(label, style: text.titleMedium)),
            Text(value, style: text.titleLarge),
          ],
        ),
        Slider(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          value: position,
          min: min.toDouble(),
          max: max.toDouble(),
          divisions: divisions,
          onChanged: onChanged,
          semanticFormatterCallback: (_) => '$label $value',
        ),
      ],
    );
  }
}

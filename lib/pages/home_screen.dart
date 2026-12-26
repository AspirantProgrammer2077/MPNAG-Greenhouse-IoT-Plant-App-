import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/activity.dart';
import '../models/sensor_data.dart';
import '../state/greenhouse_controller.dart';
import '../state/settings_controller.dart';
import '../theme/app_theme.dart';
import '../widget/activity_list.dart';
import '../widget/climate_chart.dart';
import '../widget/common.dart';
import '../widget/describe.dart';
import '../widget/greenhouse_scene.dart';
import '../widget/pump_status.dart';
import '../widget/reading_meter.dart';
import 'connection_screen.dart';
import 'history_screen.dart';

/// The greenhouse at a glance: is it fine, and when does it water next?
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.onStartDemo});

  final VoidCallback onStartDemo;

  @override
  Widget build(BuildContext context) {
    final greenhouse = context.watch<GreenhouseController>();
    final now = DateTime.now();
    final sky = SkyColors.at(now.hour + (now.minute ~/ 5) / 12);
    final ink = sky.ink;
    final size = MediaQuery.sizeOf(context);
    final padding = MediaQuery.paddingOf(context);
    final sceneHeight = (size.height * 0.44).clamp(260.0, 430.0);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: ink == Colors.white
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            expandedHeight: sceneHeight - padding.top,
            backgroundColor: sky.top,
            foregroundColor: ink,
            systemOverlayStyle: ink == Colors.white
                ? SystemUiOverlayStyle.light
                : SystemUiOverlayStyle.dark,
            title: Text(
              'MPNAG Greenhouse',
              style: Theme.of(
                context,
              ).appBarTheme.titleTextStyle?.copyWith(color: ink, fontSize: 20),
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 16),
                child: ConnectionChip(
                  phase: greenhouse.phase,
                  kind: greenhouse.linkKind,
                  onPressed: () => ConnectionScreen.open(context),
                ),
              ),
            ],
            flexibleSpace: _CollapsingScene(
              height: sceneHeight,
              collapsedHeight: padding.top + kToolbarHeight,
              child: GreenhouseScene(
                time: now,
                humidity: greenhouse.latest?.humidityPercent,
                pumpOn: greenhouse.latest?.relayActive ?? false,
                status: switch (greenhouse.phase) {
                  ConnectionPhase.live => SceneStatus.live,
                  ConnectionPhase.interrupted => SceneStatus.trouble,
                  _ => SceneStatus.off,
                },
                topInset: padding.top + kToolbarHeight + 6,
              ),
            ),
          ),
          SliverSafeArea(
            top: false,
            sliver: SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 40),
              sliver: SliverToBoxAdapter(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1080),
                    child: greenhouse.isConnected
                        ? const _Connected()
                        : _Offline(onStartDemo: onStartDemo),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Keeps the scene at full size and slides it away under the title.
class _CollapsingScene extends StatelessWidget {
  const _CollapsingScene({
    required this.height,
    required this.collapsedHeight,
    required this.child,
  });

  final double height;
  final double collapsedHeight;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final open =
          ((constraints.maxHeight - collapsedHeight) /
                  (height - collapsedHeight))
              .clamp(0.0, 1.0);
      return ClipRect(
        child: OverflowBox(
          alignment: Alignment.bottomCenter,
          minHeight: height,
          maxHeight: height,
          child: Opacity(
            opacity: Curves.easeOut.transform((open * 1.6).clamp(0, 1)),
            child: child,
          ),
        ),
      );
    },
  );
}

class _Offline extends StatelessWidget {
  const _Offline({required this.onStartDemo});

  final VoidCallback onStartDemo;

  @override
  Widget build(BuildContext context) {
    final greenhouse = context.watch<GreenhouseController>();
    final theme = Theme.of(context);
    final connecting = greenhouse.phase == ConnectionPhase.connecting;
    return Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (greenhouse.problem case final problem?) ...[
              Notice(
                tone: NoticeTone.error,
                message: problem.message,
                detail: problem.recovery,
              ),
              const SizedBox(height: 24),
            ],
            Text(
              connecting
                  ? 'Connecting to ${greenhouse.linkLabel}'
                  : 'Watch the climate. Water on time.',
              style: theme.textTheme.headlineMedium,
            ),
            const SizedBox(height: 8),
            Text(
              connecting
                  ? 'This usually takes a few seconds.'
                  : 'Connect the ESP32 in your greenhouse, or look around '
                        'with a simulated one first.',
              style: theme.textTheme.bodyLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 24),
            if (connecting)
              const LinearProgressIndicator()
            else ...[
              FilledButton(
                onPressed: onStartDemo,
                child: const Text('Open the demo greenhouse'),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () => ConnectionScreen.open(context),
                child: const Text('Connect my ESP32'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Connected extends StatelessWidget {
  const _Connected();

  static const _twoColumnsFrom = 760.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (constraints.maxWidth < _twoColumnsFrom) {
        return const Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Verdict(),
            SizedBox(height: 20),
            _Readings(),
            SizedBox(height: 12),
            WateringPanel(),
            _LastDay(),
            _Recent(),
          ],
        );
      }
      return const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 6,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Verdict(),
                SizedBox(height: 20),
                _Readings(),
                _LastDay(),
              ],
            ),
          ),
          SizedBox(width: 32),
          Expanded(
            flex: 4,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [WateringPanel(), _Recent()],
            ),
          ),
        ],
      );
    },
  );
}

/// One sentence that answers "is everything all right in there?"
class _Verdict extends StatelessWidget {
  const _Verdict();

  @override
  Widget build(BuildContext context) {
    final greenhouse = context.watch<GreenhouseController>();
    final comfort = context.watch<SettingsController>().comfort;
    final theme = Theme.of(context);
    final data = greenhouse.latest;

    if (greenhouse.phase == ConnectionPhase.interrupted) {
      return Notice(
        tone: NoticeTone.warning,
        message: 'Lost contact with ${greenhouse.linkLabel}',
        detail: data == null
            ? 'Trying to reconnect.'
            : 'Trying to reconnect. Last reading at '
                  '${DateFormat.jm().format(data.timestamp)}.',
      );
    }
    if (data == null) {
      return Text(
        'Waiting for the first reading',
        style: theme.textTheme.headlineMedium,
      );
    }
    if (data.sensorFault) {
      return const Notice(
        tone: NoticeTone.error,
        message: 'The climate sensor is not answering',
        detail: 'Check the DHT11 wiring on GPIO 4. Watering still works.',
      );
    }
    final problem = comfort.problemWith(
      data.temperatureCelsius!,
      data.humidityPercent!,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          problem == null ? 'Comfortable inside' : alertTitle(problem),
          style: theme.textTheme.headlineMedium,
        ),
        const SizedBox(height: 4),
        Text(
          problem == null
              ? 'Temperature and humidity are in range.'
              : alertAdvice(problem),
          style: theme.textTheme.bodyLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _Readings extends StatelessWidget {
  const _Readings();

  @override
  Widget build(BuildContext context) {
    final data = context.select<GreenhouseController, SensorData?>(
      (greenhouse) => greenhouse.latest,
    );
    final settings = context.watch<SettingsController>();
    final colors = GreenhouseColors.of(context);
    final comfort = settings.comfort;
    double shown(double celsius) => settings.displayTemperature(celsius);
    final temperature = data?.temperatureCelsius;
    return Panel(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ReadingMeter(
              label: 'Temperature',
              value: temperature == null ? null : shown(temperature),
              unit: settings.temperatureUnit,
              color: colors.temperature,
              scale: (min: shown(5), max: shown(45)),
              comfort: (
                min: shown(comfort.minTemperature),
                max: shown(comfort.maxTemperature),
              ),
              format: (value) => value.toStringAsFixed(1),
            ),
          ),
          const SizedBox(width: 24),
          Expanded(
            child: ReadingMeter(
              label: 'Humidity',
              value: data?.humidityPercent,
              unit: '%',
              color: colors.humidity,
              scale: (min: 0, max: 100),
              comfort: (min: comfort.minHumidity, max: comfort.maxHumidity),
              format: (value) => value.toStringAsFixed(0),
            ),
          ),
        ],
      ),
    );
  }
}

/// The pump: what it does now, what comes next, and one button.
class WateringPanel extends StatelessWidget {
  const WateringPanel({super.key});

  static const _quickRun = Duration(seconds: 30);

  @override
  Widget build(BuildContext context) {
    final greenhouse = context.watch<GreenhouseController>();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final status = PumpStatus.of(greenhouse);
    return Panel(
      color: status.running
          ? scheme.primaryContainer
          : scheme.surfaceContainerLowest,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(status.title, style: theme.textTheme.titleMedium),
          const SizedBox(height: 2),
          if (status.countdown case final countdown?)
            Text(
              describeCountdown(countdown),
              style: theme.textTheme.displayMedium?.copyWith(
                fontSize: 40,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          const SizedBox(height: 4),
          Text(
            status.detail,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: status.running
                  ? scheme.onPrimaryContainer
                  : scheme.onSurfaceVariant,
            ),
          ),
          if (status.progress case final progress?) ...[
            const SizedBox(height: 14),
            // Screen readers already get the countdown above.
            ExcludeSemantics(
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 6,
                borderRadius: BorderRadius.circular(3),
                backgroundColor: status.running
                    ? scheme.surfaceContainerLowest
                    : scheme.surfaceContainerHighest,
              ),
            ),
          ],
          const SizedBox(height: 18),
          if (status.running)
            FilledButton.icon(
              onPressed: greenhouse.canControl
                  ? () => runCommand(context, greenhouse.stopWatering)
                  : null,
              icon: const Icon(Icons.stop_rounded),
              label: const Text('Stop watering'),
            )
          else
            FilledButton.icon(
              onPressed: greenhouse.canControl
                  ? () => runCommand(
                      context,
                      () => greenhouse.waterNow(_quickRun),
                    )
                  : null,
              icon: const Icon(Icons.water_drop),
              label: Text('Water for ${describeDuration(_quickRun)}'),
            ),
        ],
      ),
    );
  }
}

class _LastDay extends StatelessWidget {
  const _LastDay();

  @override
  Widget build(BuildContext context) {
    final greenhouse = context.watch<GreenhouseController>();
    final settings = context.watch<SettingsController>();
    final samples = greenhouse.samplesFor(const Duration(hours: 24));
    if (samples.length < 2) return const SizedBox.shrink();
    final comfort = settings.comfort;
    final values = [
      for (final sample in samples)
        settings.displayTemperature(sample.temperature),
    ];
    final low = values.reduce(math.min).toStringAsFixed(1);
    final high = values.reduce(math.max).toStringAsFixed(1);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Temperature, last 24 hours'),
        Panel(
          padding: const EdgeInsets.fromLTRB(20, 16, 8, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Between $low and $high ${settings.temperatureUnit}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              ClimateChart(
                name: 'Temperature',
                height: 170,
                points: [
                  for (var i = 0; i < samples.length; i++)
                    (time: samples[i].time, value: values[i]),
                ],
                color: GreenhouseColors.of(context).temperature,
                unit: settings.temperatureUnit,
                comfort: (
                  min: settings.displayTemperature(comfort.minTemperature),
                  max: settings.displayTemperature(comfort.maxTemperature),
                ),
                maxGap: const Duration(minutes: 30),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Recent extends StatelessWidget {
  const _Recent();

  static const _shown = 4;

  @override
  Widget build(BuildContext context) {
    final activity = context.select<GreenhouseController, List<ActivityEntry>>(
      (greenhouse) => greenhouse.activity,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          'Recent activity',
          trailing: activity.isEmpty
              ? null
              : TextButton(
                  onPressed: () => HistoryScreen.open(context),
                  child: const Text('See all'),
                ),
        ),
        Panel(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: activity.isEmpty
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                  child: Text(
                    'Waterings and climate alerts will be listed here.',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                )
              : Column(
                  children: [
                    for (final entry in activity.take(_shown))
                      ActivityTile(entry, showDay: true),
                  ],
                ),
        ),
      ],
    );
  }
}

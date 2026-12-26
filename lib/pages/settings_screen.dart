import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/notification_service.dart';
import '../state/greenhouse_controller.dart';
import '../state/settings_controller.dart';
import '../theme/app_theme.dart';
import '../widget/common.dart';
import '../widget/describe.dart';
import 'connection_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  static const _version = '1.0.0';

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    final greenhouse = context.watch<GreenhouseController>();
    final colors = GreenhouseColors.of(context);
    final comfort = settings.comfort;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: PageBody(
        children: [
          Panel(
            padding: EdgeInsets.zero,
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 20,
                vertical: 6,
              ),
              leading: const Icon(Icons.developer_board),
              title: const Text('Connection'),
              subtitle: Text(
                greenhouse.isConnected
                    ? greenhouse.isDemo
                          ? greenhouse.linkLabel
                          : '${greenhouse.linkLabel} over '
                                '${describeLink(greenhouse.linkKind!)}'
                    : 'Not connected',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => ConnectionScreen.open(context),
            ),
          ),
          const SectionTitle('Comfort range'),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _RangeRow(
                  label: 'Temperature',
                  color: colors.temperature,
                  limits: (min: 0, max: 50),
                  minimumGap: 2,
                  values: RangeValues(
                    comfort.minTemperature,
                    comfort.maxTemperature,
                  ),
                  describe: (value) =>
                      settings.formatTemperature(value, decimals: 0),
                  onChanged: (values) => settings.comfort = comfort.copyWith(
                    minTemperature: values.start,
                    maxTemperature: values.end,
                  ),
                ),
                const SizedBox(height: 12),
                _RangeRow(
                  label: 'Humidity',
                  color: colors.humidity,
                  limits: (min: 0, max: 100),
                  minimumGap: 10,
                  values: RangeValues(comfort.minHumidity, comfort.maxHumidity),
                  describe: (value) => '${value.round()}%',
                  onChanged: (values) => settings.comfort = comfort.copyWith(
                    minHumidity: values.start,
                    maxHumidity: values.end,
                  ),
                ),
                if (NotificationService.isSupported) ...[
                  const Divider(height: 32),
                  const _NotificationSwitch(),
                ],
              ],
            ),
          ),
          const SectionTitle('Display'),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Choice<ThemeMode>(
                  label: 'Theme',
                  value: settings.themeMode,
                  options: const {
                    ThemeMode.system: 'System',
                    ThemeMode.light: 'Light',
                    ThemeMode.dark: 'Dark',
                  },
                  onChanged: (value) => settings.themeMode = value,
                ),
                const SizedBox(height: 20),
                _Choice<bool>(
                  label: 'Temperature unit',
                  value: settings.fahrenheit,
                  options: const {false: 'Celsius', true: 'Fahrenheit'},
                  onChanged: (value) => settings.fahrenheit = value,
                ),
              ],
            ),
          ),
          const SectionTitle('Data and app'),
          Panel(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              children: [
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                  leading: const Icon(Icons.delete_outline),
                  title: const Text('Clear history'),
                  subtitle: Text(
                    greenhouse.isDemo
                        ? 'Demo readings only'
                        : 'Readings, waterings and alerts on this device',
                  ),
                  onTap: () => _confirmClear(context),
                ),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                  leading: const Icon(Icons.info_outline),
                  title: const Text('About and licences'),
                  subtitle: const Text('Version $_version'),
                  onTap: () => showLicensePage(
                    context: context,
                    applicationName: 'MPNAG Greenhouse',
                    applicationVersion: _version,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static Future<void> _confirmClear(BuildContext context) async {
    final greenhouse = context.read<GreenhouseController>();
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear history?'),
        content: const Text(
          'All recorded readings, waterings and alerts are removed. '
          'This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep it'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Clear history'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await greenhouse.clearHistory();
    messenger.showSnackBar(const SnackBar(content: Text('History cleared.')));
  }
}

class _NotificationSwitch extends StatelessWidget {
  const _NotificationSwitch();

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: const Text('Notify me outside this range'),
      subtitle: const Text(
        'While the app is connected to your greenhouse. The demo does not '
        'send notifications.',
      ),
      value: settings.notifications,
      onChanged: (wanted) async {
        if (!wanted) {
          settings.notifications = false;
          return;
        }
        final messenger = ScaffoldMessenger.of(context);
        final granted = await context
            .read<NotificationService>()
            .requestPermission();
        settings.notifications = granted;
        if (!granted) {
          messenger.showSnackBar(
            const SnackBar(
              content: Text(
                'Notifications are blocked. Allow them for this app in the '
                'system settings.',
              ),
            ),
          );
        }
      },
    );
  }
}

class _RangeRow extends StatelessWidget {
  const _RangeRow({
    required this.label,
    required this.color,
    required this.limits,
    required this.minimumGap,
    required this.values,
    required this.describe,
    required this.onChanged,
  });

  final String label;
  final Color color;
  final ({double min, double max}) limits;
  final double minimumGap;
  final RangeValues values;
  final String Function(double value) describe;
  final ValueChanged<RangeValues> onChanged;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      children: [
        Row(
          children: [
            Expanded(child: Text(label, style: text.titleMedium)),
            Text(
              '${describe(values.start)} to ${describe(values.end)}',
              style: text.titleMedium,
            ),
          ],
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            activeTrackColor: color,
            thumbColor: color,
            overlayColor: color.withValues(alpha: 0.12),
          ),
          child: RangeSlider(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
            values: RangeValues(
              values.start.clamp(limits.min, limits.max),
              values.end.clamp(limits.min, limits.max),
            ),
            min: limits.min,
            max: limits.max,
            divisions: (limits.max - limits.min).round(),
            semanticFormatterCallback: describe,
            onChanged: (next) {
              if (next.end - next.start >= minimumGap) onChanged(next);
            },
          ),
        ),
      ],
    );
  }
}

class _Choice<T extends Object> extends StatelessWidget {
  const _Choice({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String label;
  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(label, style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 10),
      SegmentedButton<T>(
        showSelectedIcon: false,
        segments: [
          for (final MapEntry(:key, :value) in options.entries)
            ButtonSegment(value: key, label: Text(value)),
        ],
        selected: {value},
        onSelectionChanged: (selection) => onChanged(selection.first),
      ),
    ],
  );
}

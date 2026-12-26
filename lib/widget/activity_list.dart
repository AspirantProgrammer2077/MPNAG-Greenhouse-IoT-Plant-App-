import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/activity.dart';
import '../state/settings_controller.dart';
import '../theme/app_theme.dart';
import 'describe.dart';

/// Waterings and alerts as rows inside a panel.
class ActivityTile extends StatelessWidget {
  const ActivityTile(this.entry, {super.key, this.showDay = false});

  final ActivityEntry entry;

  /// Adds the weekday when the row is not under a date heading.
  final bool showDay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = GreenhouseColors.of(context);
    final settings = context.watch<SettingsController>();
    final (icon, color, title, detail) = switch (entry) {
      final WateringEvent event => (
        Icons.water_drop_outlined,
        colors.watering,
        'Watered for ${describeDuration(event.duration)}',
        event.trigger == WateringTrigger.manual
            ? 'Started by hand'
            : 'On schedule',
      ),
      final ClimateAlert alert => (
        alert.isTemperature ? Icons.thermostat_outlined : Icons.grain_outlined,
        colors.warning,
        alertTitle(alert.kind),
        alertValue(alert, settings),
      ),
    };
    final now = DateTime.now();
    final today = DateUtils.isSameDay(entry.time, now);
    final time = DateFormat.jm().format(entry.time);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 20),
      child: Row(
        children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.titleMedium),
                Text(
                  detail,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            showDay && !today
                ? '${DateFormat.E().format(entry.time)} $time'
                : time,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/activity.dart';
import '../state/greenhouse_controller.dart';
import '../widget/activity_list.dart';
import '../widget/common.dart';

enum _Filter { all, waterings, alerts }

/// Every watering and alert on record, grouped by day.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const HistoryScreen()));

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  var _filter = _Filter.all;

  Future<void> _copyCsv() async {
    final messenger = ScaffoldMessenger.of(context);
    final csv = context.read<GreenhouseController>().exportCsv();
    await Clipboard.setData(ClipboardData(text: csv));
    final rows = '\n'.allMatches(csv).length - 1;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Copied $rows rows. Paste them into a spreadsheet.'),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final activity = context.select<GreenhouseController, List<ActivityEntry>>(
      (greenhouse) => greenhouse.activity,
    );
    final theme = Theme.of(context);
    final entries = [
      for (final entry in activity)
        if (_filter == _Filter.all ||
            (_filter == _Filter.waterings) == (entry is WateringEvent))
          entry,
    ];
    final days = <DateTime, List<ActivityEntry>>{};
    for (final entry in entries) {
      (days[DateUtils.dateOnly(entry.time)] ??= []).add(entry);
    }
    final dates = days.keys.toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Activity'),
        actions: [
          TextButton.icon(
            onPressed: activity.isEmpty ? null : _copyCsv,
            icon: const Icon(Icons.copy_outlined, size: 20),
            label: const Text('Copy as CSV'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: kColumnWidth),
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
              itemCount: dates.isEmpty ? 2 : dates.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return SegmentedButton<_Filter>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: _Filter.all, label: Text('All')),
                      ButtonSegment(
                        value: _Filter.waterings,
                        label: Text('Waterings'),
                      ),
                      ButtonSegment(
                        value: _Filter.alerts,
                        label: Text('Alerts'),
                      ),
                    ],
                    selected: {_filter},
                    onSelectionChanged: (value) =>
                        setState(() => _filter = value.first),
                  );
                }
                if (dates.isEmpty) {
                  return EmptyState(
                    icon: Icons.event_note_outlined,
                    title: _filter == _Filter.alerts
                        ? 'No alerts'
                        : 'Nothing recorded yet',
                    message: _filter == _Filter.alerts
                        ? 'The climate has stayed within your comfort range.'
                        : 'Entries appear after the first watering.',
                  );
                }
                final date = dates[index - 1];
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 24, bottom: 8),
                      child: Text(
                        _dayName(date),
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    Panel(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Column(
                        children: [
                          for (final entry in days[date]!) ActivityTile(entry),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  static String _dayName(DateTime date) {
    final today = DateUtils.dateOnly(DateTime.now());
    if (date == today) return 'Today';
    if (date == DateTime(today.year, today.month, today.day - 1)) {
      return 'Yesterday';
    }
    return DateFormat('EEEE d MMMM').format(date);
  }
}

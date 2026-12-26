import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/activity.dart';

class SavedHistory {
  const SavedHistory({
    this.samples = const [],
    this.waterings = const [],
    this.alerts = const [],
  });

  final List<ClimateSample> samples;
  final List<WateringEvent> waterings;
  final List<ClimateAlert> alerts;
}

/// Keeps the greenhouse history on this device between launches.
class HistoryStore {
  static const _key = 'greenhouse_history_v1';

  Future<SavedHistory> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null) return const SavedHistory();
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      return SavedHistory(
        samples: _list(json['samples'], ClimateSample.tryFromJson),
        waterings: _list(json['waterings'], WateringEvent.tryFromJson),
        alerts: _list(json['alerts'], ClimateAlert.tryFromJson),
      );
    } catch (_) {
      // Damaged history should cost the history, not the app.
      return const SavedHistory();
    }
  }

  Future<void> save(SavedHistory history) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key,
      jsonEncode({
        'samples': [for (final sample in history.samples) sample.toJson()],
        'waterings': [for (final event in history.waterings) event.toJson()],
        'alerts': [for (final alert in history.alerts) alert.toJson()],
      }),
    );
  }

  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }

  static List<T> _list<T>(Object? json, T? Function(Object?) parse) => [
    if (json is List)
      for (final item in json)
        if (parse(item) case final T value) value,
  ];
}

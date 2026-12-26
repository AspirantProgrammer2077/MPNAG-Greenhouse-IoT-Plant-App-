import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/activity.dart';
import '../models/sensor_data.dart';
import '../services/alert_monitor.dart';
import '../services/device_link.dart';
import '../services/greenhouse_simulator.dart';
import '../services/history_store.dart';

enum ConnectionPhase { offline, connecting, live, interrupted }

/// A watering started from the app. The app is responsible for ending it.
class ManualRun {
  const ManualRun({
    required this.startedAt,
    required this.length,
    required this.resumeSchedule,
  });

  final DateTime startedAt;
  final Duration length;

  /// Whether the schedule was active before, and should be again.
  final bool resumeSchedule;

  Duration remaining(DateTime now) {
    final left = length - now.difference(startedAt);
    return left.isNegative ? Duration.zero : left;
  }
}

/// Single source of truth for the greenhouse: connection, readings, history,
/// alerts and pump commands.
class GreenhouseController extends ChangeNotifier {
  GreenhouseController({
    required HistoryStore store,
    required ComfortRange Function() comfort,
    void Function(ClimateAlert alert)? onAlert,
    DateTime Function() now = DateTime.now,
  }) : _store = store,
       _comfort = comfort,
       _onAlert = onAlert,
       _now = now;

  static const sampleEvery = Duration(minutes: 5);
  static const keepSamplesFor = Duration(days: 7);
  static const _liveReadings = 300;
  static const _keepEntries = 300;
  static const _confirmWithin = Duration(seconds: 6);

  final HistoryStore _store;
  final ComfortRange Function() _comfort;
  final void Function(ClimateAlert alert)? _onAlert;
  final DateTime Function() _now;
  final _monitor = AlertMonitor();

  DeviceLink? _link;
  StreamSubscription<LinkEvent>? _subscription;
  ConnectionPhase _phase = ConnectionPhase.offline;
  LinkException? _problem;
  SensorData? _latest;

  final _live = <SensorData>[];
  var _samples = <ClimateSample>[];
  var _waterings = <WateringEvent>[];
  var _alerts = <ClimateAlert>[];
  List<ActivityEntry>? _activity;

  DateTime? _pumpStartedAt;
  bool _pumpStartedByHand = false;
  ManualRun? _run;
  Timer? _runTimer;
  bool _stopPending = false;
  bool _stopping = false;

  /// Remembers, across a lost command, whether to restore the schedule.
  bool? _resumeAfterStop;

  DateTime? _bucketStart;
  double _bucketTemperature = 0;
  double _bucketHumidity = 0;
  int _bucketCount = 0;

  ConnectionPhase get phase => _phase;

  /// Why the last connection failed or ended, if it did.
  LinkException? get problem => _problem;
  LinkKind? get linkKind => _link?.kind;
  String get linkLabel => _link?.label ?? '';
  bool get isDemo => _link?.kind == LinkKind.demo;
  bool get isConnected =>
      _phase == ConnectionPhase.live || _phase == ConnectionPhase.interrupted;

  /// Commands only make sense while the device answers.
  bool get canControl => _phase == ConnectionPhase.live && _latest != null;

  SensorData? get latest => _latest;
  List<SensorData> get live => List.unmodifiable(_live);
  ManualRun? get manualRun => _run;

  /// True when a stop command was lost and is being retried.
  bool get stopPending => _stopPending;

  /// Waterings and alerts together, newest first.
  List<ActivityEntry> get activity =>
      _activity ??= [..._waterings, ..._alerts]
        ..sort((a, b) => b.time.compareTo(a.time));

  /// Stored samples since [span] ago, plus the bucket still being filled.
  List<ClimateSample> samplesFor(Duration span) {
    final from = _now().subtract(span);
    return [
      for (final sample in _samples)
        if (!sample.time.isBefore(from)) sample,
      ?_openBucket(),
    ];
  }

  /// Pump time for each of the last [days] days, oldest first.
  List<({DateTime day, Duration pumpTime, int runs})> pumpTimePerDay(int days) {
    final now = _now();
    return [
      for (var ago = days - 1; ago >= 0; ago--)
        () {
          final day = DateTime(now.year, now.month, now.day - ago);
          final next = DateTime(day.year, day.month, day.day + 1);
          var total = Duration.zero;
          var runs = 0;
          for (final event in _waterings) {
            if (!event.time.isBefore(day) && event.time.isBefore(next)) {
              total += event.duration;
              runs++;
            }
          }
          return (day: day, pumpTime: total, runs: runs);
        }(),
    ];
  }

  // Connection

  /// Switches to [link]. Returns whether it connected; see [problem] if not.
  Future<bool> connect(DeviceLink link) async {
    if (_run != null) await _tryStop();
    await _teardown();
    _link = link;
    _phase = ConnectionPhase.connecting;
    _problem = null;
    notifyListeners();

    if (link.kind == LinkKind.demo) {
      _samples = [...GreenhouseSimulator.sampleHistory(_now(), sampleEvery)];
      _waterings = [...GreenhouseSimulator.wateringHistory(_now())];
      _alerts = [];
    } else {
      final saved = await _store.load();
      if (_link != link) return false;
      _samples = [...saved.samples];
      _waterings = [...saved.waterings];
      _alerts = [...saved.alerts];
      _prune();
    }
    _activity = null;

    _subscription = link.events.listen(_onEvent);
    try {
      await link.open();
    } on LinkException catch (error) {
      if (_link == link) await _fail(error);
      return false;
    }
    if (_link != link) return false;
    if (_phase == ConnectionPhase.connecting) {
      _phase = ConnectionPhase.live;
      notifyListeners();
    }
    return true;
  }

  Future<void> disconnect() async {
    if (_run != null) await _tryStop();
    final wasDemo = isDemo;
    await _teardown();
    _problem = null;
    notifyListeners();
    // Demo records must not be mistaken for the real greenhouse.
    if (wasDemo) await loadHistory();
  }

  Future<void> _fail(LinkException reason) async {
    await _teardown();
    _problem = reason;
    notifyListeners();
  }

  /// Closes the link and clears everything that described the live device.
  /// Stored history stays, so past charts remain readable while offline.
  Future<void> _teardown() async {
    final link = _link;
    final wasRecording = link != null && link.kind != LinkKind.demo;
    _closeBucket();
    final saving = wasRecording && _bucketDirty ? _save() : null;
    _link = null;
    _phase = ConnectionPhase.offline;
    _latest = null;
    _live.clear();
    _pumpStartedAt = null;
    _run = null;
    _runTimer?.cancel();
    _stopPending = false;
    _resumeAfterStop = null;
    _monitor.reset();
    unawaited(_subscription?.cancel());
    _subscription = null;
    await link?.close();
    await saving;
  }

  void _onEvent(LinkEvent event) {
    switch (event) {
      case LinkReading(:final data):
        _onReading(data);
      case LinkInterrupted():
        _phase = ConnectionPhase.interrupted;
        notifyListeners();
      case LinkClosed(:final reason):
        unawaited(_fail(reason));
    }
  }

  void _onReading(SensorData data) {
    final previous = _latest;
    _latest = data;
    _phase = ConnectionPhase.live;
    _trackPump(previous, data);
    _live.add(data);
    if (_live.length > _liveReadings) _live.removeAt(0);
    _addToBucket(data);
    for (final alert in _monitor.check(data, _comfort())) {
      _alerts.add(alert);
      _changed();
      _onAlert?.call(alert);
    }
    if (_stopPending) unawaited(_tryStop());
    notifyListeners();
  }

  // Pump

  /// Runs the pump for [length], then returns to the previous mode.
  Future<void> waterNow(Duration length) async {
    final link = _requireLink();
    final resume = _shouldResume;
    // Set before sending, so the reading that follows counts as manual.
    final run = ManualRun(
      startedAt: _now(),
      length: length,
      resumeSchedule: resume,
    );
    final previous = _run;
    _run = run;
    try {
      await link.send(DeviceCommand.pumpOn);
    } on LinkException {
      _run = previous;
      // The device may have acted even though its answer was lost.
      _stopPending = true;
      _resumeAfterStop = resume;
      notifyListeners();
      rethrow;
    }
    if (_run != run) return;
    _runTimer?.cancel();
    _runTimer = Timer(length, () => unawaited(_tryStop()));
    notifyListeners();
  }

  /// Stops the pump now. Throws [LinkException] if the device did not answer;
  /// in that case the stop is retried as soon as contact is back.
  Future<void> stopWatering() async {
    final link = _requireLink();
    final resume = _shouldResume;
    _runTimer?.cancel();
    _stopping = true;
    try {
      await link.send(DeviceCommand.pumpOff);
      if (resume) await link.send(DeviceCommand.resumeSchedule);
      _run = null;
      _stopPending = false;
      _resumeAfterStop = null;
    } on LinkException {
      _stopPending = true;
      _resumeAfterStop = resume;
      rethrow;
    } finally {
      _stopping = false;
      notifyListeners();
    }
  }

  bool get _shouldResume =>
      _run?.resumeSchedule ??
      _resumeAfterStop ??
      !(_latest?.manualMode ?? false);

  Future<void> _tryStop() async {
    if (_stopping || _link == null) return;
    try {
      await stopWatering();
    } on LinkException {
      // stopPending is set; the next reading triggers another attempt.
    }
  }

  Future<void> pauseSchedule() => _requireLink().send(DeviceCommand.pumpOff);

  Future<void> resumeSchedule() =>
      _requireLink().send(DeviceCommand.resumeSchedule);

  /// Sends [schedule] and waits for the device to report it back.
  ///
  /// Returns the schedule the device actually uses, which can differ if the
  /// firmware limits the values.
  Future<WateringSchedule?> applySchedule(WateringSchedule schedule) async {
    final link = _requireLink();
    await link.send(schedule.toCommand());
    final deadline = _now().add(_confirmWithin);
    while (_link == link && reportedSchedule != schedule) {
      if (!_now().isBefore(deadline)) break;
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    return reportedSchedule;
  }

  WateringSchedule? get reportedSchedule => switch (_latest) {
    final data? => WateringSchedule(
      intervalSeconds: data.intervalSeconds,
      durationSeconds: data.durationSeconds,
    ),
    null => null,
  };

  /// Android can freeze the app in the background, and a frozen app cannot
  /// switch the pump off. So a manual watering ends when the app is hidden.
  Future<void> onAppHidden() async {
    if (_link == null || isDemo) return;
    if (_run != null) await _tryStop();
    await _save();
  }

  DeviceLink _requireLink() {
    final link = _link;
    if (link == null || !isConnected) {
      throw const LinkException('No greenhouse is connected.');
    }
    return link;
  }

  void _trackPump(SensorData? previous, SensorData data) {
    if (data.relayActive && _pumpStartedAt == null) {
      _pumpStartedAt = data.timestamp;
      _pumpStartedByHand = _run != null || data.manualMode;
    } else if (!data.relayActive && _pumpStartedAt != null) {
      final startedAt = _pumpStartedAt!;
      _pumpStartedAt = null;
      _waterings.add(
        WateringEvent(
          time: startedAt,
          duration: data.timestamp.difference(startedAt),
          trigger: _pumpStartedByHand
              ? WateringTrigger.manual
              : WateringTrigger.schedule,
        ),
      );
      _changed();
    }
  }

  // History

  bool _bucketDirty = false;

  void _addToBucket(SensorData data) {
    final temperature = data.temperatureCelsius;
    final humidity = data.humidityPercent;
    if (temperature == null || humidity == null) return;
    final size = sampleEvery.inMilliseconds;
    final start = DateTime.fromMillisecondsSinceEpoch(
      data.timestamp.millisecondsSinceEpoch ~/ size * size,
    );
    if (_bucketStart != start) {
      _closeBucket();
      _bucketStart = start;
      if (_bucketDirty) {
        _prune();
        _changed();
      }
    }
    _bucketTemperature += temperature;
    _bucketHumidity += humidity;
    _bucketCount++;
  }

  ClimateSample? _openBucket() => _bucketCount == 0
      ? null
      : ClimateSample(
          time: _bucketStart!,
          temperature: _bucketTemperature / _bucketCount,
          humidity: _bucketHumidity / _bucketCount,
        );

  void _closeBucket() {
    if (_openBucket() case final sample?) {
      _samples.add(sample);
      _bucketDirty = true;
    }
    _bucketStart = null;
    _bucketTemperature = 0;
    _bucketHumidity = 0;
    _bucketCount = 0;
  }

  void _prune() {
    final from = _now().subtract(keepSamplesFor);
    _samples.removeWhere((sample) => sample.time.isBefore(from));
  }

  void _changed() {
    if (_waterings.length > _keepEntries) _waterings.removeAt(0);
    if (_alerts.length > _keepEntries) _alerts.removeAt(0);
    _activity = null;
    if (_link != null && !isDemo) unawaited(_save());
  }

  Future<void> _save() async {
    _bucketDirty = false;
    await _store.save(
      SavedHistory(samples: _samples, waterings: _waterings, alerts: _alerts),
    );
  }

  /// Shows stored history when the app opens without a connection.
  Future<void> loadHistory() async {
    if (_link != null) return;
    final saved = await _store.load();
    if (_link != null) return;
    _samples = [...saved.samples];
    _waterings = [...saved.waterings];
    _alerts = [...saved.alerts];
    _prune();
    _activity = null;
    notifyListeners();
  }

  Future<void> clearHistory() async {
    _samples = [];
    _waterings = [];
    _alerts = [];
    _activity = null;
    if (!isDemo) await _store.clear();
    notifyListeners();
  }

  /// Everything on record, as a spreadsheet-friendly table.
  String exportCsv() {
    final rows = StringBuffer('time,type,temperature_c,humidity_pct,seconds\n');
    final entries = <(DateTime, String)>[
      for (final sample in samplesFor(keepSamplesFor))
        (
          sample.time,
          'climate,${sample.temperature.toStringAsFixed(1)},'
              '${sample.humidity.toStringAsFixed(1)},',
        ),
      for (final event in _waterings)
        (
          event.time,
          'watering_${event.trigger.name},,,${event.duration.inSeconds}',
        ),
      for (final alert in _alerts)
        (
          alert.time,
          alert.isTemperature
              ? 'alert_${alert.kind.name},${alert.value.toStringAsFixed(1)},,'
              : 'alert_${alert.kind.name},,${alert.value.toStringAsFixed(1)},',
        ),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    for (final (time, row) in entries) {
      rows.writeln('${time.toIso8601String()},$row');
    }
    return rows.toString();
  }

  @override
  void dispose() {
    _runTimer?.cancel();
    unawaited(_subscription?.cancel());
    unawaited(_link?.close());
    super.dispose();
  }
}

import 'dart:math' as math;

import '../models/activity.dart';
import '../models/sensor_data.dart';

/// A software stand-in for the ESP32, its DHT11 and the pump relay.
///
/// It speaks the same commands and reports the same fields as the firmware.
/// The in-app demo and `tool/mock_esp32.dart` both run on it.
class GreenhouseSimulator {
  GreenhouseSimulator({
    required DateTime now,
    int intervalSeconds = 4 * 3600,
    int durationSeconds = 30,
    int firstWateringIn = 45,
    int seed = 7,
  }) : _now = now,
       _interval = intervalSeconds,
       _duration = durationSeconds,
       _remain = firstWateringIn.toDouble(),
       _random = math.Random(seed) {
    _temperature = climateAt(now).temperature;
    _humidity = climateAt(now).humidity;
  }

  final math.Random _random;
  DateTime _now;
  int _interval;
  int _duration;
  double _remain;
  bool _pumpOn = false;
  bool _manual = false;
  double _drift = 0;
  late double _temperature;
  late double _humidity;

  /// Climate without any watering: warmest mid-afternoon, coolest before dawn,
  /// with humidity moving the opposite way. Days differ slightly.
  static ClimateSample climateAt(DateTime time) {
    final hour = time.hour + time.minute / 60 + time.second / 3600;
    final day = time.difference(DateTime(2024)).inHours / 24;
    final weather = math.sin(day * 1.7) * 1.1 + math.sin(day * 0.6 + 1) * 0.9;
    final temperature =
        26 + weather + 4.4 * math.sin((hour - 9) / 24 * 2 * math.pi);
    final humidity = 76 - (temperature - 24) * 3.2 + 2 * math.sin(day * 2.3);
    return ClimateSample(
      time: time,
      temperature: temperature,
      humidity: humidity.clamp(30, 95).toDouble(),
    );
  }

  SensorData get current => SensorData(
    temperatureCelsius: _round(_temperature + _drift),
    humidityPercent: _round(_humidity - _drift * 2),
    relayActive: _pumpOn,
    remainSeconds: _manual ? 0 : _remain.ceil(),
    intervalSeconds: _interval,
    durationSeconds: _duration,
    manualMode: _manual,
    timestamp: _now,
  );

  /// Moves the simulation forward to [now].
  SensorData advanceTo(DateTime now) {
    final seconds = now.difference(_now).inMilliseconds / 1000;
    _now = now;
    if (seconds <= 0) return current;

    if (!_manual) {
      _remain -= seconds;
      if (_remain <= 0) {
        _pumpOn = !_pumpOn;
        _remain = (_pumpOn ? _duration : _interval).toDouble();
      }
    }

    // Watering cools the air a little and raises humidity; both then settle
    // back toward the climate outside over roughly ten minutes.
    final outside = climateAt(now);
    final settle = 1 - math.exp(-seconds / 600);
    _temperature += (outside.temperature - _temperature) * settle;
    _humidity += (outside.humidity - _humidity) * settle;
    if (_pumpOn) {
      _temperature -= 0.03 * seconds;
      _humidity = math.min(98, _humidity + 0.35 * seconds);
    }
    _drift = _drift * 0.9 + (_random.nextDouble() - 0.5) * 0.12;
    return current;
  }

  /// Applies a protocol command. Returns false when it is not understood.
  bool handle(String command) {
    switch (command.trim()) {
      case 'RELAY:1':
        _manual = true;
        _pumpOn = true;
      case 'RELAY:0':
        _manual = true;
        _pumpOn = false;
      case 'AUTO':
        _manual = false;
        _pumpOn = false;
        _remain = _interval.toDouble();
      default:
        final match = RegExp(r'^SCHED:(\d+),(\d+)$').firstMatch(command.trim());
        if (match == null) return false;
        final interval = int.parse(match[1]!);
        final duration = int.parse(match[2]!);
        if (interval == 0 || duration == 0) return false;
        _interval = interval;
        _duration = duration;
        if (!_manual) {
          _remain = (_pumpOn ? duration : interval).toDouble();
        }
    }
    return true;
  }

  /// A week of plausible history, so the demo opens with real-looking charts.
  static List<ClimateSample> sampleHistory(DateTime now, Duration bucket) {
    final random = math.Random(11);
    final samples = <ClimateSample>[];
    var time = now.subtract(const Duration(days: 7));
    while (time.isBefore(now)) {
      final base = climateAt(time);
      samples.add(
        ClimateSample(
          time: time,
          temperature: base.temperature + (random.nextDouble() - 0.5) * 0.5,
          humidity: base.humidity + (random.nextDouble() - 0.5) * 1.8,
        ),
      );
      time = time.add(bucket);
    }
    return samples;
  }

  /// Waterings matching [sampleHistory]: every four hours, plus a few by hand.
  static List<WateringEvent> wateringHistory(DateTime now) {
    final random = math.Random(5);
    final events = <WateringEvent>[];
    var time = now.subtract(const Duration(days: 6, hours: 23));
    while (time.isBefore(now.subtract(const Duration(hours: 1)))) {
      events.add(
        WateringEvent(
          time: time,
          duration: const Duration(seconds: 30),
          trigger: WateringTrigger.schedule,
        ),
      );
      if (random.nextDouble() < 0.16) {
        events.add(
          WateringEvent(
            time: time.add(Duration(minutes: 50 + random.nextInt(90))),
            duration: Duration(seconds: 15 * (1 + random.nextInt(4))),
            trigger: WateringTrigger.manual,
          ),
        );
      }
      time = time.add(const Duration(hours: 4));
    }
    return events
        .where((event) => event.time.isBefore(now))
        .toList(growable: false);
  }

  static double _round(double value) => (value * 10).roundToDouble() / 10;
}

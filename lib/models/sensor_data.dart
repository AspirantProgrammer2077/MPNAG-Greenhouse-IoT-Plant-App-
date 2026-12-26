import 'dart:convert';

/// One reading from the controller: DHT11 climate plus relay and timer state.
///
/// Climate values are nullable because a DHT11 regularly drops a read. A
/// missing value must never be shown (or alerted on) as 0 °C.
class SensorData {
  const SensorData({
    required this.temperatureCelsius,
    required this.humidityPercent,
    required this.relayActive,
    required this.remainSeconds,
    required this.intervalSeconds,
    required this.durationSeconds,
    required this.manualMode,
    required this.timestamp,
  });

  final double? temperatureCelsius;
  final double? humidityPercent;

  /// True while the relay is closed and the pump is running.
  final bool relayActive;

  /// Seconds until the next scheduled change (pump on, or pump off).
  final int remainSeconds;
  final int intervalSeconds;
  final int durationSeconds;

  /// True while the app overrides the schedule.
  final bool manualMode;
  final DateTime timestamp;

  /// True when the controller answers but the climate sensor does not.
  bool get sensorFault => temperatureCelsius == null || humidityPercent == null;

  /// Parses either wire format, or returns null when [line] is not a reading.
  ///
  /// The controller also prints boot messages on the same channel, so anything
  /// unrecognised is ignored instead of becoming a reading full of zeros.
  static SensorData? tryParse(String line, {DateTime? now}) {
    final text = line.trim();
    if (text.isEmpty) return null;
    if (text.startsWith('{')) {
      try {
        final decoded = jsonDecode(text);
        return decoded is Map<String, dynamic>
            ? SensorData.tryFromMap(decoded, now: now)
            : null;
      } on FormatException {
        return null;
      }
    }
    return _tryFromSerial(text, now: now);
  }

  /// `T:28.5,H:61.0,R:0,REMAIN:45,INTERVAL:60,DURATION:30`
  static SensorData? _tryFromSerial(String text, {DateTime? now}) {
    final fields = <String, String>{};
    for (final part in text.split(',')) {
      final colon = part.indexOf(':');
      if (colon > 0) {
        fields[part.substring(0, colon).trim()] = part
            .substring(colon + 1)
            .trim();
      }
    }
    if (!fields.containsKey('R') ||
        !(fields.containsKey('T') || fields.containsKey('H'))) {
      return null;
    }
    return SensorData(
      temperatureCelsius: _finite(fields['T']),
      humidityPercent: _finite(fields['H']),
      relayActive: fields['R'] == '1',
      remainSeconds: _seconds(fields['REMAIN'], 0),
      intervalSeconds: _seconds(fields['INTERVAL'], 60),
      durationSeconds: _seconds(fields['DURATION'], 30),
      manualMode: fields['MANUAL'] == '1',
      timestamp: now ?? DateTime.now(),
    );
  }

  /// `{"temperature":28.5,"humidity":61.0,"pump":0,"remainSeconds":45,
  ///   "intervalSeconds":60,"durationSeconds":30,"manualMode":0}`
  static SensorData? tryFromMap(Map<String, dynamic> map, {DateTime? now}) {
    if (!map.containsKey('pump') ||
        !(map.containsKey('temperature') || map.containsKey('humidity'))) {
      return null;
    }
    return SensorData(
      temperatureCelsius: _finite(map['temperature']),
      humidityPercent: _finite(map['humidity']),
      relayActive: _flag(map['pump']),
      remainSeconds: _seconds(map['remainSeconds'], 0),
      intervalSeconds: _seconds(map['intervalSeconds'], 60),
      durationSeconds: _seconds(map['durationSeconds'], 30),
      manualMode: _flag(map['manualMode']),
      timestamp: now ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() => {
    'temperature': temperatureCelsius,
    'humidity': humidityPercent,
    'pump': relayActive ? 1 : 0,
    'remainSeconds': remainSeconds,
    'intervalSeconds': intervalSeconds,
    'durationSeconds': durationSeconds,
    'manualMode': manualMode ? 1 : 0,
  };

  static double? _finite(Object? raw) {
    final value = switch (raw) {
      final num n => n.toDouble(),
      final String s => double.tryParse(s),
      _ => null,
    };
    return value != null && value.isFinite ? value : null;
  }

  static int _seconds(Object? raw, int fallback) {
    final value = _finite(raw);
    return value == null || value < 0 ? fallback : value.round();
  }

  static bool _flag(Object? raw) => raw == true || raw == 1 || raw == '1';
}

/// How often the controller waters, and for how long.
class WateringSchedule {
  const WateringSchedule({
    required this.intervalSeconds,
    required this.durationSeconds,
  });

  final int intervalSeconds;
  final int durationSeconds;

  WateringSchedule copyWith({int? intervalSeconds, int? durationSeconds}) =>
      WateringSchedule(
        intervalSeconds: intervalSeconds ?? this.intervalSeconds,
        durationSeconds: durationSeconds ?? this.durationSeconds,
      );

  /// Pump time per day this schedule adds up to.
  Duration get pumpTimePerDay {
    final cycle = intervalSeconds + durationSeconds;
    if (cycle <= 0) return Duration.zero;
    return Duration(seconds: (86400 / cycle * durationSeconds).round());
  }

  String toCommand() => 'SCHED:$intervalSeconds,$durationSeconds';

  @override
  bool operator ==(Object other) =>
      other is WateringSchedule &&
      other.intervalSeconds == intervalSeconds &&
      other.durationSeconds == durationSeconds;

  @override
  int get hashCode => Object.hash(intervalSeconds, durationSeconds);
}

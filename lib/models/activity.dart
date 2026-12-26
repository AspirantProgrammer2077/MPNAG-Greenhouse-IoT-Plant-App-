/// Something worth listing in the activity log.
sealed class ActivityEntry {
  const ActivityEntry(this.time);

  final DateTime time;
}

enum WateringTrigger { schedule, manual }

/// One completed pump run.
class WateringEvent extends ActivityEntry {
  const WateringEvent({
    required DateTime time,
    required this.duration,
    required this.trigger,
  }) : super(time);

  final Duration duration;
  final WateringTrigger trigger;

  List<Object> toJson() => [
    time.millisecondsSinceEpoch,
    duration.inSeconds,
    trigger.index,
  ];

  static WateringEvent? tryFromJson(Object? json) => switch (json) {
    [final int time, final int seconds, final int trigger]
        when trigger >= 0 && trigger < WateringTrigger.values.length =>
      WateringEvent(
        time: DateTime.fromMillisecondsSinceEpoch(time),
        duration: Duration(seconds: seconds),
        trigger: WateringTrigger.values[trigger],
      ),
    _ => null,
  };
}

enum ClimateAlertKind { tooHot, tooCold, tooDry, tooHumid }

/// The climate leaving the comfort range.
class ClimateAlert extends ActivityEntry {
  const ClimateAlert({
    required DateTime time,
    required this.kind,
    required this.value,
  }) : super(time);

  final ClimateAlertKind kind;

  /// Celsius or percent, depending on [kind].
  final double value;

  bool get isTemperature =>
      kind == ClimateAlertKind.tooHot || kind == ClimateAlertKind.tooCold;

  List<Object> toJson() => [time.millisecondsSinceEpoch, kind.index, value];

  static ClimateAlert? tryFromJson(Object? json) => switch (json) {
    [final int time, final int kind, final num value]
        when kind >= 0 && kind < ClimateAlertKind.values.length =>
      ClimateAlert(
        time: DateTime.fromMillisecondsSinceEpoch(time),
        kind: ClimateAlertKind.values[kind],
        value: value.toDouble(),
      ),
    _ => null,
  };
}

/// Average climate over one storage bucket.
class ClimateSample {
  const ClimateSample({
    required this.time,
    required this.temperature,
    required this.humidity,
  });

  final DateTime time;
  final double temperature;
  final double humidity;

  /// Stored as integer tenths to keep a week of samples small.
  List<int> toJson() => [
    time.millisecondsSinceEpoch ~/ 1000,
    (temperature * 10).round(),
    (humidity * 10).round(),
  ];

  static ClimateSample? tryFromJson(Object? json) => switch (json) {
    [final int seconds, final int temperature, final int humidity] =>
      ClimateSample(
        time: DateTime.fromMillisecondsSinceEpoch(seconds * 1000),
        temperature: temperature / 10,
        humidity: humidity / 10,
      ),
    _ => null,
  };
}

/// The climate the grower wants. Outside of it, the app raises an alert.
class ComfortRange {
  const ComfortRange({
    this.minTemperature = 18,
    this.maxTemperature = 32,
    this.minHumidity = 40,
    this.maxHumidity = 85,
  });

  final double minTemperature;
  final double maxTemperature;
  final double minHumidity;
  final double maxHumidity;

  ComfortRange copyWith({
    double? minTemperature,
    double? maxTemperature,
    double? minHumidity,
    double? maxHumidity,
  }) => ComfortRange(
    minTemperature: minTemperature ?? this.minTemperature,
    maxTemperature: maxTemperature ?? this.maxTemperature,
    minHumidity: minHumidity ?? this.minHumidity,
    maxHumidity: maxHumidity ?? this.maxHumidity,
  );

  /// The most pressing problem, or null when both readings are comfortable.
  ClimateAlertKind? problemWith(double temperature, double humidity) {
    if (temperature > maxTemperature) return ClimateAlertKind.tooHot;
    if (temperature < minTemperature) return ClimateAlertKind.tooCold;
    if (humidity < minHumidity) return ClimateAlertKind.tooDry;
    if (humidity > maxHumidity) return ClimateAlertKind.tooHumid;
    return null;
  }
}

import '../models/activity.dart';
import '../models/sensor_data.dart';

/// Decides when a reading deserves an alert.
///
/// An alert fires once, when the climate has been outside the comfort range
/// for a few readings in a row. It re-arms only after the climate is clearly
/// back inside, so a value hovering at the limit does not alert repeatedly.
class AlertMonitor {
  static const _readingsToConfirm = 3;
  static const _temperatureMargin = 0.5;
  static const _humidityMargin = 2.0;

  final _temperature = _Watch();
  final _humidity = _Watch();

  List<ClimateAlert> check(SensorData data, ComfortRange range) {
    final alerts = <ClimateAlert>[];

    void run(
      _Watch watch,
      double? value,
      double min,
      double max,
      double margin,
      ClimateAlertKind low,
      ClimateAlertKind high,
    ) {
      if (value == null) return;
      final kind = value > max
          ? high
          : value < min
          ? low
          : null;
      if (watch.update(
        kind,
        clearlyInside: value <= max - margin && value >= min + margin,
      )) {
        alerts.add(
          ClimateAlert(time: data.timestamp, kind: kind!, value: value),
        );
      }
    }

    run(
      _temperature,
      data.temperatureCelsius,
      range.minTemperature,
      range.maxTemperature,
      _temperatureMargin,
      ClimateAlertKind.tooCold,
      ClimateAlertKind.tooHot,
    );
    run(
      _humidity,
      data.humidityPercent,
      range.minHumidity,
      range.maxHumidity,
      _humidityMargin,
      ClimateAlertKind.tooDry,
      ClimateAlertKind.tooHumid,
    );
    return alerts;
  }

  void reset() {
    _temperature.reset();
    _humidity.reset();
  }
}

class _Watch {
  ClimateAlertKind? _pending;
  ClimateAlertKind? _raised;
  int _count = 0;

  /// Returns true exactly when an alert should fire.
  bool update(ClimateAlertKind? kind, {required bool clearlyInside}) {
    if (kind == null) {
      _pending = null;
      _count = 0;
      if (clearlyInside) _raised = null;
      return false;
    }
    _count = kind == _pending ? _count + 1 : 1;
    _pending = kind;
    if (_count < AlertMonitor._readingsToConfirm || kind == _raised) {
      return false;
    }
    _raised = kind;
    return true;
  }

  void reset() {
    _pending = null;
    _raised = null;
    _count = 0;
  }
}

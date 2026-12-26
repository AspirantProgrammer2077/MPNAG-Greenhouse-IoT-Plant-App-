import 'package:flutter_test/flutter_test.dart';
import 'package:water_planting_system/models/activity.dart';
import 'package:water_planting_system/models/sensor_data.dart';
import 'package:water_planting_system/services/alert_monitor.dart';

void main() {
  const range = ComfortRange(
    minTemperature: 18,
    maxTemperature: 30,
    minHumidity: 40,
    maxHumidity: 80,
  );
  late AlertMonitor monitor;
  setUp(() => monitor = AlertMonitor());

  List<ClimateAlertKind> feed(
    double? temperature,
    double? humidity, {
    int times = 1,
  }) {
    final kinds = <ClimateAlertKind>[];
    for (var i = 0; i < times; i++) {
      kinds.addAll(
        monitor
            .check(
              SensorData(
                temperatureCelsius: temperature,
                humidityPercent: humidity,
                relayActive: false,
                remainSeconds: 0,
                intervalSeconds: 60,
                durationSeconds: 30,
                manualMode: false,
                timestamp: DateTime(2026),
              ),
              range,
            )
            .map((alert) => alert.kind),
      );
    }
    return kinds;
  }

  test('one odd reading is not an alert', () {
    expect(feed(45, 60, times: 2), isEmpty);
    expect(feed(25, 60), isEmpty);
    expect(feed(45, 60, times: 2), isEmpty);
  });

  test('a lasting problem alerts exactly once', () {
    expect(feed(33, 60, times: 50), [ClimateAlertKind.tooHot]);
  });

  test('hovering at the limit does not repeat the alert', () {
    expect(feed(30.4, 60, times: 5), [ClimateAlertKind.tooHot]);
    for (var i = 0; i < 10; i++) {
      expect(feed(29.8, 60, times: 3), isEmpty);
      expect(feed(30.4, 60, times: 5), isEmpty);
    }
    feed(29, 60);
    expect(feed(30.4, 60, times: 5), [ClimateAlertKind.tooHot]);
  });

  test('both measurements are watched independently', () {
    expect(feed(10, 20, times: 3), [
      ClimateAlertKind.tooCold,
      ClimateAlertKind.tooDry,
    ]);
    expect(feed(10, 95, times: 3), [ClimateAlertKind.tooHumid]);
  });

  test('missing readings never alert', () {
    expect(feed(null, null, times: 20), isEmpty);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:water_planting_system/models/sensor_data.dart';
import 'package:water_planting_system/services/bluetooth_link.dart';
import 'package:water_planting_system/services/wifi_link.dart';
import 'package:water_planting_system/widget/describe.dart';

void main() {
  group('serial format', () {
    test('reads every field', () {
      final data = SensorData.tryParse(
        'T:28.5,H:61.0,R:1,REMAIN:12,INTERVAL:60,DURATION:30,MANUAL:1\r\n',
      )!;
      expect(data.temperatureCelsius, 28.5);
      expect(data.humidityPercent, 61);
      expect(data.relayActive, isTrue);
      expect(data.remainSeconds, 12);
      expect(data.intervalSeconds, 60);
      expect(data.durationSeconds, 30);
      expect(data.manualMode, isTrue);
      expect(data.sensorFault, isFalse);
    });

    test('treats a failed DHT11 read as missing, not as zero degrees', () {
      final data = SensorData.tryParse('T:nan,H:nan,R:0,REMAIN:5')!;
      expect(data.temperatureCelsius, isNull);
      expect(data.humidityPercent, isNull);
      expect(data.sensorFault, isTrue);
    });

    test('ignores boot messages and other noise', () {
      for (final noise in [
        '',
        'OK',
        'ets Jun  8 2016 00:22:57',
        'rst:0x1 (POWERON_RESET),boot:0x13 (SPI_FAST_FLASH_BOOT)',
        'IP address: 192.168.1.50',
        '{"error":"busy"}',
        '{not json',
        '[1,2]',
      ]) {
        expect(SensorData.tryParse(noise), isNull, reason: noise);
      }
    });
  });

  test('JSON format survives a round trip', () {
    const json =
        '{"temperature":28.5,"humidity":61,"pump":1,'
        '"remainSeconds":45,"intervalSeconds":60,"durationSeconds":30,'
        '"manualMode":0}';
    final data = SensorData.tryParse(json)!;
    expect(data.temperatureCelsius, 28.5);
    expect(data.humidityPercent, 61);
    expect(data.relayActive, isTrue);
    expect(SensorData.tryFromMap(data.toMap())!.toMap(), data.toMap());
  });

  test('schedule builds its command and daily total', () {
    const schedule = WateringSchedule(
      intervalSeconds: 3570,
      durationSeconds: 30,
    );
    expect(schedule.toCommand(), 'SCHED:3570,30');
    expect(schedule.pumpTimePerDay, const Duration(minutes: 12));
  });

  test('estimates are rounded to whole minutes', () {
    expect(describeRoughly(const Duration(seconds: 45)), '45 s');
    expect(describeRoughly(const Duration(minutes: 5, seconds: 59)), '6 min');
    expect(describeRoughly(const Duration(minutes: 59, seconds: 50)), '1 h');
  });

  test('Bluetooth packets are joined back into lines', () {
    final buffer = LineBuffer();
    expect(buffer.add('T:28.5,H:6'.codeUnits), isEmpty);
    expect(buffer.add('1.0,R:0\r\n\nT:29'.codeUnits), ['T:28.5,H:61.0,R:0']);
    expect(buffer.add('.0,H:60,R:0\n'.codeUnits), ['T:29.0,H:60,R:0']);
  });

  test('Wi-Fi addresses are cleaned up or refused', () {
    const accepted = {
      '192.168.1.50': '192.168.1.50',
      ' http://192.168.1.50/ ': '192.168.1.50',
      '192.168.1.50:8080': '192.168.1.50:8080',
      'greenhouse.local': 'greenhouse.local',
    };
    accepted.forEach((input, expected) {
      expect(WifiLink.normalizeAddress(input), expected, reason: input);
    });
    for (final input in ['', '   ', '192.168.1', '192.168.1.500', 'my esp']) {
      expect(WifiLink.normalizeAddress(input), isNull, reason: input);
    }
  });
}

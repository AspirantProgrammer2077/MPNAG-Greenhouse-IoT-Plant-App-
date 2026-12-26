import 'package:flutter_test/flutter_test.dart';
import 'package:water_planting_system/models/activity.dart';
import 'package:water_planting_system/services/greenhouse_simulator.dart';

void main() {
  final start = DateTime(2026, 6, 1, 14);
  late GreenhouseSimulator simulator;
  late DateTime now;

  void run(int seconds) {
    for (var i = 0; i < seconds; i++) {
      now = now.add(const Duration(seconds: 1));
      simulator.advanceTo(now);
    }
  }

  setUp(() {
    now = start;
    simulator = GreenhouseSimulator(
      now: start,
      intervalSeconds: 60,
      durationSeconds: 10,
      firstWateringIn: 5,
    );
  });

  test('waters on schedule and starts over', () {
    run(4);
    expect(simulator.current.relayActive, isFalse);
    run(1);
    expect(simulator.current.relayActive, isTrue);
    expect(simulator.current.remainSeconds, 10);
    run(10);
    expect(simulator.current.relayActive, isFalse);
    expect(simulator.current.remainSeconds, 60);
  });

  test('watering raises the humidity', () {
    final before = simulator.current.humidityPercent!;
    simulator.handle('RELAY:1');
    run(20);
    expect(simulator.current.humidityPercent, greaterThan(before + 3));
  });

  test('manual mode holds the schedule until AUTO', () {
    simulator.handle('RELAY:0');
    run(300);
    expect(simulator.current.manualMode, isTrue);
    expect(simulator.current.relayActive, isFalse);
    simulator.handle('AUTO');
    expect(simulator.current.manualMode, isFalse);
    expect(simulator.current.remainSeconds, 60);
  });

  test('accepts a new schedule and refuses nonsense', () {
    expect(simulator.handle('SCHED:120,15'), isTrue);
    expect(simulator.current.intervalSeconds, 120);
    expect(simulator.current.durationSeconds, 15);
    for (final command in ['SCHED:0,10', 'SCHED:x,y', 'REBOOT', '']) {
      expect(simulator.handle(command), isFalse, reason: command);
    }
  });

  test('sample history is a plausible week, oldest first', () {
    final samples = GreenhouseSimulator.sampleHistory(
      start,
      const Duration(minutes: 5),
    );
    expect(samples, hasLength(7 * 24 * 12));
    for (final (index, sample) in samples.indexed) {
      expect(sample.temperature, inInclusiveRange(15, 40));
      expect(sample.humidity, inInclusiveRange(30, 98));
      if (index > 0) {
        expect(sample.time.isAfter(samples[index - 1].time), isTrue);
      }
    }
    final waterings = GreenhouseSimulator.wateringHistory(start);
    expect(waterings.every((event) => event.time.isBefore(start)), isTrue);
    expect(
      waterings.map((event) => event.trigger).toSet(),
      WateringTrigger.values.toSet(),
    );
  });
}

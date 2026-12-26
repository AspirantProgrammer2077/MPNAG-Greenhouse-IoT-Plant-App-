import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:water_planting_system/models/activity.dart';
import 'package:water_planting_system/models/sensor_data.dart';
import 'package:water_planting_system/services/demo_link.dart';
import 'package:water_planting_system/services/device_link.dart';
import 'package:water_planting_system/services/greenhouse_simulator.dart';
import 'package:water_planting_system/services/history_store.dart';
import 'package:water_planting_system/state/greenhouse_controller.dart';

/// A simulated device whose connection the test can break.
class FakeLink implements DeviceLink {
  FakeLink(this.now)
    : device = GreenhouseSimulator(
        now: now(),
        intervalSeconds: 600,
        durationSeconds: 20,
        firstWateringIn: 600,
      );

  final DateTime Function() now;
  final GreenhouseSimulator device;
  final commands = <String>[];
  final _events = StreamController<LinkEvent>();
  Timer? _timer;
  bool reachable = true;
  bool opens = true;
  bool closed = false;

  @override
  LinkKind get kind => LinkKind.wifi;
  @override
  String get label => 'test device';
  @override
  Stream<LinkEvent> get events => _events.stream;

  @override
  Future<void> open() async {
    if (!opens) throw const LinkException('No answer.', 'Check the power.');
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      final data = device.advanceTo(now());
      if (reachable) _events.add(LinkReading(data));
    });
  }

  @override
  Future<void> send(String command) async {
    if (!reachable) throw const LinkException('Not delivered.');
    commands.add(command);
    device.handle(command);
  }

  @override
  Future<void> close() async {
    closed = true;
    _timer?.cancel();
    unawaited(_events.close());
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final start = DateTime(2026, 6, 1, 14);
  var comfort = const ComfortRange();
  late List<ClimateAlert> alerts;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    comfort = const ComfortRange();
    alerts = [];
  });

  /// Runs [body] with a connected controller and a clock it can move.
  void withDevice(
    void Function(FakeAsync time, GreenhouseController app, FakeLink link) body,
  ) {
    fakeAsync((time) {
      DateTime now() => start.add(time.elapsed);
      final app = GreenhouseController(
        store: HistoryStore(),
        comfort: () => comfort,
        onAlert: alerts.add,
        now: now,
      );
      final link = FakeLink(now);
      unawaited(app.connect(link));
      time.elapse(const Duration(seconds: 2));
      expect(app.phase, ConnectionPhase.live);
      body(time, app, link);
      app.dispose();
      time.flushMicrotasks();
    });
  }

  test('a manual watering stops by itself and restores the schedule', () {
    withDevice((time, app, link) {
      unawaited(app.waterNow(const Duration(seconds: 15)));
      time.elapse(const Duration(seconds: 14));
      expect(link.device.current.relayActive, isTrue);
      expect(app.manualRun, isNotNull);

      time.elapse(const Duration(seconds: 3));
      expect(link.commands, ['RELAY:1', 'RELAY:0', 'AUTO']);
      expect(link.device.current.relayActive, isFalse);
      expect(link.device.current.manualMode, isFalse);
      expect(app.manualRun, isNull);

      final event = app.activity.single as WateringEvent;
      expect(event.trigger, WateringTrigger.manual);
      expect(event.duration.inSeconds, inInclusiveRange(14, 16));
    });
  });

  test('a paused schedule stays paused after watering by hand', () {
    withDevice((time, app, link) {
      unawaited(app.pauseSchedule());
      time.elapse(const Duration(seconds: 2));
      unawaited(app.waterNow(const Duration(seconds: 5)));
      time.elapse(const Duration(seconds: 8));
      expect(link.commands, ['RELAY:0', 'RELAY:1', 'RELAY:0']);
      expect(link.device.current.manualMode, isTrue);
    });
  });

  test('a lost stop command is retried until the pump is off', () {
    withDevice((time, app, link) {
      unawaited(app.waterNow(const Duration(seconds: 10)));
      time.elapse(const Duration(seconds: 5));
      link.reachable = false;
      time.elapse(const Duration(seconds: 20));
      expect(link.device.current.relayActive, isTrue);
      expect(app.stopPending, isTrue);

      link.reachable = true;
      time.elapse(const Duration(seconds: 2));
      expect(link.device.current.relayActive, isFalse);
      expect(link.device.current.manualMode, isFalse);
      expect(app.stopPending, isFalse);
    });
  });

  test('a failed start leaves the pump off and the schedule running', () {
    withDevice((time, app, link) {
      link.reachable = false;
      expect(
        app.waterNow(const Duration(seconds: 10)),
        throwsA(isA<LinkException>()),
      );
      time.flushMicrotasks();
      expect(app.manualRun, isNull);
      link.reachable = true;
      time.elapse(const Duration(seconds: 3));
      expect(link.device.current.relayActive, isFalse);
      expect(link.device.current.manualMode, isFalse);
    });
  });

  test('hiding the app ends a manual watering', () {
    withDevice((time, app, link) {
      unawaited(app.waterNow(const Duration(minutes: 2)));
      time.elapse(const Duration(seconds: 5));
      unawaited(app.onAppHidden());
      time.elapse(const Duration(seconds: 2));
      expect(link.device.current.relayActive, isFalse);
    });
  });

  test('disconnecting stops a manual watering first', () {
    withDevice((time, app, link) {
      unawaited(app.waterNow(const Duration(minutes: 2)));
      time.elapse(const Duration(seconds: 5));
      unawaited(app.disconnect());
      time.elapse(const Duration(seconds: 1));
      expect(link.device.current.relayActive, isFalse);
      expect(link.closed, isTrue);
      expect(app.phase, ConnectionPhase.offline);
    });
  });

  test('scheduled waterings are recorded as such', () {
    withDevice((time, app, link) {
      time.elapse(const Duration(seconds: 630));
      final event = app.activity.single as WateringEvent;
      expect(event.trigger, WateringTrigger.schedule);
      expect(event.duration, const Duration(seconds: 20));
      final today = app.pumpTimePerDay(7).last;
      expect(today.runs, 1);
      expect(today.pumpTime, const Duration(seconds: 20));
    });
  });

  test('a schedule is confirmed by the device', () {
    withDevice((time, app, link) {
      const wanted = WateringSchedule(
        intervalSeconds: 900,
        durationSeconds: 45,
      );
      WateringSchedule? result;
      app.applySchedule(wanted).then((value) => result = value);
      time.elapse(const Duration(seconds: 3));
      expect(result, wanted);
      expect(link.commands, ['SCHED:900,45']);
    });
  });

  test('leaving the comfort range raises one alert', () {
    comfort = const ComfortRange(maxTemperature: 20, minTemperature: 10);
    withDevice((time, app, link) {
      time.elapse(const Duration(seconds: 30));
      expect(alerts.single.kind, ClimateAlertKind.tooHot);
      expect(app.activity.single, isA<ClimateAlert>());
    });
  });

  test('history survives a restart', () {
    withDevice((time, app, link) {
      unawaited(app.waterNow(const Duration(seconds: 5)));
      time.elapse(const Duration(minutes: 12));
      final samples = app.samplesFor(const Duration(hours: 1)).length;
      expect(samples, greaterThanOrEqualTo(3));
      unawaited(app.disconnect());
      time.elapse(const Duration(seconds: 1));

      final restarted = GreenhouseController(
        store: HistoryStore(),
        comfort: () => comfort,
        now: () => start.add(time.elapsed),
      );
      unawaited(restarted.loadHistory());
      time.elapse(const Duration(seconds: 1));
      expect(
        restarted.samplesFor(const Duration(hours: 1)),
        hasLength(samples),
      );
      expect(restarted.activity.whereType<WateringEvent>(), isNotEmpty);
      expect(restarted.exportCsv(), contains('watering_manual,,,5'));
      restarted.dispose();
    });
  });

  test('demo records never reach the stored history', () {
    fakeAsync((time) {
      DateTime now() => start.add(time.elapsed);
      final app = GreenhouseController(
        store: HistoryStore(),
        comfort: () => comfort,
        now: now,
      );
      unawaited(app.connect(DemoLink(now: now)));
      time.elapse(const Duration(minutes: 11));
      expect(app.isDemo, isTrue);
      expect(app.activity, isNotEmpty);
      unawaited(app.disconnect());
      time.elapse(const Duration(seconds: 1));
      expect(app.activity, isEmpty);
      expect(app.samplesFor(const Duration(days: 7)), isEmpty);
      app.dispose();
    });
  });

  test('a failed connection explains itself', () {
    fakeAsync((time) {
      final app = GreenhouseController(
        store: HistoryStore(),
        comfort: () => comfort,
        now: () => start.add(time.elapsed),
      );
      final link = FakeLink(() => start.add(time.elapsed))..opens = false;
      bool? connected;
      app.connect(link).then((value) => connected = value);
      time.elapse(const Duration(seconds: 1));
      expect(connected, isFalse);
      expect(app.phase, ConnectionPhase.offline);
      expect(app.problem?.message, 'No answer.');
      expect(link.closed, isTrue);
      app.dispose();
    });
  });
}

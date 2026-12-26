import 'dart:async';

import 'device_link.dart';
import 'greenhouse_simulator.dart';

/// Runs the greenhouse simulator inside the app. No hardware needed.
class DemoLink implements DeviceLink {
  DemoLink({DateTime Function() now = DateTime.now})
    : _now = now,
      _simulator = GreenhouseSimulator(now: now());

  final DateTime Function() _now;
  final GreenhouseSimulator _simulator;
  final _events = StreamController<LinkEvent>();
  Timer? _timer;

  @override
  LinkKind get kind => LinkKind.demo;

  @override
  String get label => 'Demo greenhouse';

  @override
  Stream<LinkEvent> get events => _events.stream;

  @override
  Future<void> open() async {
    _events.add(LinkReading(_simulator.current));
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _emit());
  }

  @override
  Future<void> send(String command) async {
    if (!_simulator.handle(command)) {
      throw LinkException('The demo greenhouse does not know "$command".');
    }
    _emit();
  }

  @override
  Future<void> close() async {
    _timer?.cancel();
    unawaited(_events.close());
  }

  void _emit() {
    if (!_events.isClosed) {
      _events.add(LinkReading(_simulator.advanceTo(_now())));
    }
  }
}

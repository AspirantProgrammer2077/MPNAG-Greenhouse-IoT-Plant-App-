import '../state/greenhouse_controller.dart';
import 'describe.dart';

/// The pump state in words and numbers, shared by the two pump displays.
class PumpStatus {
  const PumpStatus({
    required this.running,
    required this.title,
    required this.detail,
    this.countdown,
    this.progress,
  });

  factory PumpStatus.of(GreenhouseController greenhouse) {
    final data = greenhouse.latest;
    if (data == null) {
      return const PumpStatus(
        running: false,
        title: 'Watering',
        detail: 'Waiting for the controller.',
      );
    }
    if (greenhouse.stopPending) {
      return const PumpStatus(
        running: true,
        title: 'The pump may still be running',
        detail: 'The stop command did not get through. Trying again.',
      );
    }
    double share(Duration left, Duration whole) => whole.inSeconds == 0
        ? 0
        : (1 - left.inMilliseconds / whole.inMilliseconds).clamp(0.0, 1.0);

    if (greenhouse.manualRun case final run?) {
      final left = run.remaining(DateTime.now());
      return PumpStatus(
        running: true,
        title: 'Watering by hand',
        countdown: Duration(seconds: (left.inMilliseconds / 1000).ceil()),
        progress: share(left, run.length),
        detail: run.resumeSchedule
            ? 'The schedule continues afterwards.'
            : 'The schedule stays paused afterwards.',
      );
    }
    if (data.manualMode) {
      return data.relayActive
          ? const PumpStatus(
              running: true,
              title: 'The pump is on',
              detail: 'It was switched on by hand and will not stop by itself.',
            )
          : const PumpStatus(
              running: false,
              title: 'The schedule is paused',
              detail: 'Nothing is watered until you resume it.',
            );
    }
    final left = Duration(seconds: data.remainSeconds);
    final every = describeDuration(Duration(seconds: data.intervalSeconds));
    final length = describeDuration(Duration(seconds: data.durationSeconds));
    return data.relayActive
        ? PumpStatus(
            running: true,
            title: 'Watering on schedule',
            countdown: left,
            progress: share(left, Duration(seconds: data.durationSeconds)),
            detail: 'Every $every for $length',
          )
        : PumpStatus(
            running: false,
            title: 'Next watering in',
            countdown: left,
            progress: share(left, Duration(seconds: data.intervalSeconds)),
            detail: 'Every $every for $length',
          );
  }

  final bool running;
  final String title;
  final String detail;
  final Duration? countdown;
  final double? progress;
}

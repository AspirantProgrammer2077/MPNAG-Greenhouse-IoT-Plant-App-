import '../models/sensor_data.dart';

enum LinkKind { demo, wifi, bluetooth }

/// What a [DeviceLink] reports after it has opened.
sealed class LinkEvent {
  const LinkEvent();
}

class LinkReading extends LinkEvent {
  const LinkReading(this.data);

  final SensorData data;
}

/// Contact was lost. The link keeps retrying on its own.
class LinkInterrupted extends LinkEvent {
  const LinkInterrupted();
}

/// Contact was lost and the link has given up.
class LinkClosed extends LinkEvent {
  const LinkClosed(this.reason);

  final LinkException reason;
}

/// A failure worth showing: what went wrong and what to try next.
class LinkException implements Exception {
  const LinkException(this.message, [this.recovery]);

  final String message;
  final String? recovery;

  @override
  String toString() => recovery == null ? message : '$message $recovery';
}

/// One way of talking to a greenhouse controller.
///
/// The rest of the app only knows this interface, so the simulator, Wi-Fi and
/// Bluetooth all behave the same from the controller's point of view.
abstract interface class DeviceLink {
  LinkKind get kind;

  /// Name shown to the user, such as an address or a device name.
  String get label;

  /// Readings and connection changes. Listen before calling [open].
  Stream<LinkEvent> get events;

  /// Completes once the device answered. Throws [LinkException] otherwise.
  Future<void> open();

  /// Sends one protocol command. Throws [LinkException] if it was not accepted.
  Future<void> send(String command);

  Future<void> close();
}

/// Commands understood by the ESP32 firmware.
abstract final class DeviceCommand {
  static const pumpOn = 'RELAY:1';
  static const pumpOff = 'RELAY:0';
  static const resumeSchedule = 'AUTO';
}

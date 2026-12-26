import '../models/activity.dart';
import '../services/device_link.dart';
import '../state/settings_controller.dart';

/// Words for the things the app measures. Kept in one place so every screen
/// says the same thing the same way.

/// `85%`, but `32 °C`.
String withUnit(String value, String unit) =>
    unit == '%' ? '$value%' : '$value $unit';

/// `45 s`, `12 min`, `1 min 30 s`, `4 h`, `3 h 12 min`.
String describeDuration(Duration duration) {
  final seconds = duration.inSeconds;
  if (seconds < 60) return '$seconds s';
  if (seconds < 3600) {
    final rest = seconds % 60;
    return rest == 0 ? '${seconds ~/ 60} min' : '${seconds ~/ 60} min $rest s';
  }
  final minutes = seconds ~/ 60;
  final rest = minutes % 60;
  return rest == 0 ? '${minutes ~/ 60} h' : '${minutes ~/ 60} h $rest min';
}

/// [describeDuration] for estimates: whole minutes from one minute up.
String describeRoughly(Duration duration) => describeDuration(
  duration.inSeconds < 60
      ? duration
      : Duration(minutes: (duration.inSeconds / 60).round()),
);

/// A countdown that stays the same width while it ticks: `0:45`, `12:05`,
/// `3:12:40`.
String describeCountdown(Duration duration) {
  String two(int value) => value.toString().padLeft(2, '0');
  final hours = duration.inHours;
  final minutes = duration.inMinutes % 60;
  final seconds = two(duration.inSeconds % 60);
  return hours > 0 ? '$hours:${two(minutes)}:$seconds' : '$minutes:$seconds';
}

String alertTitle(ClimateAlertKind kind) => switch (kind) {
  ClimateAlertKind.tooHot => 'Too hot',
  ClimateAlertKind.tooCold => 'Too cold',
  ClimateAlertKind.tooDry => 'Air too dry',
  ClimateAlertKind.tooHumid => 'Air too humid',
};

String alertAdvice(ClimateAlertKind kind) => switch (kind) {
  ClimateAlertKind.tooHot => 'Open a vent or add shade.',
  ClimateAlertKind.tooCold => 'Close the vents or add some heat.',
  ClimateAlertKind.tooDry => 'Mist the plants or run a short watering.',
  ClimateAlertKind.tooHumid => 'Let in some fresh air to prevent mould.',
};

String alertValue(ClimateAlert alert, SettingsController settings) =>
    alert.isTemperature
    ? '${settings.displayTemperature(alert.value).toStringAsFixed(1)}'
          ' ${settings.temperatureUnit}'
    : '${alert.value.toStringAsFixed(0)}% humidity';

String describeLink(LinkKind kind) => switch (kind) {
  LinkKind.demo => 'Demo',
  LinkKind.wifi => 'Wi-Fi',
  LinkKind.bluetooth => 'Bluetooth',
};

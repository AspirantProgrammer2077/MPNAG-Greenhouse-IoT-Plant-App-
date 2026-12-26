import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/activity.dart';
import '../services/device_link.dart';

/// The connection to restore on the next launch.
typedef LastLink = ({LinkKind kind, String address, String name});

/// User preferences, saved as they change.
class SettingsController extends ChangeNotifier {
  SettingsController._(this._prefs)
    : _themeMode =
          _enum(_prefs, _themeKey, ThemeMode.values) ?? ThemeMode.system,
      _fahrenheit = _prefs.getBool(_fahrenheitKey) ?? false,
      _notifications = _prefs.getBool(_notificationsKey) ?? false {
    const defaults = ComfortRange();
    _comfort = ComfortRange(
      minTemperature: _prefs.getDouble(_tempLowKey) ?? defaults.minTemperature,
      maxTemperature: _prefs.getDouble(_tempHighKey) ?? defaults.maxTemperature,
      minHumidity: _prefs.getDouble(_humidLowKey) ?? defaults.minHumidity,
      maxHumidity: _prefs.getDouble(_humidHighKey) ?? defaults.maxHumidity,
    );
  }

  static Future<SettingsController> load() async =>
      SettingsController._(await SharedPreferences.getInstance());

  static const _themeKey = 'theme_mode';
  static const _fahrenheitKey = 'fahrenheit';
  static const _notificationsKey = 'climate_notifications';
  static const _tempLowKey = 'temp_low_alert';
  static const _tempHighKey = 'temp_high_alert';
  static const _humidLowKey = 'humid_low_alert';
  static const _humidHighKey = 'humid_high_alert';
  static const _linkKindKey = 'last_link_kind';
  static const _linkAddressKey = 'last_link_address';
  static const _linkNameKey = 'last_link_name';
  static const _wifiAddressKey = 'wifi_esp_ip';

  final SharedPreferences _prefs;
  ThemeMode _themeMode;
  bool _fahrenheit;
  bool _notifications;
  late ComfortRange _comfort;

  ThemeMode get themeMode => _themeMode;
  bool get fahrenheit => _fahrenheit;
  bool get notifications => _notifications;
  ComfortRange get comfort => _comfort;

  set themeMode(ThemeMode value) {
    _themeMode = value;
    _prefs.setString(_themeKey, value.name);
    notifyListeners();
  }

  set fahrenheit(bool value) {
    _fahrenheit = value;
    _prefs.setBool(_fahrenheitKey, value);
    notifyListeners();
  }

  set notifications(bool value) {
    _notifications = value;
    _prefs.setBool(_notificationsKey, value);
    notifyListeners();
  }

  set comfort(ComfortRange value) {
    _comfort = value;
    _prefs
      ..setDouble(_tempLowKey, value.minTemperature)
      ..setDouble(_tempHighKey, value.maxTemperature)
      ..setDouble(_humidLowKey, value.minHumidity)
      ..setDouble(_humidHighKey, value.maxHumidity);
    notifyListeners();
  }

  /// The last Wi-Fi address that worked, to prefill the form.
  String get wifiAddress => _prefs.getString(_wifiAddressKey) ?? '';

  LastLink? get lastLink {
    final kind = _enum(_prefs, _linkKindKey, LinkKind.values);
    if (kind == null) return null;
    return (
      kind: kind,
      address: _prefs.getString(_linkAddressKey) ?? '',
      name: _prefs.getString(_linkNameKey) ?? '',
    );
  }

  void rememberLink(LinkKind kind, {String address = '', String name = ''}) {
    _prefs
      ..setString(_linkKindKey, kind.name)
      ..setString(_linkAddressKey, address)
      ..setString(_linkNameKey, name);
    if (kind == LinkKind.wifi) _prefs.setString(_wifiAddressKey, address);
  }

  void forgetLink() => _prefs.remove(_linkKindKey);

  /// Converts a stored Celsius value to the unit the user reads.
  double displayTemperature(double celsius) =>
      _fahrenheit ? celsius * 9 / 5 + 32 : celsius;

  String formatTemperature(double celsius, {int decimals = 1}) =>
      '${displayTemperature(celsius).toStringAsFixed(decimals)}°';

  String get temperatureUnit => _fahrenheit ? '°F' : '°C';

  static T? _enum<T extends Enum>(
    SharedPreferences prefs,
    String key,
    List<T> values,
  ) {
    final name = prefs.getString(key);
    for (final value in values) {
      if (value.name == name) return value;
    }
    return null;
  }
}

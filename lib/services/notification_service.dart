import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show Color;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Android system notifications for climate alerts.
class NotificationService {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'plant_channel',
      'Climate alerts',
      channelDescription: 'When the greenhouse leaves its comfort range',
      importance: Importance.high,
      priority: Priority.high,
      color: Color(0xFF1F6B45),
    ),
  );

  Future<bool> _prepare() async {
    if (!isSupported) return false;
    if (_ready) return true;
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_notification'),
        ),
      );
      _ready = true;
    } catch (error) {
      debugPrint('Notifications unavailable: $error');
    }
    return _ready;
  }

  /// Asks for permission when Android needs it. Returns whether it is granted.
  Future<bool> requestPermission() async {
    if (!await _prepare()) return false;
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    return await android?.requestNotificationsPermission() ?? false;
  }

  /// [id] identifies the kind of alert, so a repeat replaces the old one.
  Future<void> show({
    required int id,
    required String title,
    required String body,
  }) async {
    if (!await _prepare()) return;
    try {
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: _details,
      );
    } catch (error) {
      debugPrint('Could not show a notification: $error');
    }
  }
}

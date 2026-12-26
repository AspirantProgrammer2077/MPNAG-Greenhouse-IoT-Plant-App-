import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app.dart';
import 'models/activity.dart';
import 'services/device_link.dart';
import 'services/history_store.dart';
import 'services/notification_service.dart';
import 'state/greenhouse_controller.dart';
import 'state/settings_controller.dart';
import 'widget/describe.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(const [
      'Figtree',
    ], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });

  final settings = await SettingsController.load();
  final notifications = NotificationService();

  late final GreenhouseController greenhouse;
  void notify(ClimateAlert alert) {
    if (!settings.notifications || greenhouse.linkKind == LinkKind.demo) return;
    unawaited(
      notifications.show(
        id: alert.kind.index,
        title: '${alertTitle(alert.kind)} in the greenhouse',
        body: '${alertValue(alert, settings)}. ${alertAdvice(alert.kind)}',
      ),
    );
  }

  greenhouse = GreenhouseController(
    store: HistoryStore(),
    comfort: () => settings.comfort,
    onAlert: notify,
  );

  runApp(
    GreenhouseApp(
      settings: settings,
      greenhouse: greenhouse,
      notifications: notifications,
    ),
  );
}

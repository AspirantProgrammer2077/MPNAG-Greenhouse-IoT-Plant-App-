import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart' show BluetoothDevice;
import 'package:provider/provider.dart';

import 'pages/connection_screen.dart';
import 'pages/device_control_screen.dart';
import 'pages/home_screen.dart';
import 'pages/sensors_screen.dart';
import 'pages/settings_screen.dart';
import 'services/bluetooth_link.dart';
import 'services/demo_link.dart';
import 'services/device_link.dart';
import 'services/notification_service.dart';
import 'services/wifi_link.dart';
import 'state/greenhouse_controller.dart';
import 'state/settings_controller.dart';
import 'theme/app_theme.dart';
import 'widget/app_navigation.dart';

class GreenhouseApp extends StatelessWidget {
  const GreenhouseApp({
    super.key,
    required this.settings,
    required this.greenhouse,
    required this.notifications,
  });

  final SettingsController settings;
  final GreenhouseController greenhouse;
  final NotificationService notifications;

  @override
  Widget build(BuildContext context) => MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: settings),
      ChangeNotifierProvider.value(value: greenhouse),
      Provider.value(value: notifications),
    ],
    child: Builder(
      builder: (context) => MaterialApp(
        title: 'MPNAG Greenhouse',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: context.select<SettingsController, ThemeMode>(
          (settings) => settings.themeMode,
        ),
        home: const AppShell(),
      ),
    ),
  );
}

/// Hosts the four main screens and reconnects to the last greenhouse.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  late final AppLifecycleListener _lifecycle;
  var _selected = 0;

  @override
  void initState() {
    super.initState();
    final greenhouse = context.read<GreenhouseController>();
    _lifecycle = AppLifecycleListener(
      onHide: () => unawaited(greenhouse.onAppHidden()),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _restore(greenhouse));
  }

  void _restore(GreenhouseController greenhouse) {
    final last = context.read<SettingsController>().lastLink;
    final link = switch (last?.kind) {
      LinkKind.wifi => WifiLink(last!.address),
      LinkKind.bluetooth when BluetoothLink.isSupported => BluetoothLink(
        BluetoothDevice.fromId(last!.address),
        name: last.name.isEmpty ? null : last.name,
      ),
      LinkKind.demo => DemoLink(),
      // A browser visitor has no ESP32 at hand, so show the demo right away.
      _ when kIsWeb => DemoLink(),
      _ => null,
    };
    unawaited(
      link == null ? greenhouse.loadHistory() : greenhouse.connect(link),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomeScreen(onStartDemo: () => ConnectionScreen.startDemo(context)),
      const SensorsScreen(),
      const DeviceControlScreen(),
      const SettingsScreen(),
    ];
    return PopScope(
      canPop: _selected == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _selected = 0);
      },
      child: AdaptiveNavigation(
        selected: _selected,
        onSelected: (index) => setState(() => _selected = index),
        child: IndexedStack(
          index: _selected,
          children: [
            for (final (index, page) in pages.indexed)
              TickerMode(enabled: index == _selected, child: page),
          ],
        ),
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../services/bluetooth_link.dart';
import '../services/device_link.dart';
import '../state/greenhouse_controller.dart';
import '../state/settings_controller.dart';
import '../widget/common.dart';

/// Scans for nearby Bluetooth devices and connects to the one picked.
class BluetoothDeviceScreen extends StatefulWidget {
  const BluetoothDeviceScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => const BluetoothDeviceScreen()),
  );

  @override
  State<BluetoothDeviceScreen> createState() => _BluetoothDeviceScreenState();
}

enum _Access { checking, granted, denied, blocked }

class _BluetoothDeviceScreenState extends State<BluetoothDeviceScreen>
    with WidgetsBindingObserver {
  final _subscriptions = <StreamSubscription<Object?>>[];
  var _access = _Access.checking;
  var _adapter = BluetoothAdapterState.unknown;
  var _results = <ScanResult>[];
  var _scanning = false;
  String? _connectingTo;
  LinkException? _problem;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _subscriptions
      ..add(
        FlutterBluePlus.isScanning.listen((scanning) {
          if (mounted) setState(() => _scanning = scanning);
        }),
      )
      ..add(
        FlutterBluePlus.onScanResults.listen((results) {
          if (mounted) setState(() => _results = _sorted(results));
        }),
      );
    unawaited(_start());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    if (_scanning) unawaited(FlutterBluePlus.stopScan());
    super.dispose();
  }

  /// Picks up a permission granted in the system settings.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _access == _Access.blocked) {
      unawaited(_start());
    }
  }

  Future<void> _start() async {
    final access = await _requestAccess();
    if (!mounted) return;
    setState(() => _access = access);
    if (access != _Access.granted || _subscriptions.length > 2) return;
    _subscriptions.add(
      FlutterBluePlus.adapterState.listen((state) {
        if (!mounted) return;
        setState(() => _adapter = state);
        if (state == BluetoothAdapterState.on) unawaited(_scan());
      }),
    );
  }

  Future<_Access> _requestAccess() async {
    if (Theme.of(context).platform != TargetPlatform.android) {
      return _Access.granted;
    }
    // Location is only needed (and only asked for) up to Android 11, where
    // the two Bluetooth permissions report themselves as granted.
    final statuses = await [
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
      Permission.locationWhenInUse,
    ].request();
    final needed = [
      statuses[Permission.bluetoothScan],
      statuses[Permission.bluetoothConnect],
    ];
    if (needed.any((status) => status?.isPermanentlyDenied ?? false)) {
      return _Access.blocked;
    }
    return needed.every((status) => status?.isGranted ?? true)
        ? _Access.granted
        : _Access.denied;
  }

  Future<void> _scan() async {
    setState(() => _problem = null);
    try {
      await FlutterBluePlus.startScan(timeout: const Duration(seconds: 10));
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _problem = const LinkException(
          'The scan could not start.',
          'Wait a few seconds and scan again.',
        ),
      );
    }
  }

  Future<void> _connect(ScanResult result) async {
    final device = result.device;
    final name = _nameOf(result);
    setState(() {
      _connectingTo = device.remoteId.str;
      _problem = null;
    });
    final greenhouse = context.read<GreenhouseController>();
    final settings = context.read<SettingsController>();
    final navigator = Navigator.of(context);
    await FlutterBluePlus.stopScan();
    final connected = await greenhouse.connect(
      BluetoothLink(device, name: name),
    );
    if (connected) {
      settings.rememberLink(
        LinkKind.bluetooth,
        address: device.remoteId.str,
        name: name ?? '',
      );
    }
    if (!mounted) return;
    setState(() {
      _connectingTo = null;
      _problem = greenhouse.problem;
    });
    if (connected) navigator.popUntil((route) => route.isFirst);
  }

  static String? _nameOf(ScanResult result) {
    final name = result.advertisementData.advName.isNotEmpty
        ? result.advertisementData.advName
        : result.device.platformName;
    return name.isEmpty ? null : name;
  }

  static bool _isLikely(ScanResult result) =>
      _nameOf(result)?.toLowerCase().contains('esp32') ?? false;

  /// ESP32 boards first, then named devices, then by signal strength.
  static List<ScanResult> _sorted(List<ScanResult> results) {
    int rank(ScanResult result) => _isLikely(result)
        ? 0
        : _nameOf(result) != null
        ? 1
        : 2;
    return [...results]..sort((a, b) {
      final byRank = rank(a).compareTo(rank(b));
      return byRank != 0 ? byRank : b.rssi.compareTo(a.rssi);
    });
  }

  @override
  Widget build(BuildContext context) {
    final ready =
        _access == _Access.granted && _adapter == BluetoothAdapterState.on;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Nearby devices'),
        actions: [
          if (ready)
            TextButton(
              onPressed: _connectingTo != null
                  ? null
                  : _scanning
                  ? FlutterBluePlus.stopScan
                  : _scan,
              child: Text(_scanning ? 'Stop' : 'Scan again'),
            ),
          const SizedBox(width: 8),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: _scanning
              ? const LinearProgressIndicator(
                  semanticsLabel: 'Scanning for devices',
                )
              : const SizedBox(height: 4),
        ),
      ),
      body: PageBody(
        children: [
          if (_problem case final problem?) ...[
            Notice(
              tone: NoticeTone.error,
              message: problem.message,
              detail: problem.recovery,
            ),
            const SizedBox(height: 16),
          ],
          ..._content(ready),
        ],
      ),
    );
  }

  List<Widget> _content(bool ready) {
    if (_access == _Access.checking) return const [];
    if (_access != _Access.granted) {
      final blocked = _access == _Access.blocked;
      return [
        EmptyState(
          icon: Icons.bluetooth_disabled,
          title: 'Bluetooth access is off',
          message: blocked
              ? 'Allow "Nearby devices" for this app in the system settings.'
              : 'The app needs access to nearby devices to find the ESP32.',
          action: FilledButton(
            onPressed: blocked ? openAppSettings : _start,
            child: Text(blocked ? 'Open settings' : 'Allow access'),
          ),
        ),
      ];
    }
    if (!ready) {
      return [
        EmptyState(
          icon: Icons.bluetooth_disabled,
          title: 'Bluetooth is off',
          message: 'Turn it on to look for the ESP32.',
          action: Theme.of(context).platform == TargetPlatform.android
              ? FilledButton(
                  onPressed: () => FlutterBluePlus.turnOn().catchError((_) {}),
                  child: const Text('Turn on Bluetooth'),
                )
              : null,
        ),
      ];
    }
    if (_results.isEmpty) {
      return [
        EmptyState(
          icon: Icons.bluetooth_searching,
          title: _scanning ? 'Looking for devices' : 'No devices found',
          message: 'Make sure the ESP32 is powered on and close by.',
        ),
      ];
    }
    return [
      Panel(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          children: [
            for (final result in _results)
              _DeviceTile(
                name: _nameOf(result),
                address: result.device.remoteId.str,
                rssi: result.rssi,
                likely: _isLikely(result),
                connecting: _connectingTo == result.device.remoteId.str,
                onTap: _connectingTo == null ? () => _connect(result) : null,
              ),
          ],
        ),
      ),
    ];
  }
}

class _DeviceTile extends StatelessWidget {
  const _DeviceTile({
    required this.name,
    required this.address,
    required this.rssi,
    required this.likely,
    required this.connecting,
    required this.onTap,
  });

  final String? name;
  final String address;
  final int rssi;
  final bool likely;
  final bool connecting;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final signal = rssi > -60
        ? 'strong signal'
        : rssi > -80
        ? 'good signal'
        : 'weak signal';
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      onTap: onTap,
      leading: Icon(
        likely ? Icons.developer_board : Icons.bluetooth,
        color: likely ? scheme.primary : scheme.onSurfaceVariant,
      ),
      title: Text(name ?? 'Unnamed device'),
      subtitle: Text('$address, $signal'),
      trailing: connecting
          ? const SizedBox.square(
              dimension: 22,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            )
          : const Icon(Icons.chevron_right),
    );
  }
}

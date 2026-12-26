import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/sensor_data.dart';
import '../services/bluetooth_link.dart';
import '../services/demo_link.dart';
import '../services/device_link.dart';
import '../services/wifi_link.dart';
import '../state/greenhouse_controller.dart';
import '../state/settings_controller.dart';
import '../widget/common.dart';
import '../widget/describe.dart';
import 'bluetooth_device_screen.dart';

/// Pick how to reach the greenhouse: demo, Wi-Fi or Bluetooth.
class ConnectionScreen extends StatelessWidget {
  const ConnectionScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const ConnectionScreen()));

  @override
  Widget build(BuildContext context) {
    final greenhouse = context.watch<GreenhouseController>();
    final theme = Theme.of(context);
    final hint = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Connection')),
      body: PageBody(
        children: [
          if (greenhouse.problem case final problem?) ...[
            Notice(
              tone: NoticeTone.error,
              message: problem.message,
              detail: problem.recovery,
            ),
          ] else if (greenhouse.isConnected)
            _CurrentDevice(greenhouse: greenhouse),
          if (kIsWeb)
            const Padding(
              padding: EdgeInsets.only(top: 16),
              child: Notice(
                tone: NoticeTone.info,
                message: 'Hardware needs the phone app',
                detail:
                    'Browsers do not let web pages talk to devices on '
                    'your local network.',
              ),
            )
          else ...[
            const SectionTitle('Wi-Fi'),
            const Panel(child: _WifiForm()),
            if (BluetoothLink.isSupported) ...[
              const SectionTitle('Bluetooth'),
              Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Works without a network, within a few metres of the '
                      'ESP32.',
                      style: hint,
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: () => BluetoothDeviceScreen.open(context),
                      icon: const Icon(Icons.bluetooth_searching),
                      label: const Text('Find nearby devices'),
                    ),
                  ],
                ),
              ),
            ],
          ],
          if (!greenhouse.isDemo) ...[
            const SectionTitle('Demo'),
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'A simulated greenhouse that reacts to everything you do '
                    'in the app. Your own records are kept separate.',
                    style: hint,
                  ),
                  const SizedBox(height: 16),
                  OutlinedButton(
                    onPressed: () => startDemo(context),
                    child: const Text('Open the demo greenhouse'),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Switches to the simulator and returns to the greenhouse view.
  static Future<void> startDemo(BuildContext context) async {
    final navigator = Navigator.of(context);
    context.read<SettingsController>().rememberLink(LinkKind.demo);
    await context.read<GreenhouseController>().connect(DemoLink());
    navigator.popUntil((route) => route.isFirst);
  }
}

class _CurrentDevice extends StatelessWidget {
  const _CurrentDevice({required this.greenhouse});

  final GreenhouseController greenhouse;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final live = greenhouse.phase == ConnectionPhase.live;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(greenhouse.linkLabel, style: theme.textTheme.titleLarge),
          const SizedBox(height: 2),
          Text(
            greenhouse.isDemo
                ? 'Simulated readings, no hardware involved'
                : live
                ? 'Connected over ${describeLink(greenhouse.linkKind!)}'
                : 'Contact lost, trying to reconnect',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (greenhouse.latest case final data?) ...[
            const SizedBox(height: 16),
            LcdDisplay(data: data),
            const SizedBox(height: 6),
            Text(
              'What the display on the control box shows',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: () {
              context.read<SettingsController>().forgetLink();
              greenhouse.disconnect();
            },
            child: Text(greenhouse.isDemo ? 'Leave the demo' : 'Disconnect'),
          ),
        ],
      ),
    );
  }
}

/// The 16x2 character display wired to the controller.
class LcdDisplay extends StatelessWidget {
  const LcdDisplay({super.key, required this.data});

  final SensorData data;

  @override
  Widget build(BuildContext context) {
    String fixed(double? value, int decimals) =>
        value?.toStringAsFixed(decimals) ?? '--';
    final lines = [
      'T:${fixed(data.temperatureCelsius, 1)}C '
          'H:${fixed(data.humidityPercent, 0)}%',
      'Pump:${data.relayActive ? 'ON ' : 'OFF'} ${data.remainSeconds}s',
    ];
    return Semantics(
      label: 'Control box display: ${lines.join(', ')}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: const Color(0xFF9CC23C),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFF22332A), width: 5),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            lines.map((line) => line.padRight(16)).join('\n'),
            style: const TextStyle(
              fontFamily: 'monospace',
              fontFamilyFallback: ['Consolas', 'Courier New', 'Menlo'],
              fontSize: 20,
              height: 1.35,
              letterSpacing: 1.5,
              fontWeight: FontWeight.w600,
              color: Color(0xFF1E2E10),
            ),
          ),
        ),
      ),
    );
  }
}

class _WifiForm extends StatefulWidget {
  const _WifiForm();

  @override
  State<_WifiForm> createState() => _WifiFormState();
}

class _WifiFormState extends State<_WifiForm> {
  late final _address = TextEditingController(
    text: context.read<SettingsController>().wifiAddress,
  );
  String? _error;
  bool _connecting = false;

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    final address = WifiLink.normalizeAddress(_address.text);
    if (address == null) {
      setState(() => _error = 'Enter an address like 192.168.1.50');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _error = null;
      _connecting = true;
    });
    final settings = context.read<SettingsController>();
    final navigator = Navigator.of(context);
    final connected = await context.read<GreenhouseController>().connect(
      WifiLink(address),
    );
    if (connected) settings.rememberLink(LinkKind.wifi, address: address);
    if (!mounted) return;
    setState(() => _connecting = false);
    if (connected) navigator.popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        controller: _address,
        enabled: !_connecting,
        keyboardType: TextInputType.url,
        autocorrect: false,
        textInputAction: TextInputAction.go,
        inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
        onSubmitted: (_) => _connect(),
        decoration: InputDecoration(
          labelText: 'ESP32 address',
          hintText: '192.168.1.50',
          helperText: 'The ESP32 prints it when it joins your Wi-Fi.',
          errorText: _error,
        ),
      ),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: _connecting ? null : _connect,
        child: Text(_connecting ? 'Connecting' : 'Connect over Wi-Fi'),
      ),
    ],
  );
}

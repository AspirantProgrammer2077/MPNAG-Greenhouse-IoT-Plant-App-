import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../models/sensor_data.dart';
import 'device_link.dart';

/// Talks to the ESP32 over a Bluetooth LE serial service.
class BluetoothLink implements DeviceLink {
  BluetoothLink(this._device, {String? name})
    : label =
          name ??
          (_device.platformName.isEmpty ? 'ESP32' : _device.platformName);

  /// Bluetooth is only wired up where the plugin has a native side.
  static bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.macOS);

  final BluetoothDevice _device;
  final _events = StreamController<LinkEvent>();
  final _lines = LineBuffer();
  StreamSubscription<List<int>>? _values;
  StreamSubscription<BluetoothConnectionState>? _connection;
  BluetoothCharacteristic? _write;
  bool _closed = false;
  bool _reconnecting = false;

  static const _reconnectAttempts = 5;

  @override
  LinkKind get kind => LinkKind.bluetooth;

  @override
  final String label;

  @override
  Stream<LinkEvent> get events => _events.stream;

  @override
  Future<void> open() async {
    try {
      await _attach();
    } on LinkException {
      await _device.disconnect().catchError((_) {});
      rethrow;
    } catch (_) {
      throw LinkException(
        'Could not connect to $label.',
        'Move closer, make sure no other phone is connected to it, and try '
            'again.',
      );
    }
    _connection = _device.connectionState.listen((state) {
      if (state == BluetoothConnectionState.disconnected) _reconnect();
    });
  }

  Future<void> _attach() async {
    await _device.connect(timeout: const Duration(seconds: 12));
    BluetoothCharacteristic? notify;
    BluetoothCharacteristic? write;
    for (final service in await _device.discoverServices()) {
      // 1800 and 1801 are the generic services every BLE device has.
      if (const {'1800', '1801'}.contains(service.uuid.str)) continue;
      for (final characteristic in service.characteristics) {
        final can = characteristic.properties;
        if (can.notify) notify ??= characteristic;
        if (can.write || can.writeWithoutResponse) write ??= characteristic;
      }
    }
    if (notify == null || write == null) {
      throw LinkException(
        '$label is not a greenhouse controller.',
        'Pick the device running the greenhouse firmware.',
      );
    }
    _write = write;
    _lines.clear();
    await _values?.cancel();
    _values = notify.onValueReceived.listen(_receive);
    await notify.setNotifyValue(true);
  }

  void _receive(List<int> bytes) {
    for (final line in _lines.add(bytes)) {
      final data = SensorData.tryParse(line);
      if (data != null && !_events.isClosed) _events.add(LinkReading(data));
    }
  }

  Future<void> _reconnect() async {
    if (_closed || _reconnecting) return;
    _reconnecting = true;
    _events.add(const LinkInterrupted());
    for (var attempt = 1; attempt <= _reconnectAttempts; attempt++) {
      await Future<void>.delayed(Duration(seconds: attempt));
      if (_closed) return;
      try {
        await _attach();
        _reconnecting = false;
        return;
      } catch (_) {
        // Try again until the attempts run out.
      }
    }
    if (_closed) return;
    _events.add(
      LinkClosed(
        LinkException(
          'Lost contact with $label.',
          'Move closer to the ESP32 and connect again.',
        ),
      ),
    );
  }

  @override
  Future<void> send(String command) async {
    try {
      final write = _write!;
      await write.write(
        utf8.encode('$command\n'),
        withoutResponse: !write.properties.write,
      );
    } catch (_) {
      throw const LinkException(
        'The command did not reach the controller.',
        'Check the connection and try again.',
      );
    }
  }

  @override
  Future<void> close() async {
    _closed = true;
    await _connection?.cancel();
    await _values?.cancel();
    await _device.disconnect().catchError((_) {});
    unawaited(_events.close());
  }
}

/// Reassembles text lines from BLE packets, which split messages anywhere.
class LineBuffer {
  static const _limit = 4096;
  final _bytes = <int>[];

  Iterable<String> add(List<int> packet) {
    final lines = <String>[];
    for (final byte in packet) {
      if (byte == 0x0A) {
        final line = utf8.decode(_bytes, allowMalformed: true).trim();
        _bytes.clear();
        if (line.isNotEmpty) lines.add(line);
      } else if (_bytes.length < _limit) {
        _bytes.add(byte);
      }
    }
    return lines;
  }

  void clear() => _bytes.clear();
}

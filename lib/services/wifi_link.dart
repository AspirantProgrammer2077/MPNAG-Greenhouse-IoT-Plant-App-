import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/sensor_data.dart';
import 'device_link.dart';

/// Talks to the ESP32 web server: `GET /ping`, `GET /data`, `POST /cmd`.
class WifiLink implements DeviceLink {
  WifiLink(
    this.address, {
    http.Client? client,
    this.pollEvery = const Duration(seconds: 1),
    this.timeout = const Duration(seconds: 4),
  }) : _client = client ?? http.Client();

  /// Host and optional port, already cleaned up by [normalizeAddress].
  final String address;
  final Duration pollEvery;
  final Duration timeout;
  final http.Client _client;
  final _events = StreamController<LinkEvent>();
  Timer? _timer;
  int _misses = 0;
  bool _closed = false;

  /// One dropped poll is normal on a busy network; three in a row is not.
  static const _missesBeforeInterrupted = 3;

  /// Accepts what people paste (`http://192.168.1.50/`, ` 192.168.1.50 `) and
  /// returns `host` or `host:port`, or null if it cannot be an address.
  static String? normalizeAddress(String input) {
    final text = input.trim();
    if (text.isEmpty || text.contains(RegExp(r'\s'))) return null;
    final uri = Uri.tryParse(text.contains('://') ? text : 'http://$text');
    if (uri == null || uri.host.isEmpty) return null;
    if (RegExp(r'^[\d.]+$').hasMatch(uri.host)) {
      final parts = uri.host.split('.');
      final valid =
          parts.length == 4 &&
          parts.every((part) => (int.tryParse(part) ?? 256) <= 255);
      if (!valid) return null;
    }
    return uri.hasPort && uri.port != 80 ? '${uri.host}:${uri.port}' : uri.host;
  }

  @override
  LinkKind get kind => LinkKind.wifi;

  @override
  String get label => address;

  @override
  Stream<LinkEvent> get events => _events.stream;

  Uri _uri(String path) => Uri.parse('http://$address$path');

  @override
  Future<void> open() async {
    try {
      final response = await _client.get(_uri('/ping')).timeout(timeout);
      if (response.statusCode != 200) {
        throw LinkException(
          '$address answered, but not like a greenhouse controller.',
          'Check that this is the address shown on the ESP32.',
        );
      }
    } on LinkException {
      rethrow;
    } catch (_) {
      throw LinkException(
        'No answer from $address.',
        'Check that the ESP32 is powered on and on the same Wi-Fi as this '
            'phone.',
      );
    }
    unawaited(_poll());
  }

  /// Polls one request at a time, so a slow device is never flooded.
  Future<void> _poll() async {
    try {
      final response = await _client.get(_uri('/data')).timeout(timeout);
      final data = response.statusCode == 200
          ? SensorData.tryParse(response.body)
          : null;
      if (_closed) return;
      if (data == null) {
        _miss();
      } else {
        _misses = 0;
        _events.add(LinkReading(data));
      }
    } catch (_) {
      if (_closed) return;
      _miss();
    }
    _timer = Timer(pollEvery, _poll);
  }

  void _miss() {
    _misses++;
    if (_misses == _missesBeforeInterrupted) {
      _events.add(const LinkInterrupted());
    }
  }

  @override
  Future<void> send(String command) async {
    try {
      final response = await _client
          .post(
            _uri('/cmd'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'cmd': command}),
          )
          .timeout(timeout);
      if (response.statusCode == 200) return;
      throw LinkException(
        'The controller refused that command (${response.statusCode}).',
      );
    } on LinkException {
      rethrow;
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
    _timer?.cancel();
    _client.close();
    unawaited(_events.close());
  }
}

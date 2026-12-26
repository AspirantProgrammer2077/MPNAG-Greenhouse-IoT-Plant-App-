import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:water_planting_system/services/device_link.dart';
import 'package:water_planting_system/services/wifi_link.dart';

import '../tool/mock_esp32.dart';

/// Runs the real HTTP client against the mock controller over a socket.
void main() {
  late HttpServer server;
  late List<String> commands;

  WifiLink linkTo(int port) => WifiLink(
    '127.0.0.1:$port',
    pollEvery: const Duration(milliseconds: 20),
    timeout: const Duration(milliseconds: 500),
  );

  setUp(() async {
    commands = [];
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    unawaited(serveMockEsp32(server, onCommand: commands.add));
  });
  tearDown(() => server.close(force: true));

  test('reads live data and controls the pump', () async {
    final link = linkTo(server.port);
    addTearDown(link.close);
    final readings = StreamIterator(link.events);
    await link.open();

    Future<LinkReading> next() async {
      await readings.moveNext();
      return readings.current as LinkReading;
    }

    expect((await next()).data.relayActive, isFalse);
    await link.send(DeviceCommand.pumpOn);
    var pumpOn = false;
    for (var i = 0; i < 10 && !pumpOn; i++) {
      pumpOn = (await next()).data.relayActive;
    }
    expect(pumpOn, isTrue);
    expect(commands, ['RELAY:1']);
  });

  test('a refused command is an error, not silence', () async {
    final link = linkTo(server.port);
    addTearDown(link.close);
    link.events.listen((_) {});
    await link.open();
    expect(() => link.send('NONSENSE'), throwsA(isA<LinkException>()));
  });

  test('an unreachable address explains what to check', () async {
    final port = server.port;
    await server.close(force: true);
    final link = linkTo(port);
    addTearDown(link.close);
    await expectLater(
      link.open(),
      throwsA(
        isA<LinkException>().having(
          (error) => error.recovery,
          'recovery',
          contains('same Wi-Fi'),
        ),
      ),
    );
  });

  test('reports a lost device and recovers when it returns', () async {
    final port = server.port;
    final link = linkTo(port);
    addTearDown(link.close);
    final events = link.events.asBroadcastStream();
    final interrupted = events.firstWhere((event) => event is LinkInterrupted);
    await link.open();
    await events.firstWhere((event) => event is LinkReading);

    await server.close(force: true);
    await interrupted.timeout(const Duration(seconds: 10));

    server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
    unawaited(serveMockEsp32(server));
    await events
        .firstWhere((event) => event is LinkReading)
        .timeout(const Duration(seconds: 10));
  });
}

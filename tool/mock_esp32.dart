// A stand-in for the ESP32 web server, for trying the app's Wi-Fi connection
// without hardware.
//
//   dart run tool/mock_esp32.dart [port]
//
// Then enter one of the printed addresses in the app.
import 'dart:convert';
import 'dart:io';

import 'package:water_planting_system/services/greenhouse_simulator.dart';

Future<void> main(List<String> arguments) async {
  final port = arguments.isEmpty ? 8080 : int.parse(arguments.first);
  final server = await HttpServer.bind(InternetAddress.anyIPv4, port);
  stdout.writeln('Mock ESP32 is running. Connect the app to:');
  for (final network in await NetworkInterface.list(
    type: InternetAddressType.IPv4,
  )) {
    for (final address in network.addresses) {
      stdout.writeln('  ${address.address}:$port   (${network.name})');
    }
  }
  await serveMockEsp32(
    server,
    onCommand: (command) => stdout.writeln('Command: $command'),
  );
}

/// Answers `GET /ping`, `GET /data` and `POST /cmd` like the firmware does.
Future<void> serveMockEsp32(
  HttpServer server, {
  void Function(String command)? onCommand,
}) async {
  final simulator = GreenhouseSimulator(
    now: DateTime.now(),
    intervalSeconds: 60,
    durationSeconds: 15,
    firstWateringIn: 20,
  );
  await for (final request in server) {
    final response = request.response;
    switch ((request.method, request.uri.path)) {
      case ('GET', '/ping'):
        response.write('pong');
      case ('GET', '/data'):
        response.headers.contentType = ContentType.json;
        response.write(jsonEncode(simulator.advanceTo(DateTime.now()).toMap()));
      case ('POST', '/cmd'):
        response.statusCode = await _handle(request, simulator, onCommand)
            ? HttpStatus.ok
            : HttpStatus.badRequest;
      default:
        response.statusCode = HttpStatus.notFound;
    }
    await response.close();
  }
}

Future<bool> _handle(
  HttpRequest request,
  GreenhouseSimulator simulator,
  void Function(String command)? onCommand,
) async {
  try {
    final body = jsonDecode(await utf8.decodeStream(request));
    if (body case {'cmd': final String command}) {
      onCommand?.call(command);
      simulator.advanceTo(DateTime.now());
      return simulator.handle(command);
    }
  } on FormatException {
    // Not JSON: refused below.
  }
  return false;
}

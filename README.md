# MPNAG Greenhouse

A Flutter app that monitors a greenhouse and controls its water pump through an
ESP32, over Wi-Fi or Bluetooth LE. A built-in simulator lets you try everything
without any hardware.

This is a school project, named after Mataas na Paaralang Neptali A. Gonzales
(MPNAG).

<p>
  <img src="docs/screenshots/greenhouse.png" width="24%" alt="Greenhouse screen with the live illustration, temperature, humidity and next watering">
  <img src="docs/screenshots/climate.png" width="24%" alt="Climate screen with temperature and humidity charts for the last 24 hours">
  <img src="docs/screenshots/watering.png" width="24%" alt="Watering screen with the pump countdown and manual controls">
  <img src="docs/screenshots/greenhouse-dark.png" width="24%" alt="Greenhouse screen in the dark theme while the plants are being watered">
</p>

## What it does

- **Live greenhouse view.** The illustration follows the real readings: the
  drip line runs with the pump, the glass fogs up with humidity, and the sky
  follows the time of day.
- **Climate history.** Temperature and humidity for the last minutes, day and
  week, with your comfort range shaded, or the same data as a table.
- **Watering.** Run the pump for a set time, pause the schedule, or change it.
  A new schedule counts as saved only once the controller reports it back.
- **Alerts.** Android notifications when the climate leaves your comfort range.
- **Records.** Every watering and alert is kept on the phone and can be copied
  as CSV.
- Light and dark themes, °C and °F, and layouts for phones, tablets and the web.

## Try it

```sh
flutter pub get
flutter run            # phone or emulator
flutter run -d chrome  # opens straight into the demo
```

Choose **Open the demo greenhouse** on the first screen. The first watering
starts after about 45 seconds.

To try the Wi-Fi connection without an ESP32, run the mock controller on a
computer in the same network and enter one of the addresses it prints:

```sh
dart run tool/mock_esp32.dart
```

## How it is built

```
lib/
  models/    readings, schedule, activity
  services/  device links, simulator, alerts, storage, notifications
  state/     GreenhouseController and SettingsController
  pages/     one file per screen
  widget/    illustration, charts and shared UI
```

The app talks to every greenhouse through one interface, `DeviceLink`, with
three implementations: `WifiLink`, `BluetoothLink` and `DemoLink`. The screens
do not know which one is in use.

A few decisions worth pointing out:

- **The pump always gets switched off.** The protocol has no "run for 30
  seconds" command, so the app sends the stop itself. If that command is lost,
  the app keeps retrying as soon as the controller answers. A manual watering
  also ends when the app goes to the background, because Android may freeze it
  there. If the phone dies mid-watering, only the firmware can stop the pump,
  so a maximum run time in the firmware is a good idea.
- **A failed sensor read is not 0 °C.** DHT11 sensors drop readings regularly.
  Missing values are shown as missing and never trigger an alert.
- **Alerts do not flap.** An alert needs several readings in a row and re-arms
  only after the climate is clearly back in range.

## Hardware and protocol

An ESP32 with a DHT11 on GPIO 4, a pump relay on GPIO 23 (active low) and a
16x2 I2C display on GPIO 21 and 22. The firmware is not part of this
repository.

| | Wi-Fi | Bluetooth LE |
|---|---|---|
| Reading | `GET /data` returns JSON | one line per second on a notify characteristic |
| Command | `POST /cmd` with `{"cmd": "..."}` | the command and a newline on a write characteristic |
| Check | `GET /ping` returns 200 | |

```
{"temperature":28.5,"humidity":61.0,"pump":0,"remainSeconds":45,
 "intervalSeconds":60,"durationSeconds":30,"manualMode":0}

T:28.5,H:61.0,R:0,REMAIN:45,INTERVAL:60,DURATION:30,MANUAL:0
```

| Command | Effect |
|---|---|
| `RELAY:1`, `RELAY:0` | Pump on or off, schedule paused |
| `AUTO` | Resume the schedule |
| `SCHED:3600,30` | Water every 3600 seconds for 30 seconds |

## Tests

```sh
flutter test
```

The tests cover parsing, the simulator, alerts, pump safety when the connection
drops, the Wi-Fi link against the mock controller, and every screen from a small
phone to a desktop browser.

## Licence

[MIT](LICENSE). The Figtree typeface is licensed under the
[SIL Open Font License](assets/fonts/OFL.txt).

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:water_planting_system/app.dart';
import 'package:water_planting_system/services/history_store.dart';
import 'package:water_planting_system/services/notification_service.dart';
import 'package:water_planting_system/state/greenhouse_controller.dart';
import 'package:water_planting_system/state/settings_controller.dart';

const _second = Duration(seconds: 1);

void main() {
  late GreenhouseController greenhouse;

  /// Starts the app on a screen of [size] and closes it after the test.
  Future<void> launch(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    Map<String, Object> saved = const {},
    double textScale = 1,
  }) async {
    SharedPreferences.setMockInitialValues(saved);
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final settings = await SettingsController.load();
    greenhouse = GreenhouseController(
      store: HistoryStore(),
      comfort: () => settings.comfort,
    );
    await tester.pumpWidget(
      GreenhouseApp(
        settings: settings,
        greenhouse: greenhouse,
        notifications: NotificationService(),
      ),
    );
    await tester.pump();
    await tester.pump(_second);
  }

  /// Animations and the live connection never settle, so close them down.
  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    greenhouse.dispose();
    await tester.pump(_second);
  }

  Future<void> tapAndWait(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await tester.pump();
    await tester.pump(_second);
  }

  const demo = {'last_link_kind': 'demo'};

  testWidgets('first launch leads into the demo', (tester) async {
    await launch(tester);
    expect(find.text('Not connected'), findsOneWidget);
    await tapAndWait(tester, find.text('Open the demo greenhouse'));
    expect(find.text('Demo data'), findsOneWidget);
    expect(find.text('Temperature'), findsOneWidget);
    expect(find.text('Next watering in'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('the pump can be started and stopped', (tester) async {
    await launch(tester, saved: demo);
    await tapAndWait(tester, find.text('Water for 30 s'));
    expect(find.text('Watering by hand'), findsOneWidget);
    expect(greenhouse.latest!.relayActive, isTrue);
    await tapAndWait(tester, find.text('Stop watering'));
    expect(greenhouse.latest!.relayActive, isFalse);
    expect(find.text('Next watering in'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('the schedule can be paused and resumed', (tester) async {
    await launch(tester, saved: demo);
    await tapAndWait(tester, find.text('Watering').last);
    await tapAndWait(tester, find.text('Pause the schedule'));
    expect(greenhouse.latest!.manualMode, isTrue);
    await tapAndWait(tester, find.text('Resume the schedule'));
    expect(greenhouse.latest!.manualMode, isFalse);
    await finish(tester);
  });

  testWidgets('climate shows charts for each range, and a table', (
    tester,
  ) async {
    await launch(tester, saved: demo);
    await tester.tap(find.text('Climate').last);
    await tester.pump(_second);
    for (final range in ['7 days', 'Live', '24 hours']) {
      await tester.tap(find.text(range));
      await tester.pump(_second);
      expect(tester.takeException(), isNull, reason: range);
      expect(find.text('Highest'), findsWidgets);
    }
    await tester.tap(find.byTooltip('Show as a table'));
    await tester.pump(_second);
    expect(find.byType(Table), findsOneWidget);
    await finish(tester);
  });

  testWidgets('a bad Wi-Fi address is caught before connecting', (
    tester,
  ) async {
    await launch(tester);
    await tapAndWait(tester, find.text('Connect my ESP32'));
    await tester.enterText(find.byType(TextField), '192.168.1');
    await tapAndWait(tester, find.text('Connect over Wi-Fi'));
    expect(find.text('Enter an address like 192.168.1.50'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('the activity log filters and copies as CSV', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    await launch(tester, saved: demo);
    await tapAndWait(tester, find.text('See all'));
    expect(find.text('Activity'), findsOneWidget);
    await tapAndWait(tester, find.text('Alerts'));
    expect(find.text('No alerts'), findsOneWidget);
    await tapAndWait(tester, find.text('Copy as CSV'));
    expect(copied, startsWith('time,type,temperature_c,humidity_pct,seconds'));
    expect(copied, contains('watering_schedule'));
    await finish(tester);
  });

  testWidgets('settings change the unit and the theme', (tester) async {
    await launch(tester, saved: demo);
    await tester.tap(find.text('Settings').last);
    await tester.pump(_second);
    await tapAndWait(tester, find.text('Fahrenheit'));
    await tapAndWait(tester, find.text('Dark'));
    expect(
      Theme.of(tester.element(find.text('Comfort range'))).brightness,
      Brightness.dark,
    );
    await tester.tap(find.text('Greenhouse'));
    await tester.pump(_second);
    expect(find.textContaining('°F'), findsWidgets);
    await finish(tester);
  });

  group('every screen fits', () {
    const cases = {
      'a small phone': (Size(320, 568), 1.0),
      'a phone with large text': (Size(360, 740), 1.6),
      'a phone in landscape': (Size(780, 360), 1.0),
      'a tablet': (Size(820, 1180), 1.0),
      'a desktop browser': (Size(1440, 900), 1.0),
    };
    for (final MapEntry(key: name, value: (size, scale)) in cases.entries) {
      testWidgets(name, (tester) async {
        await launch(tester, size: size, saved: demo, textScale: scale);
        for (final icon in [
          Icons.show_chart_outlined,
          Icons.water_drop_outlined,
          Icons.settings_outlined,
          Icons.yard_outlined,
        ]) {
          expect(tester.takeException(), isNull, reason: 'before $icon');
          final navigation = find.byWidgetPredicate(
            (widget) => widget is NavigationBar || widget is NavigationRail,
          );
          await tester.tap(
            find.descendant(of: navigation, matching: find.byIcon(icon)),
          );
          await tester.pump(_second);
          expect(tester.takeException(), isNull, reason: '$icon');
          await tester.drag(
            find.byType(Scrollable).hitTestable().first,
            const Offset(0, -500),
          );
          await tester.pump(_second);
        }
        expect(tester.takeException(), isNull);
        await finish(tester);
      });
    }
  });
}

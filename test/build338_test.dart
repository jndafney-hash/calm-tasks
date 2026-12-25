import 'package:calm_tasks/core/gaming.dart';
import 'package:calm_tasks/ui/projects/battery_cell.dart';
import 'package:calm_tasks/ui/projects/device_tile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Device _dev(Map<String, Object?> health, {Duration ago = Duration.zero}) =>
    Device(
      id: 'go',
      name: 'Pocket Handheld',
      health: health,
      companion: CompanionLink(
        '10.0.0.2',
        1,
        't',
        lastSeen: DateTime(2026, 12, 25, 10).subtract(ago),
      ),
    );

final _now = DateTime(2026, 12, 25, 10);

void main() {
  test('battery from Calm Companion: %, charging, stale, colors', () {
    final b = batteryOf(
      _dev({'batteryPercent': 72.4, 'charging': true}),
      now: _now,
    )!;
    expect((b.percent, b.charging, b.stale), (72, true, false));
    expect(batteryStatus(b), 'charging');
    final old = batteryOf(
      _dev({'batteryPercent': 88}, ago: const Duration(hours: 2)),
      now: _now,
    )!;
    expect(old.stale, isTrue);
    expect(batteryStatus(old), '2 h ago');
    final low = batteryOf(_dev({'batteryPercent': 12}), now: _now)!;
    expect(batteryStatus(low), 'charge soon');
    expect(batteryColor(12), const Color(0xFFFF5F7A));
    expect(batteryColor(41), const Color(0xFFFFB84F));
    expect(batteryColor(72), const Color(0xFF8CFF5A));
    expect(batteryColor(72, stale: true), const Color(0xFF9A8BAA));
    // No battery reported (a desktop): nothing shows.
    expect(batteryOf(_dev({}), now: _now), isNull);
  });

  testWidgets('the liquid cell shows the % and charging', (t) async {
    final b = batteryOf(
      _dev({'batteryPercent': 72, 'charging': true}),
      now: _now,
    )!;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          backgroundColor: Colors.indigo,
          body: Center(child: BatteryCell(battery: b)),
        ),
      ),
    );
    await t.pump(const Duration(seconds: 3));
    expect(find.text('72%'), findsOneWidget);
    expect(find.text('charging'), findsOneWidget);
    expect(find.text('⚡'), findsOneWidget);
    // Retro: the pixel font.
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(child: BatteryCell(battery: b, retro: true)),
        ),
      ),
    );
    await t.pump(const Duration(seconds: 3));
    expect(
      t
          .widget<Text>(find.byKey(const ValueKey('device-battery-pct')))
          .style
          ?.fontFamily,
      'PressStart2P',
    );
  });

  testWidgets('Today tile: battery ring and pill', (t) async {
    final d = Device(
      id: 'go',
      name: 'Pocket Handheld',
      health: const {'batteryPercent': 12},
      companion: CompanionLink('10.0.0.2', 1, 't', lastSeen: DateTime.now()),
    );
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          backgroundColor: Colors.indigo,
          body: SizedBox(
            height: 190,
            child: DeviceBubbleTile(device: d, games: 0, onTap: () {}),
          ),
        ),
      ),
    );
    await t.pump(const Duration(seconds: 1));
    expect(
      find.byKey(const ValueKey('device-tile-battery-go')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('device-tile-battery-pill-go')),
      findsOneWidget,
    );
    expect(find.text('12%'), findsOneWidget);
    // Build 365: the pill sits under the name, off the device's picture.
    final pill = t.getRect(
      find.byKey(const ValueKey('device-tile-battery-pill-go')),
    );
    final name = t.getRect(find.byKey(const ValueKey('device-tile-name-go')));
    expect(pill.top, greaterThanOrEqualTo(name.bottom));
    expect(t.takeException(), isNull);
  });
}

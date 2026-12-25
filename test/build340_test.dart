import 'package:calm_tasks/core/battery_history.dart';
import 'package:calm_tasks/core/gaming.dart';
import 'package:calm_tasks/data/battery_store.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/ui/projects/battery_cell.dart';
import 'package:calm_tasks/ui/projects/battery_page.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final _t0 = DateTime(2026, 12, 25, 12);
BatterySample _s(int min, int p, {bool c = false}) =>
    (at: _t0.add(Duration(minutes: min)), percent: p, charging: c);

Device _dev({int pct = 41, bool charging = false}) => Device(
  id: 'go',
  name: 'Pocket Handheld',
  health: {'batteryPercent': pct, 'charging': charging, 'batteryCycles': 212},
  companion: CompanionLink('10.0.0.2', 1, 't', lastSeen: DateTime.now()),
);

void main() {
  test('time left and time to full from readings', () {
    // 60 % → 50 % in 30 min: 50 % left at 1/3 % a minute = 150 min.
    var h = <BatterySample>[];
    h = addBatterySample(h, _s(0, 60));
    expect(batteryEta(h), isNull);
    h = addBatterySample(h, _s(30, 50));
    expect(batteryEta(h), (minutes: 150, toFull: false));
    expect(etaText(150), '2 h 30 min');
    expect(etaText(48), '48 min');
    // Plugged in: only the charging stretch counts.
    h = addBatterySample(h, _s(40, 52, c: true));
    expect(batteryEta(h), isNull);
    h = addBatterySample(h, _s(60, 62, c: true));
    expect(batteryEta(h), (minutes: 76, toFull: true));
    // Old readings drop off after 6 hours; a reading within a minute
    // replaces the newest.
    h = addBatterySample(h, _s(60, 63, c: true));
    expect(
      h.where((x) => x.at == _t0.add(const Duration(minutes: 60))).length,
      1,
    );
    h = addBatterySample(h, _s(60 * 7, 90, c: true));
    expect(h.length, 1);
    // Round trip.
    expect(decodeBattery(encodeBattery(h)).single.percent, 90);
    // Readings over an hour old: no guess.
    final old = [_s(0, 60), _s(30, 50)];
    expect(batteryEta(old, now: _t0.add(const Duration(hours: 3))), isNull);
  });

  test('alert choices round trip', () {
    const a = BatteryAlert(low: true, level: 15);
    final b = BatteryAlert.fromJson(a.toJson());
    expect((b.low, b.level, b.full, b.any), (true, 15, false, true));
    expect(BatteryAlert.fromJson(null).any, isFalse);
  });

  Future<TaskStore> store() async {
    final s = TaskStore(MemoryTaskRepository());
    await s.load();
    return s;
  }

  Future<void> pumpPage(WidgetTester t, TaskStore s, Device d, bool retro) =>
      t.pumpWidget(
        StoreScope(
          store: s,
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                backgroundColor: Colors.indigo,
                body: Center(
                  child: BatteryCell(
                    battery: batteryOf(d)!,
                    retro: retro,
                    heroTag: BatteryPage.heroTag(d.id),
                    onTap: () =>
                        Navigator.of(context)
                            .push(BatteryPage.route(d, retro: retro)),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

  testWidgets('tap the battery: the Battery page, alerts save', (t) async {
    await t.binding.setSurfaceSize(const Size(420, 1000));
    final s = await store();
    final d = _dev();
    await saveBatteryHistory(s, d.id, [
      (
        at: DateTime.now().subtract(const Duration(minutes: 30)),
        percent: 51,
        charging: false,
      ),
    ]);
    await pumpPage(t, s, d, false);
    await t.pump(const Duration(seconds: 2));
    await t.tap(find.byKey(const ValueKey('device-battery-open')));
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 500));
    }
    expect(find.byKey(const ValueKey('battery-page')), findsOneWidget);
    expect(find.text('41%'), findsOneWidget);
    // 51 → 41 in 30 min: about 2 h left.
    expect(find.textContaining('left'), findsWidgets);
    expect(find.byKey(const ValueKey('battery-chart')), findsOneWidget);
    expect(find.text('212'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('battery-alert-low')));
    await t.pump(const Duration(seconds: 1));
    expect(batteryAlertOf(s, d.id).low, isTrue);
    await t.tap(find.byKey(const ValueKey('battery-level-15')));
    await t.pump(const Duration(seconds: 1));
    expect(batteryAlertOf(s, d.id).level, 15);
    await t.tap(find.byKey(const ValueKey('battery-close')));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.byKey(const ValueKey('battery-page')), findsNothing);
    await t.binding.setSurfaceSize(null);
  });

  testWidgets('Retro: pixel battery and pixel font on the page', (t) async {
    await t.binding.setSurfaceSize(const Size(420, 1000));
    final s = await store();
    final d = _dev(pct: 72, charging: true);
    await pumpPage(t, s, d, true);
    await t.pump(const Duration(seconds: 3));
    expect(
      t.widget<Text>(find.byKey(const ValueKey('device-battery-status'))).data,
      'CHARGING',
    );
    await t.tap(find.byKey(const ValueKey('device-battery-open')));
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 500));
    }
    expect(
      t
          .widget<Text>(find.byKey(const ValueKey('battery-page-pct')))
          .style
          ?.fontFamily,
      'PressStart2P',
    );
    expect(find.textContaining('LEARNING HOW FAST IT CHARGES'), findsOneWidget);
    await t.binding.setSurfaceSize(null);
  });

  test('a new report keeps a battery reading', () async {
    final s = await store();
    final d = _dev(pct: 64);
    await recordBattery(s, d, _t0);
    expect(batteryHistory(s, d.id).single.percent, 64);
  });
}

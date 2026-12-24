import 'dart:io';
import 'dart:ui' as ui;

import 'package:calm_tasks/core/gaming.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/ui/projects/gaming_device_page.dart';
import 'package:calm_tasks/ui/projects/gaming_widgets.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:calm_tasks/ui/projects/gaming_look.dart';

void main() {
  test('cc health lands on the device', () {
    final d = applyCompanionReport(const Device(id: 'go', name: 'Legion Go'), {
      'battery': {'percent': 77, 'charging': true, 'healthPercent': 94},
      'health': {
        'cpuTempC': 61,
        'ramFreeMb': 6120,
        'uptimeMin': 380,
        'disks': [
          {'name': 'SSD', 'status': 'Healthy', 'wearPercent': 3},
        ],
        'junk': 'x',
      },
    }, DateTime(2026, 12, 24));
    expect(d.health['cpuTempC'], 61);
    expect(d.health['batteryPercent'], 77);
    expect(d.health.containsKey('junk'), isFalse);
    final back = Device.fromJson(d.toJson())!;
    expect((back.health['disks'] as List).length, 1);
  });

  testWidgets('device page: full screen, no name in the bar, health, era', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = TaskStore(
      MemoryTaskRepository(),
      clock: () => DateTime(2026, 12, 24, 9),
    );
    await tester.runAsync(() => store.load(seed: false));
    final l = await tester.runAsync(
      () => store.addList('Gaming', kind: ListKind.project),
    );
    await tester.runAsync(
      () => saveGaming(
        store,
        l!.id,
        const GamingData(
          devices: [
            Device(
              id: 'go',
              name: 'Legion Go',
              batteryHealth: 94,
              health: {
                'cpuTempC': 61,
                'batteryPercent': 77,
                'ramFreeMb': 6120,
                'uptimeMin': 380,
                'disks': [
                  {'name': 'WD SN740', 'status': 'Healthy', 'wearPercent': 3},
                ],
              },
            ),
          ],
        ),
      ),
    );
    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          home: RepaintBoundary(
            key: const ValueKey('shot'),
            child: DevicePage(listId: l!.id, deviceId: 'go'),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 1500));
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.text('Legion Go'),
      ),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('device-health')), findsOneWidget);
    expect(find.byKey(const ValueKey('glow-pulse')), findsOneWidget);
    final out = Platform.environment['SHOT'];
    if (out != null) {
      await tester.runAsync(() async {
        final b = tester.renderObject(
          find.byKey(const ValueKey('shot')),
        ) as RenderRepaintBoundary;
        final img = await b.toImage(pixelRatio: 1.5);
        final png = await img.toByteData(format: ui.ImageByteFormat.png);
        File(out).writeAsBytesSync(png!.buffer.asUint8List());
      });
    }
    await tester.pump(const Duration(seconds: 3));
    await tester.tap(find.byKey(const ValueKey('device-era')));
    await tester.pump(const Duration(milliseconds: 500));
    expect(gamingOf(store, l.id).devices.single.era, 'retro');
    // Build 298: the page itself turns Retro (the backdrop wipes over).
    expect(
      tester.widget<GamingLook>(find.byType(GamingLook).first).retro,
      isTrue,
    );
    await tester.tap(find.byKey(const ValueKey('device-era')));
    await tester.pump(const Duration(milliseconds: 500));
    expect(
      tester.widget<GamingLook>(find.byType(GamingLook).first).retro,
      isFalse,
    );
  });
}

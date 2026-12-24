import 'package:calm_tasks/core/gaming.dart';
import 'package:calm_tasks/core/models.dart';
import 'package:calm_tasks/data/task_repository.dart';
import 'package:calm_tasks/data/task_store.dart';
import 'package:calm_tasks/ui/projects/device_sections.dart';
import 'package:calm_tasks/ui/projects/gaming_device_page.dart';
import 'package:calm_tasks/ui/projects/gaming_look.dart';
import 'package:calm_tasks/ui/projects/gaming_widgets.dart';
import 'package:calm_tasks/ui/store_scope.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('device page: drives, app sections, library, reorder', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(500, 3000));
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
              drives: [DriveInfo('C:', 1000000, 250000)],
              software: [
                SoftwareItem('RetroArch', update: true),
                SoftwareItem('Steam'),
                SoftwareItem('RivaTuner Statistics Server'),
              ],
              reportedGames: ['Hades', 'Celeste'],
            ),
          ],
        ),
      ),
    );
    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          home: DevicePage(listId: l!.id, deviceId: 'go'),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 1500));
    expect(find.byKey(const ValueKey('drive-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('app-emulator-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('app-platform-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('library-card-Hades')), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('library-search')), 'cel');
    await tester.pump();
    expect(find.byKey(const ValueKey('library-card-Hades')), findsNothing);
    expect(find.byKey(const ValueKey('library-card-Celeste')), findsOneWidget);
    // Move Library to the top.
    await tester.tap(find.byKey(const ValueKey('device-reorder-open')));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    for (var i = 0; i < 5; i++) {
      await tester.tap(find.byKey(const ValueKey('reorder-up-library')));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
    }
    final d = gamingOf(store, l.id).device('go')!;
    expect(deviceSectionOrder(d).first, 'library');
    await tester.pumpWidget(const SizedBox());
  });

  test('known apps sort into emulators, tools and platforms', () {
    expect(appKindOf('RetroArch'), AppKind.emulator);
    expect(appKindOf('DuckStation 0.1'), AppKind.emulator);
    expect(appKindOf('Steam'), AppKind.platform);
    expect(appKindOf('Steam ROM Manager'), AppKind.tool);
    expect(knownApp('Steam ROM Manager')?.label, isNot('Steam'));
  });

  test('drives and section order round-trip', () {
    final d = Device(
      id: 'go',
      name: 'Legion Go',
      drives: const [DriveInfo('C:', 1000000, 250000)],
      sectionOrder: const ['library', 'storage'],
    );
    final back = Device.fromJson(d.toJson())!;
    expect(back.drives.single.mount, 'C:');
    expect(back.drives.single.usedShare, closeTo(0.75, 0.001));
    final order = deviceSectionOrder(back);
    expect(order.take(2), ['library', 'storage']);
    expect(order.toSet(), deviceSectionIds.toSet());
  });

  test('library joins marked and reported games once each', () {
    final d = Device(id: 'go', name: 'Go', reportedGames: const ['Hades']);
    final lib = deviceLibrary(const [], d, [
      Game(id: 'g', title: 'hades', addedAt: DateTime(2026)),
    ]);
    expect(lib.length, 1);
  });

  test('retro steps, modern glides', () {
    const c = StepCurve(4);
    expect(c.transform(0.3), 0.25);
    expect(c.transform(1), 1);
  });
}
